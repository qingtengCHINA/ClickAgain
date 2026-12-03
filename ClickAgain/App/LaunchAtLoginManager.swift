// [INPUT]: 依赖 ServiceManagement (SMAppService) 与 os.Logger
// [OUTPUT]: 提供开机自启动状态读取与注册/注销封装 LaunchAtLoginManager
// [POS]: App 模块的系统登录项控制器，供 AppState 与设置页面调用
// [PROTOCOL]: Update this header on change, then check GEMINI.md

import Foundation
import ServiceManagement
import os

// ============================================================================
// 开机自启动管理器（基于现代 SMAppService.mainApp）
// ============================================================================

@MainActor
final class LaunchAtLoginManager {
    private static let logger = Logger(subsystem: "com.clickagain.app", category: "LaunchAtLogin")

    var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    var statusDescription: String {
        switch SMAppService.mainApp.status {
        case .enabled:
            "已开启开机自启动"
        case .requiresApproval:
            "需在“系统设置 → 通用 → 登录项”中批准"
        case .notRegistered:
            "未开启"
        case .notFound:
            "请先将应用移入“应用程序”文件夹后开启"
        @unknown default:
            "未知状态"
        }
    }

    /// 切换登录项开关，返回最新是否成功生效以及可选错误提示。
    func setEnabled(_ enabled: Bool) -> (isEnabled: Bool, errorMessage: String?) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            return (isEnabled, nil)
        } catch {
            Self.logger.error("切换开机自启动失败: \(error.localizedDescription, privacy: .public)")
            return (isEnabled, "设置开机自启动失败：请确保应用位于“应用程序”目录中。")
        }
    }
}
