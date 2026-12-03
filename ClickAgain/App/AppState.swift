// [INPUT]: 依赖 Observation、AppKit、Core 模块引擎与权限工具、Storage/PreferencesStore、App/LaunchAtLoginManager
// [OUTPUT]: 提供全局可观察应用状态协调器 AppState，统一驱动菜单栏界面、设置窗口与底层监听引擎
// [POS]: App 模块的状态中枢，连接 SwiftUI 视图层与 Core 系统事件引擎
// [PROTOCOL]: Update this header on change, then check GEMINI.md

import AppKit
import Foundation
import Observation

// ============================================================================
// 全局应用状态协调器
// ============================================================================

@MainActor
@Observable
final class AppState {
    private let preferences: PreferencesStore
    private let engine: DockClickEngine
    private let launchAtLoginManager: LaunchAtLoginManager
    private let isTestEnvironment: Bool

    private var permissionPollingTask: Task<Void, Never>?

    var isEnabled: Bool {
        didSet {
            preferences.isEnabled = isEnabled
            syncEngineWithCurrentState()
        }
    }

    var behavior: MinimizeBehavior {
        didSet {
            preferences.behavior = behavior
            engine.config = preferences.makePolicyConfig()
        }
    }

    var fallbackToHideWhenUnminimizable: Bool {
        didSet {
            preferences.fallbackToHideWhenUnminimizable = fallbackToHideWhenUnminimizable
            engine.config = preferences.makePolicyConfig()
        }
    }

    var excludedApps: [ExcludedAppEntry] {
        didSet {
            preferences.excludedApps = excludedApps
            engine.config = preferences.makePolicyConfig()
        }
    }

    private(set) var hasAccessibilityPermission: Bool
    private(set) var engineStatus: EngineStatus = .stopped
    private(set) var lastAction: LastActionRecord?
    private(set) var launchAtLoginEnabled: Bool
    private(set) var launchAtLoginError: String?

    init(
        preferences: PreferencesStore = PreferencesStore(),
        launchAtLoginManager: LaunchAtLoginManager = LaunchAtLoginManager(),
        isTestEnvironment: Bool = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    ) {
        self.preferences = preferences
        self.launchAtLoginManager = launchAtLoginManager
        self.isTestEnvironment = isTestEnvironment

        let initialEnabled = preferences.isEnabled
        let initialBehavior = preferences.behavior
        let initialFallback = preferences.fallbackToHideWhenUnminimizable
        let initialExcluded = preferences.excludedApps

        self.isEnabled = initialEnabled
        self.behavior = initialBehavior
        self.fallbackToHideWhenUnminimizable = initialFallback
        self.excludedApps = initialExcluded
        self.hasAccessibilityPermission = isTestEnvironment ? false : AccessibilityPermission.isTrusted
        self.launchAtLoginEnabled = isTestEnvironment ? false : launchAtLoginManager.isEnabled

        let policyConfig = preferences.makePolicyConfig()
        self.engine = DockClickEngine(config: policyConfig)

        self.engine.onStatusChange = { [weak self] newStatus in
            self?.engineStatus = newStatus
        }
        self.engine.onActionExecuted = { [weak self] record in
            self?.lastAction = record
        }

        if !isTestEnvironment {
            syncEngineWithCurrentState()
            if !hasAccessibilityPermission {
                startPermissionPolling()
            }
        }
    }

    // ========================================================================
    // 权限检查与引导
    // ========================================================================

    func refreshPermissionStatus() {
        let trusted = AccessibilityPermission.isTrusted
        hasAccessibilityPermission = trusted
        launchAtLoginEnabled = launchAtLoginManager.isEnabled

        if trusted {
            stopPermissionPolling()
        } else {
            startPermissionPolling()
        }
        syncEngineWithCurrentState()
    }

    func requestAccessibilityPermission() {
        _ = AccessibilityPermission.requestPromptIfNeeded()
        AccessibilityPermission.openSystemSettings()
        startPermissionPolling()
    }

    func openAccessibilitySettings() {
        AccessibilityPermission.openSystemSettings()
        startPermissionPolling()
    }

    // ========================================================================
    // 登录自启动与排除名单管理
    // ========================================================================

    func setLaunchAtLogin(_ enabled: Bool) {
        let result = launchAtLoginManager.setEnabled(enabled)
        launchAtLoginEnabled = result.isEnabled
        launchAtLoginError = result.errorMessage
    }

    var launchAtLoginHint: String {
        launchAtLoginError ?? launchAtLoginManager.statusDescription
    }

    func addExcludedApp(bundleIdentifier: String, displayName: String) {
        let normalizedID = bundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedID.isEmpty else { return }
        guard !excludedApps.contains(where: { $0.bundleIdentifier.caseInsensitiveCompare(normalizedID) == .orderedSame }) else {
            return
        }
        excludedApps.append(ExcludedAppEntry(bundleIdentifier: normalizedID, displayName: displayName))
        excludedApps.sort { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
    }

    func removeExcludedApp(bundleIdentifier: String) {
        excludedApps.removeAll { $0.bundleIdentifier.caseInsensitiveCompare(bundleIdentifier) == .orderedSame }
    }

    /// 返回当前正在运行且具有常规 Dock 图标的应用列表，供用户快速加入排除名单。
    func runningRegularApps() -> [ExcludedAppEntry] {
        let ownBundleID = Bundle.main.bundleIdentifier?.lowercased()
        let excludedIDs = Set(excludedApps.map { $0.bundleIdentifier.lowercased() })

        return NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { app -> ExcludedAppEntry? in
                guard let bundleID = app.bundleIdentifier,
                      bundleID.lowercased() != ownBundleID,
                      !excludedIDs.contains(bundleID.lowercased()) else {
                    return nil
                }
                let name = app.localizedName ?? bundleID
                return ExcludedAppEntry(bundleIdentifier: bundleID, displayName: name)
            }
            .sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
    }

    // ========================================================================
    // 内部引擎同步与权限轮询
    // ========================================================================

    private func syncEngineWithCurrentState() {
        engine.config = preferences.makePolicyConfig()
        guard !isTestEnvironment else { return }

        guard isEnabled else {
            engine.stop()
            return
        }

        guard hasAccessibilityPermission else {
            engine.stop()
            engineStatus = .waitingForPermission
            return
        }

        engine.start()
    }

    private func startPermissionPolling() {
        guard !isTestEnvironment, permissionPollingTask == nil else { return }
        permissionPollingTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self else { break }
                if AccessibilityPermission.isTrusted {
                    self.hasAccessibilityPermission = true
                    self.syncEngineWithCurrentState()
                    self.permissionPollingTask = nil
                    break
                }
            }
        }
    }

    private func stopPermissionPolling() {
        permissionPollingTask?.cancel()
        permissionPollingTask = nil
    }
}
