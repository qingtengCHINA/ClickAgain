// [INPUT]: 依赖 ApplicationServices (AXIsProcessTrusted) 与 AppKit (NSWorkspace)
// [OUTPUT]: 提供辅助功能权限查询、系统弹窗申请与跳转系统设置页面的能力
// [POS]: Core 模块的权限边界封装，供 AppState 与设置界面调用
// [PROTOCOL]: Update this header on change, then check GEMINI.md

import AppKit
import ApplicationServices
import Foundation

enum AccessibilityPermission {

    /// 查询当前进程是否已获授辅助功能权限（不触发系统弹窗）。
    static var isTrusted: Bool {
        AXIsProcessTrusted()
    }

    /// 查询权限并在未授权时弹出 macOS 系统授权引导提示。
    @discardableResult
    static func requestPromptIfNeeded() -> Bool {
        // 使用字面量键名避免 Swift 6 并发模式下全局 C 字符串常量的并发告警
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    /// 打开系统设置 -> 隐私与安全性 -> 辅助功能面板。
    static func openSystemSettings() {
        guard let url = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        ) else {
            return
        }
        NSWorkspace.shared.open(url)
    }
}
