// [INPUT]: 依赖 ApplicationServices (AXUIElement)、AppKit (NSRunningApplication)、CoreGraphics 与 DockClickModels
// [OUTPUT]: 提供根据屏幕坐标命中的 Dock 图标解析能力与显示器矩形查询能力
// [POS]: Core 模块的 Dock 辅助功能探针，被 DockClickEngine 用于识别被点击的 Dock 应用图标
// [PROTOCOL]: Update this header on change, then check GEMINI.md

import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

// ============================================================================
// Dock 辅助功能探针：定位并解析被点击的 Dock 图标
// ============================================================================

@MainActor
final class DockInspector {
    private static let dockBundleIdentifier = "com.apple.dock"
    private static let isApplicationRunningAttribute = "AXIsApplicationRunning"

    private var cachedDockPID: pid_t?
    private var cachedDockElement: AXUIElement?
    private var bundleIdentifierCache: [URL: String?] = [:]

    /// 返回当前所有活跃显示器的 Quartz 全局坐标系矩形（与 CGEvent.location 坐标系一致）。
    func activeDisplayBounds() -> [CGRect] {
        var displayCount: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &displayCount) == .success, displayCount > 0 else {
            return []
        }

        var displays = Array(repeating: CGDirectDisplayID(0), count: Int(displayCount))
        guard CGGetActiveDisplayList(displayCount, &displays, &displayCount) == .success else {
            return []
        }

        return displays.prefix(Int(displayCount)).map { CGDisplayBounds($0) }
    }

    /// 根据 Quartz 屏幕坐标查询该点下方是否为 Dock 图标，并提取图标元数据。
    func dockItem(at point: CGPoint) -> DockItemInfo? {
        guard let dockElement = resolveDockElement() else {
            return nil
        }

        var hitElement: AXUIElement?
        let status = AXUIElementCopyElementAtPosition(
            dockElement,
            Float(point.x),
            Float(point.y),
            &hitElement
        )

        if status == .invalidUIElement || status == .cannotComplete {
            // Dock 进程可能重启过，清除缓存并重试一次
            invalidateDockCache()
            guard let refreshedElement = resolveDockElement() else {
                return nil
            }
            let retryStatus = AXUIElementCopyElementAtPosition(
                refreshedElement,
                Float(point.x),
                Float(point.y),
                &hitElement
            )
            guard retryStatus == .success, let element = hitElement else {
                return nil
            }
            return extractDockItemInfo(from: element)
        }

        guard status == .success, let element = hitElement else {
            return nil
        }

        return extractDockItemInfo(from: element)
    }

    /// 清除 Dock AX 引用缓存（例如系统唤醒或 Dock 重启后）。
    func invalidateDockCache() {
        cachedDockPID = nil
        cachedDockElement = nil
    }

    // ========================================================================
    // 私有 AX 属性读取与 Bundle ID 缓存
    // ========================================================================

    private func resolveDockElement() -> AXUIElement? {
        guard let dockApp = NSRunningApplication.runningApplications(
            withBundleIdentifier: Self.dockBundleIdentifier
        ).first else {
            invalidateDockCache()
            return nil
        }

        let pid = dockApp.processIdentifier
        if cachedDockPID == pid, let cachedDockElement {
            return cachedDockElement
        }

        let element = AXUIElementCreateApplication(pid)
        cachedDockPID = pid
        cachedDockElement = element
        return element
    }

    private func extractDockItemInfo(from element: AXUIElement) -> DockItemInfo? {
        // 某些情况下命中点落在子元素上，尝试向上查找 AXDockItem 节点
        let targetElement = findDockItemAncestor(startingAt: element) ?? element

        let subrole = copyStringAttribute(kAXSubroleAttribute, from: targetElement)
        let title = copyStringAttribute(kAXTitleAttribute, from: targetElement)
        let isRunning = copyBoolAttribute(Self.isApplicationRunningAttribute, from: targetElement) ?? false
        let url = copyURLAttribute(kAXURLAttribute, from: targetElement)
        let bundleID = url.flatMap { resolveBundleIdentifier(for: $0) }

        return DockItemInfo(
            title: title,
            bundleURL: url,
            resolvedBundleIdentifier: bundleID,
            isRunning: isRunning,
            subrole: subrole
        )
    }

    private func findDockItemAncestor(startingAt element: AXUIElement) -> AXUIElement? {
        var current: AXUIElement? = element
        for _ in 0..<4 {
            guard let node = current else { break }
            if copyStringAttribute(kAXRoleAttribute, from: node) == "AXDockItem" {
                return node
            }
            var parentRef: CFTypeRef?
            let status = AXUIElementCopyAttributeValue(node, kAXParentAttribute as CFString, &parentRef)
            guard status == .success, let parentRef, CFGetTypeID(parentRef) == AXUIElementGetTypeID() else {
                break
            }
            current = (parentRef as! AXUIElement)
        }
        return nil
    }

    private func resolveBundleIdentifier(for url: URL) -> String? {
        let key = url.standardizedFileURL
        if let cached = bundleIdentifierCache[key] {
            return cached
        }

        let resolvedURL = key.resolvingSymlinksInPath()
        let bundleID = Bundle(url: resolvedURL)?.bundleIdentifier
            ?? Bundle(url: key)?.bundleIdentifier

        // 控制缓存体积上限，防止长期运行无限增长
        if bundleIdentifierCache.count > 256 {
            bundleIdentifierCache.removeAll(keepingCapacity: true)
        }
        bundleIdentifierCache[key] = bundleID
        return bundleID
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
        if let number = value as? NSNumber {
            return number.boolValue
        }
        return nil
    }

    private func copyURLAttribute(_ attribute: String, from element: AXUIElement) -> URL? {
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        guard status == .success else { return nil }
        if let url = value as? URL {
            return url
        }
        if let string = value as? String {
            return URL(string: string)
        }
        return nil
    }
}
