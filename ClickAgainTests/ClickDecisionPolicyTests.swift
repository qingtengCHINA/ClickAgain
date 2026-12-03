// [INPUT]: 依赖 Testing 框架与 @testable import ClickAgain 核心判定与持久化模块
// [OUTPUT]: 验证 ClickDecisionPolicy、三层应用匹配、边缘预过滤与 PreferencesStore 的全部边界场景
// [POS]: ClickAgainTests 单元测试模块的核心测试集
// [PROTOCOL]: Update this header on change, then check GEMINI.md

import CoreGraphics
import Foundation
import Testing
@testable import ClickAgain

// ============================================================================
// Dock 点击判定策略单元测试
// ============================================================================

@Suite("ClickDecisionPolicy 判定逻辑")
struct ClickDecisionPolicyTests {

    private let mailApp = RunningAppSnapshot(
        processIdentifier: 4201,
        bundleIdentifier: "com.apple.mail",
        bundleURL: URL(fileURLWithPath: "/System/Applications/Mail.app"),
        localizedName: "邮件",
        isHidden: false
    )

    private let mailDockItem = DockItemInfo(
        title: "邮件",
        bundleURL: URL(fileURLWithPath: "/System/Applications/Mail.app"),
        resolvedBundleIdentifier: "com.apple.mail",
        isRunning: true,
        subrole: "AXApplicationDockItem"
    )

    // ------------------------------------------------------------------------
    // 正常触发路径
    // ------------------------------------------------------------------------

    @Test("前台应用再次单击其 Dock 图标时触发最小化")
    func activeAppSingleClickTriggersMinimize() throws {
        let downResult = ClickDecisionPolicy.evaluateMouseDown(
            location: CGPoint(x: 500, y: 1050),
            timestamp: 100.0,
            clickCount: 1,
            modifiers: [],
            dockItem: mailDockItem,
            frontmostApp: mailApp,
            hasVisibleWindow: true,
            config: .default
        )

        let record = try downResult.get()
        let decision = ClickDecisionPolicy.evaluateMouseUp(
            downRecord: record,
            upLocation: CGPoint(x: 502, y: 1051),
            upTimestamp: 100.12,
            modifiers: [],
            releaseDockItem: mailDockItem,
            lastTriggeredTimestamp: nil,
            config: .default
        )

        #expect(decision == .perform(target: mailApp, behavior: .minimizeWindows))
    }

    @Test("隐藏模式下返回 hideApplication 决策")
    func hideModeReturnsHideBehavior() throws {
        var config = ClickPolicyConfig.default
        config.behavior = .hideApplication

        let record = try ClickDecisionPolicy.evaluateMouseDown(
            location: CGPoint(x: 500, y: 1050),
            timestamp: 200.0,
            clickCount: 1,
            modifiers: [],
            dockItem: mailDockItem,
            frontmostApp: mailApp,
            hasVisibleWindow: true,
            config: config
        ).get()

        let decision = ClickDecisionPolicy.evaluateMouseUp(
            downRecord: record,
            upLocation: CGPoint(x: 500, y: 1050),
            upTimestamp: 200.08,
            modifiers: [],
            releaseDockItem: mailDockItem,
            lastTriggeredTimestamp: nil,
            config: config
        )

        #expect(decision == .perform(target: mailApp, behavior: .hideApplication))
    }

    // ------------------------------------------------------------------------
    // 防误触与边界条件
    // ------------------------------------------------------------------------

    @Test("点击非前台应用图标时不拦截，交给系统切换前台")
    func clickingBackgroundAppIsIgnored() {
        let safariApp = RunningAppSnapshot(
            processIdentifier: 4300,
            bundleIdentifier: "com.apple.Safari",
            bundleURL: URL(fileURLWithPath: "/Applications/Safari.app"),
            localizedName: "Safari 浏览器",
            isHidden: false
        )

        let result = ClickDecisionPolicy.evaluateMouseDown(
            location: CGPoint(x: 500, y: 1050),
            timestamp: 100.0,
            clickCount: 1,
            modifiers: [],
            dockItem: mailDockItem,
            frontmostApp: safariApp,
            hasVisibleWindow: true,
            config: .default
        )

        #expect(result == .failure(.notFrontmostApp))
    }

