// [INPUT]: 依赖 CoreGraphics (CGEventTap)、AppKit (NSWorkspace)、DockInspector、WindowController 与 ClickDecisionPolicy
// [OUTPUT]: 提供全局鼠标事件监听引擎 DockClickEngine，负责捕获 Dock 单击并触发窗口最小化/隐藏
// [POS]: Core 模块的运行时编排器，由 AppState 持有并控制启停
// [PROTOCOL]: Update this header on change, then check GEMINI.md

import AppKit
import CoreGraphics
import Foundation
import os

// ============================================================================
// 全局 Dock 点击监听引擎
// ============================================================================

@MainActor
final class DockClickEngine {
    private static let logger = Logger(subsystem: "com.clickagain.app", category: "DockClickEngine")

    /// 在鼠标抬起后短暂延迟执行，让 Dock 先完成自身的按压态复原与常规处理，避免状态卡滞。
    private static let postClickExecutionDelay: Duration = .milliseconds(45)

    private let dockInspector: DockInspector
    private let windowController: WindowController

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var wakeObserver: NSObjectProtocol?

    private var pendingDownRecord: MouseDownRecord?
    private var lastTriggeredByPID: [pid_t: TimeInterval] = [:]
    private var pendingExecutionTask: Task<Void, Never>?

    private(set) var status: EngineStatus = .stopped {
        didSet {
            if status != oldValue {
                onStatusChange?(status)
            }
        }
    }

    var config: ClickPolicyConfig
    var onStatusChange: ((EngineStatus) -> Void)?
    var onActionExecuted: ((LastActionRecord) -> Void)?

    init(
        config: ClickPolicyConfig = .default,
        dockInspector: DockInspector = DockInspector(),
        windowController: WindowController = WindowController()
    ) {
        self.config = config
        self.dockInspector = dockInspector
        self.windowController = windowController
    }

    // ========================================================================
    // 生命周期控制：启动、停止与睡眠唤醒恢复
    // ========================================================================

