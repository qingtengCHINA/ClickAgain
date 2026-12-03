// [INPUT]: 依赖 Observation、AppKit、Core 模块（引擎、权限与 ReleaseUpdater）、Storage/PreferencesStore、App/LaunchAtLoginManager
// [OUTPUT]: 提供全局可观察应用状态协调器 AppState，统一驱动菜单栏界面、设置窗口、底层监听引擎与在线更新流程
// [POS]: App 模块的状态中枢，连接 SwiftUI 视图层、Dock 事件引擎与 GitHub Release 更新服务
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
    private let updater: ReleaseUpdater
    private let isTestEnvironment: Bool

    private var permissionPollingTask: Task<Void, Never>?
    private var updateTask: Task<Void, Never>?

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
    private(set) var updateStatus: UpdateStatus = .idle

    var currentVersionString: String {
        updater.currentVersionString
    }

    init(
        preferences: PreferencesStore = PreferencesStore(),
        launchAtLoginManager: LaunchAtLoginManager = LaunchAtLoginManager(),
        updater: ReleaseUpdater = ReleaseUpdater(),
        isTestEnvironment: Bool = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    ) {
        self.preferences = preferences
        self.launchAtLoginManager = launchAtLoginManager
        self.updater = updater
        self.isTestEnvironment = isTestEnvironment

        self.isEnabled = preferences.isEnabled
        self.behavior = preferences.behavior
        self.fallbackToHideWhenUnminimizable = preferences.fallbackToHideWhenUnminimizable
        self.excludedApps = preferences.excludedApps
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
            scheduleSilentStartupUpdateCheck()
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
    // GitHub Release 实时检查更新与一键更新
    // ========================================================================

    func checkForUpdates(silentOnFailure: Bool = false) {
        guard !isTestEnvironment else { return }
        if case .downloading = updateStatus { return }
        if case .installing = updateStatus { return }

        updateTask?.cancel()
        if !silentOnFailure {
            updateStatus = .checking
        }

        updateTask = Task { [weak self] in
            guard let self else { return }
            do {
                let release = try await self.updater.fetchLatestRelease()
                guard !Task.isCancelled else { return }
                if let updateInfo = try ReleaseUpdater.evaluate(
                    release: release,
                    currentVersion: self.updater.currentVersion
                ) {
                    self.updateStatus = .updateAvailable(updateInfo)
                } else {
                    self.updateStatus = .upToDate(latestVersion: release.tagName, checkedAt: Date())
                }
            } catch {
                guard !Task.isCancelled else { return }
                if !silentOnFailure {
                    self.updateStatus = .failed(error.localizedDescription)
                }
            }
        }
    }

    func installAvailableUpdate() {
        guard case .updateAvailable(let info) = updateStatus else { return }
        updateTask?.cancel()
        updateStatus = .downloading(progress: 0, targetVersion: info.tagName)

        updateTask = Task { [weak self] in
            guard let self else { return }
            do {
                try await self.updater.downloadAndInstall(
                    update: info,
                    onProgress: { [weak self] progress in
                        self?.updateStatus = .downloading(progress: progress, targetVersion: info.tagName)
                    },
                    onStageInstalling: { [weak self] in
                        self?.updateStatus = .installing(targetVersion: info.tagName)
                    }
                )
            } catch {
                guard !Task.isCancelled else { return }
                self.updateStatus = .failed(error.localizedDescription)
            }
        }
    }

    func openReleasePage() {
        let targetURL = updateStatus.availableUpdate?.releasePageURL ?? ReleaseUpdater.releasesPageURL
        NSWorkspace.shared.open(targetURL)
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
    // 内部引擎同步、权限轮询与静默启动检查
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

    private func scheduleSilentStartupUpdateCheck() {
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, let self else { return }
            self.checkForUpdates(silentOnFailure: true)
        }
    }
}