    @Test("前台应用无可见窗口时不拦截，允许系统重新打开或恢复最小化窗口")
    func zeroVisibleWindowsAllowsSystemReopen() {
        let result = ClickDecisionPolicy.evaluateMouseDown(
            location: CGPoint(x: 500, y: 1050),
            timestamp: 100.0,
            clickCount: 1,
            modifiers: [],
            dockItem: mailDockItem,
            frontmostApp: mailApp,
            hasVisibleWindow: false,
            config: .default
        )

        #expect(result == .failure(.noVisibleWindow))
    }

    @Test("拖拽图标超过位移阈值时忽略")
    func draggingDockIconIsIgnored() throws {
        let record = try ClickDecisionPolicy.evaluateMouseDown(
            location: CGPoint(x: 500, y: 1050),
            timestamp: 100.0,
            clickCount: 1,
            modifiers: [],
            dockItem: mailDockItem,
            frontmostApp: mailApp,
            hasVisibleWindow: true,
            config: .default
        ).get()

        let decision = ClickDecisionPolicy.evaluateMouseUp(
            downRecord: record,
            upLocation: CGPoint(x: 530, y: 1050),
            upTimestamp: 100.15,
            modifiers: [],
            releaseDockItem: mailDockItem,
            lastTriggeredTimestamp: nil,
            config: .default
        )

        #expect(decision == .ignore(.dragExceeded))
    }

    @Test("长按图标超过时长阈值时忽略，保留右键菜单体验")
    func longPressDockIconIsIgnored() throws {
        let record = try ClickDecisionPolicy.evaluateMouseDown(
            location: CGPoint(x: 500, y: 1050),
            timestamp: 100.0,
            clickCount: 1,
            modifiers: [],
            dockItem: mailDockItem,
            frontmostApp: mailApp,
            hasVisibleWindow: true,
            config: .default
        ).get()

        let decision = ClickDecisionPolicy.evaluateMouseUp(
            downRecord: record,
            upLocation: CGPoint(x: 500, y: 1050),
            upTimestamp: 100.80,
            modifiers: [],
            releaseDockItem: mailDockItem,
            lastTriggeredTimestamp: nil,
            config: .default
        )

        #expect(decision == .ignore(.longPressExceeded))
    }

    @Test("按住修饰键点击时忽略", arguments: [
        ModifierMask.command,
        ModifierMask.option,
        ModifierMask.control,
        ModifierMask.shift,
    ])
    func modifierClickIsIgnored(modifier: ModifierMask) {
        let result = ClickDecisionPolicy.evaluateMouseDown(
            location: CGPoint(x: 500, y: 1050),
            timestamp: 100.0,
            clickCount: 1,
            modifiers: modifier,
            dockItem: mailDockItem,
            frontmostApp: mailApp,
            hasVisibleWindow: true,
            config: .default
        )

        #expect(result == .failure(.modifierHeld))
    }

    @Test("排除名单中的应用不会被触发")
    func excludedAppIsIgnored() {
        var config = ClickPolicyConfig.default
        config.excludedBundleIdentifiers = ["com.apple.mail"]

        let result = ClickDecisionPolicy.evaluateMouseDown(
            location: CGPoint(x: 500, y: 1050),
            timestamp: 100.0,
            clickCount: 1,
            modifiers: [],
            dockItem: mailDockItem,
            frontmostApp: mailApp,
            hasVisibleWindow: true,
            config: config
        )

        #expect(result == .failure(.excludedApp))
    }

    @Test("冷却窗口内的重复点击会被防抖过滤")
    func rapidClickWithinCooldownIsIgnored() throws {
        let record = try ClickDecisionPolicy.evaluateMouseDown(
            location: CGPoint(x: 500, y: 1050),
            timestamp: 100.10,
            clickCount: 1,
            modifiers: [],
            dockItem: mailDockItem,
            frontmostApp: mailApp,
            hasVisibleWindow: true,
            config: .default
        ).get()

        let decision = ClickDecisionPolicy.evaluateMouseUp(
            downRecord: record,
            upLocation: CGPoint(x: 500, y: 1050),
            upTimestamp: 100.18,
            modifiers: [],
            releaseDockItem: mailDockItem,
            lastTriggeredTimestamp: 100.0,
            config: .default
        )

        #expect(decision == .ignore(.cooldownActive))
    }

