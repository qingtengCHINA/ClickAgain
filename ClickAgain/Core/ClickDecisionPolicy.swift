// [INPUT]: 依赖 Core/DockClickModels 中的值类型与配置定义
// [OUTPUT]: 提供无副作用的 Dock 点击判定规则、三层应用匹配算法与屏幕边缘预过滤函数
// [POS]: Core 模块的纯业务逻辑核心，被 DockClickEngine 调用并由 ClickDecisionPolicyTests 覆盖测试
// [PROTOCOL]: Update this header on change, then check GEMINI.md

import CoreGraphics
import Foundation

// ============================================================================
// 纯函数判定引擎（零系统副作用，100% 确定性）
// ============================================================================

enum ClickDecisionPolicy {

    /// 快速判断点击坐标是否位于任意显示器的底/左/右边缘区域，过滤绝大多数屏内普通点击。
    static func isNearAnyScreenEdge(
        point: CGPoint,
        screenBounds: [CGRect],
        margin: CGFloat = 220
    ) -> Bool {
        guard !screenBounds.isEmpty else { return true }
        for rect in screenBounds {
            guard rect.contains(point) else { continue }
            let nearBottom = (rect.maxY - point.y) <= margin
            let nearLeft = (point.x - rect.minX) <= margin
            let nearRight = (rect.maxX - point.x) <= margin
            if nearBottom || nearLeft || nearRight {
                return true
            }
        }
        return false
    }

    /// 三层匹配算法：判断 Dock 图标是否对应给定的正在运行应用。
    /// 1. 优先比较 Bundle Identifier（最可靠，兼容 Safari Cryptex 路径与多语言本地化名称）
    /// 2. 其次比较解析软链接后的标准化 Bundle URL
    /// 3. 最后在双方无冲突 Bundle ID 时回退到应用名称比对
    static func matches(dockItem: DockItemInfo, runningApp: RunningAppSnapshot) -> Bool {
        if let dockBundleID = normalizedIdentifier(dockItem.resolvedBundleIdentifier),
           let appBundleID = normalizedIdentifier(runningApp.bundleIdentifier) {
            return dockBundleID == appBundleID
        }

        if let dockURL = normalizedURL(dockItem.bundleURL),
           let appURL = normalizedURL(runningApp.bundleURL) {
            if dockURL == appURL {
                return true
            }
        }

        if let dockTitle = dockItem.title?.trimmingCharacters(in: .whitespacesAndNewlines),
           let appName = runningApp.localizedName?.trimmingCharacters(in: .whitespacesAndNewlines),
           !dockTitle.isEmpty,
           !appName.isEmpty {
            return dockTitle.localizedCaseInsensitiveCompare(appName) == .orderedSame
        }

        return false
    }

    /// 评估鼠标按下事件是否应当进入候选跟踪。
    static func evaluateMouseDown(
        location: CGPoint,
        timestamp: TimeInterval,
        clickCount: Int64,
        modifiers: ModifierMask,
        dockItem: DockItemInfo?,
        frontmostApp: RunningAppSnapshot?,
        hasVisibleWindow: Bool,
        config: ClickPolicyConfig
    ) -> Result<MouseDownRecord, IgnoreReason> {
        guard config.isEnabled else {
            return .failure(.disabled)
        }
        guard modifiers.intersection(.anyBlockingModifier).isEmpty else {
            return .failure(.modifierHeld)
        }
        guard clickCount == 1 else {
            return .failure(.notSingleClick)
        }
        guard let dockItem, dockItem.isApplicationDockItem else {
            return .failure(.notDockApplicationItem)
        }
        guard dockItem.isRunning else {
            return .failure(.appNotRunning)
        }
        guard let frontmostApp, matches(dockItem: dockItem, runningApp: frontmostApp) else {
            return .failure(.notFrontmostApp)
        }
        if let bundleID = normalizedIdentifier(frontmostApp.bundleIdentifier),
           config.excludedBundleIdentifiers.contains(where: { $0.lowercased() == bundleID }) {
            return .failure(.excludedApp)
        }
        guard !frontmostApp.isHidden else {
            return .failure(.appAlreadyHidden)
        }
        guard hasVisibleWindow else {
            return .failure(.noVisibleWindow)
        }

        return .success(
            MouseDownRecord(
                location: location,
                timestamp: timestamp,
                frontmostApp: frontmostApp,
                dockItem: dockItem
            )
        )
    }

    /// 评估鼠标抬起事件是否构成一次有效的“再次点击最小化/隐藏”。
    static func evaluateMouseUp(
        downRecord: MouseDownRecord,
        upLocation: CGPoint,
        upTimestamp: TimeInterval,
        modifiers: ModifierMask,
        releaseDockItem: DockItemInfo?,
        lastTriggeredTimestamp: TimeInterval?,
        config: ClickPolicyConfig
    ) -> ClickDecision {
        guard config.isEnabled else {
            return .ignore(.disabled)
        }
        guard modifiers.intersection(.anyBlockingModifier).isEmpty else {
            return .ignore(.modifierHeld)
        }

        let dragDistance = hypot(
            upLocation.x - downRecord.location.x,
            upLocation.y - downRecord.location.y
        )
        guard dragDistance <= config.maxDragDistance else {
            return .ignore(.dragExceeded)
        }

        let duration = upTimestamp - downRecord.timestamp
        guard duration >= 0, duration <= config.maxClickDuration else {
            return .ignore(.longPressExceeded)
        }

        guard let releaseDockItem,
              releaseDockItem.isApplicationDockItem,
              matches(dockItem: releaseDockItem, runningApp: downRecord.frontmostApp) else {
            return .ignore(.differentDockItemOnRelease)
        }

        if let lastTriggeredTimestamp,
           (upTimestamp - lastTriggeredTimestamp) < config.cooldownInterval {
            return .ignore(.cooldownActive)
        }

        return .perform(target: downRecord.frontmostApp, behavior: config.behavior)
    }

    // ========================================================================
    // 内部规范化辅助
    // ========================================================================

    private static func normalizedIdentifier(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return nil
        }
        return trimmed.lowercased()
    }

    private static func normalizedURL(_ url: URL?) -> URL? {
        url?.standardizedFileURL.resolvingSymlinksInPath()
    }
}
