// [INPUT]: 依赖 SwiftUI、AppKit、App/AppState、Core/ReleaseUpdater、StatusBadgeView 与 StudioAttributionView
// [OUTPUT]: 提供极简高级苹果风格的菜单栏弹出面板 MenuBarPopoverView（支持双模式卡片、实时检查更新、一键更新与退出应用）
// [POS]: UI 模块的主交互入口，由 ClickAgainApp 的 MenuBarExtra 呈现
// [PROTOCOL]: Update this header on change, then check GEMINI.md

import AppKit
import SwiftUI

// ============================================================================
// 状态栏主控制面板（极简苹果卡片分层设计）
// ============================================================================

struct MenuBarPopoverView: View {
    @Bindable var appState: AppState
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(spacing: 12) {
            heroHeaderCard

            if !appState.hasAccessibilityPermission {
                permissionNoticeCard
            }

            if shouldShowUpdateBanner {
                updateBannerCard
            }

            behaviorSelectorCard

            controlListCard

            actionFooterCard
        }
        .padding(14)
        .frame(width: 312)
        .onAppear {
            appState.refreshPermissionStatus()
        }
    }

    // ========================================================================
    // 1. 顶部品牌主卡：图标 + 名称 + 实时状态 + 总开关
    // ========================================================================

    private var heroHeaderCard: some View {
        HStack(spacing: 11) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 36, height: 36)
                .clipShape(RoundedRectangle(cornerRadius: 8.5, style: .continuous))
                .shadow(color: .black.opacity(0.10), radius: 4, y: 2)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text("ClickAgain")
                        .font(.system(size: 14.5, weight: .semibold))
                    statusDotPill
                }

                StudioAttributionView(font: .system(size: 11))
            }

            Spacer(minLength: 6)

            Toggle("", isOn: $appState.isEnabled)
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.small)
                .accessibilityLabel("启用 ClickAgain")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(cardBackground)
        .overlay(cardBorder)
    }

    private var statusDotPill: some View {
        let color: Color = switch appState.engineStatus {
        case .running: .green
        case .waitingForPermission: .orange
        case .stopped: .secondary
        case .failed: .red
        }

        return HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
            Text(appState.engineStatus.label)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(color)
        }
        .padding(.horizontal, 6.5)
        .padding(.vertical, 2)
        .background(color.opacity(0.12), in: Capsule())
    }

    // ========================================================================
    // 2. 辅助功能权限提醒卡片（仅缺失时优雅呈现）
    // ========================================================================

    private var permissionNoticeCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "hand.raised.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.orange)
                Text("需要辅助功能权限")
                    .font(.system(size: 12.5, weight: .semibold))
                Spacer()
                Button {
                    appState.refreshPermissionStatus()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("刷新权限状态")
            }

            Text("授权后立即生效，无需重启应用。")
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)

            Button {
                appState.requestAccessibilityPermission()
            } label: {
                Text("前往系统设置授权")
                    .font(.system(size: 12, weight: .medium))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
            .controlSize(.small)
        }
        .padding(11)
        .background(.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(.orange.opacity(0.24), lineWidth: 0.75)
        )
    }

    // ========================================================================
    // 3. 实时新版本与一键更新横幅（发现更新/下载/安装/报错时自动呈现）
    // ========================================================================

    private var shouldShowUpdateBanner: Bool {
        switch appState.updateStatus {
        case .updateAvailable, .downloading, .installing, .failed:
            true
        default:
            false
        }
    }

    @ViewBuilder
    private var updateBannerCard: some View {
        switch appState.updateStatus {
        case .updateAvailable(let info):
            HStack(spacing: 10) {
                Image(systemName: "sparkles")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 26, height: 26)
                    .background(Color.accentColor.opacity(0.12), in: Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text("发现新版本 \(info.tagName)")
                        .font(.system(size: 12.5, weight: .semibold))
                    Text(info.formattedSize.map { "安装包大小 \($0)" } ?? "来自 GitHub Releases")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 4)

                Button("一键更新") {
                    appState.installAvailableUpdate()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
            .padding(11)
            .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.accentColor.opacity(0.22), lineWidth: 0.75)
            )

        case .downloading(let progress, let targetVersion):
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("正在下载 \(targetVersion)")
                        .font(.system(size: 12, weight: .medium))
                    Spacer()
                    Text("\(Int((progress * 100).rounded()))%")
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                ProgressView(value: progress)
                    .progressViewStyle(.linear)
                    .tint(Color.accentColor)
            }
            .padding(11)
            .background(Color.accentColor.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.accentColor.opacity(0.20), lineWidth: 0.75)
            )

        case .installing(let targetVersion):
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text("正在安装 \(targetVersion) 并准备自动重启…")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(11)
            .background(cardBackground)
            .overlay(cardBorder)

        case .failed(let message):
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.red)
                    Text("更新检查异常")
                        .font(.system(size: 12, weight: .semibold))
                    Spacer()
                    Button("前往 GitHub") {
                        appState.openReleasePage()
                    }
                    .buttonStyle(.link)
                    .font(.system(size: 11))
                }
                Text(message)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            .padding(11)
            .background(.red.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(.red.opacity(0.20), lineWidth: 0.75)
            )

        default:
            EmptyView()
        }
    }

    // ========================================================================
    // 4. 双模式质感卡片选择器（最小化窗口 / 隐藏应用）
    // ========================================================================

    private var behaviorSelectorCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("再次点击 Dock 图标时")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 2)

            HStack(spacing: 8) {
                ModeOptionTile(
                    title: "最小化窗口",
                    caption: "原生缩放动画",
                    systemImage: "arrow.down.right.and.arrow.up.left",
                    isSelected: appState.behavior == .minimizeWindows
                ) {
                    withAnimation(.snappy(duration: 0.18)) {
                        appState.behavior = .minimizeWindows
                    }
                }

                ModeOptionTile(
                    title: "隐藏应用",
                    caption: "无额外缩略图",
                    systemImage: "eye.slash",
                    isSelected: appState.behavior == .hideApplication
                ) {
                    withAnimation(.snappy(duration: 0.18)) {
                        appState.behavior = .hideApplication
                    }
                }
            }
        }
    }

    // ========================================================================
    // 5. 系统集成与实时检查更新组合卡片
    // ========================================================================

    private var controlListCard: some View {
        VStack(spacing: 0) {
            HStack(spacing: 9) {
                Image(systemName: "sunrise.fill")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 18)

                Text("开机自动启动")
                    .font(.system(size: 12.5, weight: .medium))

                Spacer()

                Toggle("", isOn: Binding(
                    get: { appState.launchAtLoginEnabled },
                    set: { appState.setLaunchAtLogin($0) }
                ))
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.mini)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)

            if let error = appState.launchAtLoginError {
                Text(error)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 7)
            }

            Divider()
                .opacity(0.45)
                .padding(.horizontal, 12)

            Button {
                appState.checkForUpdates()
            } label: {
                HStack(spacing: 9) {
                    if case .checking = appState.updateStatus {
                        ProgressView()
                            .controlSize(.mini)
                            .frame(width: 18)
                    } else {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 12.5))
                            .foregroundStyle(Color.accentColor)
                            .frame(width: 18)
                    }

                    Text("检查更新")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.primary)

                    Spacer()

                    Text(updateRowStatusText)
                        .font(.system(size: 11))
                        .foregroundStyle(updateRowStatusColor)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(appState.updateStatus.isBusy)

            if let lastAction = appState.lastAction {
                Divider()
                    .opacity(0.45)
                    .padding(.horizontal, 12)

                HStack(spacing: 7) {
                    Image(systemName: "clock")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                        .frame(width: 18)
                    Text(actionSummaryText(for: lastAction))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7.5)
            }
        }
        .background(cardBackground)
        .overlay(cardBorder)
    }

    private var updateRowStatusText: String {
        switch appState.updateStatus {
        case .idle:
            "v\(appState.currentVersionString)"
        case .checking:
            "检查中…"
        case .upToDate:
            "v\(appState.currentVersionString) · 已是最新"
        case .updateAvailable(let info):
            "有新版 \(info.tagName)"
        case .downloading(let progress, _):
            "下载中 \(Int((progress * 100).rounded()))%"
        case .installing:
            "安装中…"
        case .failed:
            "点击重试"
        }
    }

    private var updateRowStatusColor: Color {
        switch appState.updateStatus {
        case .updateAvailable:
            Color.accentColor
        case .upToDate:
            .green
        case .failed:
            .red
        default:
            .secondary
        }
    }

    // ========================================================================
    // 6. 底部精致操作区（偏好设置 / 退出应用）
    // ========================================================================

    private var actionFooterCard: some View {
        VStack(spacing: 2) {
            PopoverMenuRow(
                title: "偏好设置…",
                systemImage: "slider.horizontal.3",
                shortcutHint: "⌘,"
            ) {
                openSettingsWindow()
            }
            .keyboardShortcut(",", modifiers: .command)

            PopoverMenuRow(
                title: "退出应用",
                systemImage: "power",
                shortcutHint: "⌘Q",
                isDestructive: true
            ) {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q", modifiers: .command)
        }
        .padding(4)
        .background(cardBackground)
        .overlay(cardBorder)
    }

    // ========================================================================
    // 视觉表面样式与辅助
    // ========================================================================

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(Color.primary.opacity(0.042))
    }

    private var cardBorder: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(Color.primary.opacity(0.075), lineWidth: 0.75)
    }

    private func actionSummaryText(for record: LastActionRecord) -> String {
        switch record.result {
        case .minimized(let count):
            "已最小化 \(record.appName)（\(count) 个窗口）"
        case .hidApplication:
            "已隐藏 \(record.appName)"
        case .skippedNoVisibleWindow:
            "\(record.appName) 当前无可见窗口"
        case .skippedFullscreenOnly:
            "已跳过全屏窗口 \(record.appName)"
        case .failed:
            "操作 \(record.appName) 失败"
        }
    }

    private func openSettingsWindow() {
        openWindow(id: ClickAgainApp.settingsWindowID)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }
}

// ============================================================================
// 双模式视觉选择卡片
// ============================================================================

private struct ModeOptionTile: View {
    let title: String
    let caption: String
    let systemImage: String
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: systemImage)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                    Spacer()
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(Color.accentColor)
                    }
                }

                VStack(alignment: .leading, spacing: 1.5) {
                    Text(title)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text(caption)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(
                        isSelected
                            ? Color.accentColor.opacity(0.10)
                            : Color.primary.opacity(isHovering ? 0.065 : 0.038)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(
                        isSelected ? Color.accentColor.opacity(0.38) : Color.primary.opacity(0.075),
                        lineWidth: isSelected ? 1.1 : 0.75
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovering = hovering
        }
    }
}

// ============================================================================
// 极简底部菜单操作行
// ============================================================================

private struct PopoverMenuRow: View {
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
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(isDestructive && isHovering ? .red : .secondary)
                    .frame(width: 18, alignment: .center)

                Text(title)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(isDestructive && isHovering ? .red : .primary)

                Spacer()

                if let shortcutHint {
                    Text(shortcutHint)
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6.5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(
                        isHovering
                            ? (isDestructive ? Color.red.opacity(0.10) : Color.primary.opacity(0.07))
                            : .clear
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovering = hovering
        }
    }
}
