// [INPUT]: 依赖 AppKit (NSRunningApplication)、ApplicationServices (AXUIElement)、CoreGraphics (CGWindowList) 与 DockClickModels
// [OUTPUT]: 提供当前空间可见窗口检测与窗口最小化/应用隐藏执行能力
// [POS]: Core 模块的窗口执行器，被 DockClickEngine 在判定通过后调用
// [PROTOCOL]: Update this header on change, then check GEMINI.md

import AppKit
import ApplicationServices
import CoreGraphics
import Foundation
import os

// ============================================================================
// 窗口控制器：检测当前空间可见窗口并执行最小化或隐藏
// ============================================================================

@MainActor
final class WindowController {
    private static let logger = Logger(subsystem: "com.clickagain.app", category: "WindowController")
    private static let fullScreenAttribute = "AXFullScreen"

    private static let minimizableSubroles: Set<String> = [
        kAXStandardWindowSubrole,
        kAXDialogSubrole,
        kAXFloatingWindowSubrole,
        kAXSystemFloatingWindowSubrole,
    ]

    /// 判断目标应用在当前桌面空间是否至少存在一个可见普通窗口。
    /// 使用 `.optionOnScreenOnly` 自动感知多桌面（Spaces），避免误隐藏位于其他空间的应用。
    func hasVisibleWindowOnCurrentSpace(for pid: pid_t) -> Bool {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let windowList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return false
        }

        for info in windowList {
            guard let ownerPID = info[kCGWindowOwnerPID as String] as? pid_t,
                  ownerPID == pid else {
                continue
            }

            // 仅统计普通窗口层（Layer 0），排除菜单栏、状态图标与悬浮提示
            let layer = info[kCGWindowLayer as String] as? Int ?? -1
            guard layer == 0 else { continue }

            let alpha = info[kCGWindowAlpha as String] as? Double ?? 1.0
            guard alpha > 0.01 else { continue }

            guard let boundsDict = info[kCGWindowBounds as String] as? [String: Any],
                  let bounds = CGRect(dictionaryRepresentation: boundsDict as CFDictionary),
                  bounds.width > 1,
                  bounds.height > 1 else {
                continue
            }

            return true
        }

        return false
    }

    /// 对目标应用执行最小化或隐藏操作。
    func performAction(
        _ behavior: MinimizeBehavior,
        on app: NSRunningApplication,
        fallbackToHide: Bool
    ) -> WindowActionResult {
        guard hasVisibleWindowOnCurrentSpace(for: app.processIdentifier) else {
            return .skippedNoVisibleWindow
        }

        switch behavior {
        case .hideApplication:
            return hideApplication(app)

        case .minimizeWindows:
            return minimizeVisibleWindows(of: app, fallbackToHide: fallbackToHide)
        }
    }

    // ========================================================================
    // 最小化与隐藏的具体实现
    // ========================================================================

    private func hideApplication(_ app: NSRunningApplication) -> WindowActionResult {
        if app.hide() {
            Self.logger.info("已隐藏应用: \(app.localizedName ?? "Unknown", privacy: .public)")
            return .hidApplication
        }
        return .failed("无法隐藏应用 \(app.localizedName ?? "")")
    }

    private func minimizeVisibleWindows(
        of app: NSRunningApplication,
        fallbackToHide: Bool
    ) -> WindowActionResult {
        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        var windowsRef: CFTypeRef?
        let copyStatus = AXUIElementCopyAttributeValue(
            appElement,
            kAXWindowsAttribute as CFString,
            &windowsRef
        )

        guard copyStatus == .success, let windows = windowsRef as? [AXUIElement], !windows.isEmpty else {
            if fallbackToHide {
                Self.logger.debug("AX 窗口列表不可用，回退为隐藏应用")
                return hideApplication(app)
            }
            return .skippedNoVisibleWindow
        }

        var minimizedCount = 0
        var fullscreenCount = 0

        for window in windows {
            // 跳过非标准窗口（例如 Finder 桌面背景层或不可见辅助面板）
            if let subrole = copyStringAttribute(kAXSubroleAttribute, from: window),
               !Self.minimizableSubroles.contains(subrole) {
                continue
            }

            // 跳过已经最小化的窗口
            if copyBoolAttribute(kAXMinimizedAttribute, from: window) == true {
                continue
            }

            // 原生全屏窗口不支持 AXMinimized，跳过以避免异常状态
            if copyBoolAttribute(Self.fullScreenAttribute, from: window) == true {
                fullscreenCount += 1
                continue
            }

            var isSettable = DarwinBoolean(false)
            let settableStatus = AXUIElementIsAttributeSettable(
                window,
                kAXMinimizedAttribute as CFString,
                &isSettable
            )
            guard settableStatus == .success, isSettable.boolValue else {
                continue
            }

            let setStatus = AXUIElementSetAttributeValue(
                window,
                kAXMinimizedAttribute as CFString,
                kCFBooleanTrue
            )
            if setStatus == .success {
                minimizedCount += 1
            }
        }

        if minimizedCount > 0 {
            Self.logger.info(
                "已最小化 \(app.localizedName ?? "Unknown", privacy: .public) 的 \(minimizedCount) 个窗口"
            )
            return .minimized(windowCount: minimizedCount)
        }

        if fullscreenCount > 0 {
            Self.logger.info("目标应用当前仅存在原生全屏窗口，已跳过最小化")
            return .skippedFullscreenOnly
        }

        if fallbackToHide {
            Self.logger.debug("目标应用无支持 AXMinimized 的标准窗口，回退为隐藏应用")
            return hideApplication(app)
        }

        return .skippedNoVisibleWindow
    }

    private func copyStringAttribute(_ attribute: String, from element: AXUIElement) -> String? {
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        guard status == .success else { return nil }
        return value as? String
    }

    private func copyBoolAttribute(_ attribute: String, from element: AXUIElement) -> Bool? {
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        guard status == .success else { return nil }
        return (value as? NSNumber)?.boolValue
    }
}