    @Test("点击废纸篓或文件夹等非应用 Dock 项时忽略")
    func nonApplicationDockItemIsIgnored() {
        let trashItem = DockItemInfo(
            title: "废纸篓",
            bundleURL: nil,
            resolvedBundleIdentifier: nil,
            isRunning: true,
            subrole: "AXTrashDockItem"
        )

        let result = ClickDecisionPolicy.evaluateMouseDown(
            location: CGPoint(x: 900, y: 1050),
            timestamp: 100.0,
            clickCount: 1,
            modifiers: [],
            dockItem: trashItem,
            frontmostApp: mailApp,
            hasVisibleWindow: true,
            config: .default
        )

        #expect(result == .failure(.notDockApplicationItem))
    }

    // ------------------------------------------------------------------------
    // 三层应用匹配与屏幕边缘过滤
    // ------------------------------------------------------------------------

    @Test("Safari Cryptex 路径不同但 Bundle ID 相同仍精确匹配")
    func cryptexSafariMatchesByBundleID() {
        let safariDock = DockItemInfo(
            title: "Safari 浏览器",
            bundleURL: URL(fileURLWithPath: "/Applications/Safari.app"),
            resolvedBundleIdentifier: "com.apple.Safari",
            isRunning: true,
            subrole: "AXApplicationDockItem"
        )
        let safariRunning = RunningAppSnapshot(
            processIdentifier: 888,
            bundleIdentifier: "com.apple.safari",
            bundleURL: URL(fileURLWithPath: "/System/Cryptexes/App/System/Applications/Safari.app"),
            localizedName: "Safari",
            isHidden: false
        )

        #expect(ClickDecisionPolicy.matches(dockItem: safariDock, runningApp: safariRunning))
    }

    @Test("屏内中央区域点击被快速过滤，底部与左右边缘允许进入 AX 查询")
    func screenEdgePreFilter() {
        let mainScreen = CGRect(x: 0, y: 0, width: 1728, height: 1117)
        let screens = [mainScreen]

        #expect(!ClickDecisionPolicy.isNearAnyScreenEdge(point: CGPoint(x: 860, y: 500), screenBounds: screens))
        #expect(ClickDecisionPolicy.isNearAnyScreenEdge(point: CGPoint(x: 860, y: 1080), screenBounds: screens))
        #expect(ClickDecisionPolicy.isNearAnyScreenEdge(point: CGPoint(x: 40, y: 500), screenBounds: screens))
        #expect(ClickDecisionPolicy.isNearAnyScreenEdge(point: CGPoint(x: 1690, y: 500), screenBounds: screens))
    }
}

// ============================================================================
// PreferencesStore 持久化测试
// ============================================================================

@Suite("PreferencesStore 持久化读写")
@MainActor
struct PreferencesStoreTests {

    @Test("偏好设置写入后能正确还原并生成策略配置")
    func preferencesRoundTrip() throws {
        let suiteName = "com.clickagain.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = PreferencesStore(defaults: defaults)
        #expect(store.isEnabled == true)
        #expect(store.behavior == .minimizeWindows)
        #expect(store.excludedApps.isEmpty)

        store.isEnabled = false
        store.behavior = .hideApplication
        store.fallbackToHideWhenUnminimizable = false
        store.excludedApps = [
            ExcludedAppEntry(bundleIdentifier: "com.apple.finder", displayName: "访达")
        ]

        let reloaded = PreferencesStore(defaults: defaults)
        let config = reloaded.makePolicyConfig()
        #expect(config.isEnabled == false)
        #expect(config.behavior == .hideApplication)
        #expect(config.fallbackToHideWhenUnminimizable == false)
        #expect(config.excludedBundleIdentifiers == ["com.apple.finder"])
    }
}
