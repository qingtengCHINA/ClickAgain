// [INPUT]: 依赖 SwiftUI、AppKit、App/AppState、UI/Components/StatusBadgeView 与 UI/Components/StudioAttributionView
// [OUTPUT]: 提供菜单栏弹出控制面板 MenuBarPopoverView
// [POS]: UI 模块的主交互入口，由 ClickAgainApp 的 MenuBarExtra 呈现
// [PROTOCOL]: Update this header on change, then check GEMINI.md

import AppKit
import SwiftUI

struct MenuBarPopoverView: View {
    @Bindable var appState: AppState
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            headerSection

            if !appState.hasAccessibilityPermission {
                permissionBanner
            }

            Divider()

            behaviorSection

            Divider()

            quickTogglesSection

            if let lastAction = appState.lastAction {
                Divider()
                lastActionSection(lastAction)
            }

            Divider()

            footerSection
        }
        .padding(14)
        .frame(width: 300)
        .onAppear {
            appState.refreshPermissionStatus()
        }
    }

    // ========================================================================
    // 顶部标题与总开关
    // ========================================================================

    private var headerSection: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text("ClickAgain")
                        .font(.headline)
                    StatusBadgeView(status: appState.engineStatus)
                }
                Text("再次点击 Dock 图标收起当前应用")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                StudioAttributionView(font: .caption2)
            }

            Spacer(minLength: 8)

            Toggle("", isOn: $appState.isEnabled)
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.small)
                .accessibilityLabel("启用 ClickAgain")
        }
    }

    // ========================================================================
    // 辅助功能权限缺失提醒卡片
    // ========================================================================

    private var permissionBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("需要授予辅助功能权限", systemImage: "hand.raised.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.orange)

            Text("开启后即可识别 Dock 图标点击并自动最小化当前应用窗口，授权后将立即生效。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Button("前往授权") {
                    appState.requestAccessibilityPermission()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)

                Button("刷新状态") {
                    appState.refreshPermissionStatus()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(.orange.opacity(0.25), lineWidth: 1)
        )
    }

    // ========================================================================
    // 点击动作模式选择（最小化窗口 / 隐藏应用）
    // ========================================================================

    private var behaviorSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("点击动作")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            Picker("点击动作", selection: $appState.behavior) {
                ForEach(MinimizeBehavior.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            Text(appState.behavior.subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // ========================================================================
    // 快捷开关
    // ========================================================================

    private var quickTogglesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: Binding(
                get: { appState.launchAtLoginEnabled },
                set: { appState.setLaunchAtLogin($0) }
            )) {
                Text("开机自动启动")
                    .font(.subheadline)
            }
            .toggleStyle(.switch)
            .controlSize(.small)

            if let error = appState.launchAtLoginError {
                Text(error)
                    .font(.caption2)
                    .foregroundStyle(.orange)
            }
        }
    }

    // ========================================================================
    // 最近一次触发记录
    // ========================================================================

    private func lastActionSection(_ record: LastActionRecord) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "clock.arrow.circlepath")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(actionSummaryText(for: record))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer()
        }
    }

    private func actionSummaryText(for record: LastActionRecord) -> String {
        switch record.result {
        case .minimized(let count):
            "最近：已最小化 \(record.appName)（\(count) 个窗口）"
        case .hidApplication:
            "最近：已隐藏 \(record.appName)"
        case .skippedNoVisibleWindow:
            "最近：\(record.appName) 无可见窗口"
        case .skippedFullscreenOnly:
            "最近：已跳过全屏窗口 \(record.appName)"
        case .failed:
            "最近：操作 \(record.appName) 失败"
        }
    }

    // ========================================================================
    // 底部菜单操作区（偏好设置 / 退出应用）
    // ========================================================================

    private var footerSection: some View {
        VStack(spacing: 4) {
            MenuActionRow(
                title: "偏好设置…",
                systemImage: "gearshape",
                shortcutHint: "⌘,"
            ) {
                openSettingsWindow()
            }
            .keyboardShortcut(",", modifiers: .command)

            MenuActionRow(
                title: "退出应用",
                systemImage: "power",
                shortcutHint: "⌘Q",
                isDestructive: true
            ) {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q", modifiers: .command)
        }
    }

    private func openSettingsWindow() {
        openWindow(id: ClickAgainApp.settingsWindowID)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }
}

// ============================================================================
// 菜单栏底部标准操作行（全宽可点击 + 悬停高亮）
// ============================================================================

private struct MenuActionRow: View {
    let title: String
    let systemImage: String
    var shortcutHint: String? = nil
    var isDestructive: Bool = false
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.subheadline)
                    .frame(width: 16, alignment: .center)
                Text(title)
                    .font(.subheadline)
                Spacer()
                if let shortcutHint {
                    Text(shortcutHint)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
            .foregroundStyle(isDestructive && isHovering ? .red : .primary)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(isHovering ? Color.primary.opacity(0.08) : .clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovering = hovering
        }
    }
}
