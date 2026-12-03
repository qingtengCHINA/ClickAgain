// [INPUT]: 依赖 SwiftUI、AppKit、App/AppState、UI/MenuBarPopoverView 与 UI/SettingsView
// [OUTPUT]: 定义应用入口 ClickAgainApp（MenuBarExtra 菜单栏常驻与按需打开的设置窗口）
// [POS]: App 模块的主入口点，装配全局 AppState 并声明应用全部 Scene
// [PROTOCOL]: Update this header on change, then check GEMINI.md

import AppKit
import SwiftUI

@MainActor
final class AppLifecycleDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        let isTesting = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        guard !isTesting else { return }

        // 首次启动且尚未授权时主动弹出系统辅助功能授权引导
        if !AccessibilityPermission.isTrusted {
            _ = AccessibilityPermission.requestPromptIfNeeded()
        }
    }
}

@main
struct ClickAgainApp: App {
    static let settingsWindowID = "clickagain-settings"

    @NSApplicationDelegateAdaptor(AppLifecycleDelegate.self) private var appDelegate
    @State private var appState = AppState()

    var body: some Scene {
        MenuBarExtra {
            MenuBarPopoverView(appState: appState)
        } label: {
            Image(systemName: menuBarSymbolName)
                .accessibilityLabel("ClickAgain")
        }
        .menuBarExtraStyle(.window)

        Window("ClickAgain 偏好设置", id: Self.settingsWindowID) {
            SettingsView(appState: appState)
        }
        .windowResizability(.contentSize)
        .defaultPosition(.center)
    }

    private var menuBarSymbolName: String {
        switch appState.engineStatus {
        case .running:
            "dock.arrow.down.rectangle"
        case .waitingForPermission, .failed:
            "exclamationmark.triangle"
        case .stopped:
            "dock.rectangle"
        }
    }
}
