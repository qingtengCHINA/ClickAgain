// [INPUT]: 依赖 Foundation 与 CoreGraphics 基础类型
// [OUTPUT]: 提供 Dock 点击识别与窗口控制所需的全部值类型与状态枚举
// [POS]: Core 模块的领域模型定义，供 ClickDecisionPolicy、DockInspector、WindowController 与 DockClickEngine 共享
// [PROTOCOL]: Update this header on change, then check GEMINI.md

import CoreGraphics
import Foundation

// ============================================================================
// 用户可选行为模式
// ============================================================================

/// 点击已活跃应用的 Dock 图标时执行的窗口行为。
enum MinimizeBehavior: String, CaseIterable, Identifiable, Codable, Sendable {
    /// 逐个最小化该应用当前空间的可见标准窗口（保留原生缩放动画）。
    case minimizeWindows
    /// 直接隐藏整个应用到后台（等效 ⌘H，不产生额外 Dock 缩略图）。
    case hideApplication

    var id: String { rawValue }

    var title: String {
        switch self {
        case .minimizeWindows:
            "最小化窗口"
        case .hideApplication:
            "隐藏应用"
        }
    }

    var subtitle: String {
        switch self {
        case .minimizeWindows:
            "以系统原生动画收起当前窗口"
        case .hideApplication:
            "直接隐藏到后台，无额外 Dock 缩略图"
        }
    }
}

// ============================================================================
// Dock 图标与应用快照模型
// ============================================================================

/// 通过 Accessibility API 读取到的 Dock 图标元数据。
struct DockItemInfo: Sendable, Equatable {
    let title: String?
    let bundleURL: URL?
    let resolvedBundleIdentifier: String?
    let isRunning: Bool
    let subrole: String?

    /// 仅匹配 Dock 中的应用程序图标（排除废纸篓、文件夹、最小化窗口缩略图等）。
    var isApplicationDockItem: Bool {
        subrole == "AXApplicationDockItem"
    }
}

/// 鼠标按下时刻前台活跃应用的不可变快照。
struct RunningAppSnapshot: Sendable, Equatable {
    let processIdentifier: pid_t
    let bundleIdentifier: String?
    let bundleURL: URL?
    let localizedName: String?
    let isHidden: Bool
}

/// 修饰键集合，用于在纯逻辑层屏蔽系统组合键（如 ⌘/⌥/⌃/⇧ + 点击）。
struct ModifierMask: OptionSet, Sendable, Equatable {
    let rawValue: UInt8

    static let command = ModifierMask(rawValue: 1 << 0)
    static let option = ModifierMask(rawValue: 1 << 1)
    static let control = ModifierMask(rawValue: 1 << 2)
    static let shift = ModifierMask(rawValue: 1 << 3)

    static let anyBlockingModifier: ModifierMask = [.command, .option, .control, .shift]

    init(rawValue: UInt8) {
        self.rawValue = rawValue
    }

    init(cgEventFlags flags: CGEventFlags) {
        var mask: ModifierMask = []
        if flags.contains(.maskCommand) { mask.insert(.command) }
        if flags.contains(.maskAlternate) { mask.insert(.option) }
        if flags.contains(.maskControl) { mask.insert(.control) }
        if flags.contains(.maskShift) { mask.insert(.shift) }
        self = mask
    }
}

// ============================================================================
// 点击判定配置与过程记录
// ============================================================================

/// 点击识别策略参数。
struct ClickPolicyConfig: Sendable, Equatable {
    var isEnabled: Bool
    var behavior: MinimizeBehavior
    var excludedBundleIdentifiers: Set<String>
    var maxDragDistance: CGFloat
    var maxClickDuration: TimeInterval
    var cooldownInterval: TimeInterval
    var fallbackToHideWhenUnminimizable: Bool

    static let `default` = ClickPolicyConfig(
        isEnabled: true,
        behavior: .minimizeWindows,
        excludedBundleIdentifiers: [],
        maxDragDistance: 8,
        maxClickDuration: 0.45,
        cooldownInterval: 0.30,
        fallbackToHideWhenUnminimizable: true
    )
}

/// 一次合法 Dock 按下事件的追踪记录，用于与抬起事件配对。
struct MouseDownRecord: Sendable, Equatable {
    let location: CGPoint
    let timestamp: TimeInterval
    let frontmostApp: RunningAppSnapshot
    let dockItem: DockItemInfo
}

/// 鼠标抬起时的最终判定结果。
enum ClickDecision: Sendable, Equatable {
    case perform(target: RunningAppSnapshot, behavior: MinimizeBehavior)
    case ignore(IgnoreReason)
}

/// 忽略本次点击的精确诊断原因（用于日志追踪与单元测试断言）。
enum IgnoreReason: String, Error, Sendable, Equatable {
    case disabled
    case modifierHeld
    case notSingleClick
    case notDockApplicationItem
    case appNotRunning
    case notFrontmostApp
    case excludedApp
    case appAlreadyHidden
    case noVisibleWindow
    case dragExceeded
    case longPressExceeded
    case differentDockItemOnRelease
    case cooldownActive
}

// ============================================================================
// 引擎与窗口操作状态
// ============================================================================

/// 事件监听引擎的运行状态。
enum EngineStatus: Sendable, Equatable {
    case stopped
    case waitingForPermission
    case running
    case failed(String)

    var label: String {
        switch self {
        case .stopped:
            "已暂停"
        case .waitingForPermission:
            "等待辅助功能权限"
        case .running:
            "运行中"
        case .failed:
            "监听异常"
        }
    }
}

/// 执行窗口最小化/隐藏后的结果反馈。
enum WindowActionResult: Sendable, Equatable {
    case minimized(windowCount: Int)
    case hidApplication
    case skippedNoVisibleWindow
    case skippedFullscreenOnly
    case failed(String)
}

/// 最近一次触发动作的简要记录，用于菜单栏状态展示。
struct LastActionRecord: Sendable, Equatable {
    let appName: String
    let bundleIdentifier: String?
    let result: WindowActionResult
    let timestamp: Date
}