    func start() {
        guard AccessibilityPermission.isTrusted else {
            stopEventTapOnly()
            status = .waitingForPermission
            return
        }

        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: true)
            status = .running
            return
        }

        let mask =
            (CGEventMask(1) << CGEventType.leftMouseDown.rawValue)
            | (CGEventMask(1) << CGEventType.leftMouseUp.rawValue)

        let userInfo = Unmanaged.passUnretained(self).toOpaque()

        // 使用 .defaultTap 仅依赖单一“辅助功能”权限（避免额外索要“输入监控”权限），
        // 回调中始终原样透传事件，绝不阻塞或吞掉系统点击。
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .tailAppendEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: Self.eventTapCallback,
            userInfo: userInfo
        ) else {
            Self.logger.error("创建 CGEventTap 失败")
            status = .failed("无法创建全局事件监听，请检查辅助功能权限并重试")
            return
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        eventTap = tap
        runLoopSource = source
        installWakeObserver()
        status = .running
        Self.logger.info("DockClickEngine 已启动")
    }

    func stop() {
        pendingExecutionTask?.cancel()
        pendingExecutionTask = nil
        pendingDownRecord = nil
        removeWakeObserver()
        stopEventTapOnly()
        status = .stopped
        Self.logger.info("DockClickEngine 已停止")
    }

    private func stopEventTapOnly() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
    }

    private func installWakeObserver() {
        guard wakeObserver == nil else { return }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.handleSystemWake()
            }
        }
    }

    private func removeWakeObserver() {
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
            self.wakeObserver = nil
        }
    }

    private func handleSystemWake() {
        dockInspector.invalidateDockCache()
        pendingDownRecord = nil
        guard config.isEnabled, AccessibilityPermission.isTrusted else { return }
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: true)
            Self.logger.info("系统唤醒后已重新激活 CGEventTap")
        } else {
            start()
        }
    }

    // ========================================================================
    // CGEventTap C 回调桥接（绑定于主 RunLoop）
    // ========================================================================

    private static let eventTapCallback: CGEventTapCallBack = { _, type, event, userInfo in
        guard let userInfo else {
            return Unmanaged.passUnretained(event)
        }

        // 在进入 MainActor 前将非 Sendable 的 CGEvent 提取为纯值类型，满足 Swift 6 零数据竞争检查
        let location = event.location
        let modifiers = ModifierMask(cgEventFlags: event.flags)
        let clickCount = event.getIntegerValueField(.mouseEventClickState)

        let engine = Unmanaged<DockClickEngine>.fromOpaque(userInfo).takeUnretainedValue()
        MainActor.assumeIsolated {
            engine.handleEventPayload(
                type: type,
                location: location,
                modifiers: modifiers,
                clickCount: clickCount
            )
        }
        return Unmanaged.passUnretained(event)
    }

    private func handleEventPayload(
        type: CGEventType,
        location: CGPoint,
        modifiers: ModifierMask,
        clickCount: Int64
    ) {
        // 关键容错：系统在超时或负载高峰时可能临时禁用 EventTap，必须立即恢复
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
                Self.logger.warning("EventTap 被系统暂时禁用，已自动重新启用")
            }
            pendingDownRecord = nil
            return
        }

        switch type {
        case .leftMouseDown:
            handleLeftMouseDown(location: location, modifiers: modifiers, clickCount: clickCount)
        case .leftMouseUp:
            handleLeftMouseUp(location: location, modifiers: modifiers)
        default:
            break
        }
    }

    // ========================================================================
    // 鼠标按下与抬起的状态机处理
    // ========================================================================

    private func handleLeftMouseDown(location: CGPoint, modifiers: ModifierMask, clickCount: Int64) {
        pendingDownRecord = nil

        guard config.isEnabled else { return }

        let screenBounds = dockInspector.activeDisplayBounds()
        guard ClickDecisionPolicy.isNearAnyScreenEdge(point: location, screenBounds: screenBounds) else {
            return
        }

        let dockItem = dockInspector.dockItem(at: location)
        let frontmostSnapshot = currentFrontmostAppSnapshot()
        let hasVisibleWindow = frontmostSnapshot.map {
            windowController.hasVisibleWindowOnCurrentSpace(for: $0.processIdentifier)
        } ?? false

        let evaluation = ClickDecisionPolicy.evaluateMouseDown(
            location: location,
            timestamp: ProcessInfo.processInfo.systemUptime,
            clickCount: clickCount,
            modifiers: modifiers,
            dockItem: dockItem,
            frontmostApp: frontmostSnapshot,
            hasVisibleWindow: hasVisibleWindow,
            config: config
        )

        switch evaluation {
        case .success(let record):
            pendingDownRecord = record
        case .failure(let reason):
            if dockItem?.isApplicationDockItem == true {
                Self.logger.debug("忽略 Dock 按下: \(reason.rawValue, privacy: .public)")
            }
        }
    }

    private func handleLeftMouseUp(location: CGPoint, modifiers: ModifierMask) {
        guard let downRecord = pendingDownRecord else { return }
        pendingDownRecord = nil

        let upTimestamp = ProcessInfo.processInfo.systemUptime
        let releaseDockItem = dockInspector.dockItem(at: location)
        let lastTriggered = lastTriggeredByPID[downRecord.frontmostApp.processIdentifier]

        let decision = ClickDecisionPolicy.evaluateMouseUp(
            downRecord: downRecord,
            upLocation: location,
            upTimestamp: upTimestamp,
            modifiers: modifiers,
            releaseDockItem: releaseDockItem,
            lastTriggeredTimestamp: lastTriggered,
            config: config
        )

        switch decision {
        case .perform(let target, let behavior):
            lastTriggeredByPID[target.processIdentifier] = upTimestamp
            scheduleWindowAction(for: target, behavior: behavior)

        case .ignore(let reason):
            Self.logger.debug("忽略 Dock 抬起: \(reason.rawValue, privacy: .public)")
        }
    }

    private func scheduleWindowAction(for target: RunningAppSnapshot, behavior: MinimizeBehavior) {
        pendingExecutionTask?.cancel()
        let fallbackToHide = config.fallbackToHideWhenUnminimizable

        pendingExecutionTask = Task { [weak self] in
            try? await Task.sleep(for: Self.postClickExecutionDelay)
            guard !Task.isCancelled, let self else { return }

            // 再次确认目标应用仍为当前活跃应用，防止极短时间内已切换窗口
            guard let frontmost = NSWorkspace.shared.frontmostApplication,
                  frontmost.processIdentifier == target.processIdentifier else {
                return
            }

            let result = self.windowController.performAction(
                behavior,
                on: frontmost,
                fallbackToHide: fallbackToHide
            )

            let record = LastActionRecord(
                appName: frontmost.localizedName ?? target.localizedName ?? "未知应用",
                bundleIdentifier: frontmost.bundleIdentifier ?? target.bundleIdentifier,
                result: result,
                timestamp: Date()
            )
            self.onActionExecuted?(record)
        }
    }

    private func currentFrontmostAppSnapshot() -> RunningAppSnapshot? {
        guard let app = NSWorkspace.shared.frontmostApplication else {
            return nil
        }
        return RunningAppSnapshot(
            processIdentifier: app.processIdentifier,
            bundleIdentifier: app.bundleIdentifier,
            bundleURL: app.bundleURL,
            localizedName: app.localizedName,
            isHidden: app.isHidden
        )
    }
}
