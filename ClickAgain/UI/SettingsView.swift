// [INPUT]: 依赖 SwiftUI、AppKit (NSOpenPanel)、UniformTypeIdentifiers、App/AppState、StatusBadgeView 与 StudioAttributionView
// [OUTPUT]: 提供完整的原生 macOS 偏好设置、权限引导与关于窗口 SettingsView
// [POS]: UI 模块的深度配置视图，管理行为模式、排除应用列表、辅助功能权限诊断与产品介绍
// [PROTOCOL]: Update this header on change, then check GEMINI.md

import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    private enum SettingsTab: Hashable {
        case general
        case exclusions
        case permissions
        case about
    }

    @Bindable var appState: AppState
    @State private var selectedTab: SettingsTab = .general
    @State private var runningApps: [ExcludedAppEntry] = []

    var body: some View {
        TabView(selection: $selectedTab) {
            generalTab
                .tag(SettingsTab.general)
                .tabItem {
                    Label("通用", systemImage: "slider.horizontal.3")
                }

            exclusionsTab
                .tag(SettingsTab.exclusions)
                .tabItem {
                    Label("排除应用", systemImage: "nosign")
                }

            permissionsTab
                .tag(SettingsTab.permissions)
                .tabItem {
                    Label("权限与状态", systemImage: "lock.shield")
                }

            aboutTab
                .tag(SettingsTab.about)
                .tabItem {
                    Label("关于", systemImage: "info.circle")
                }
        }
        .padding(20)
        .frame(width: 480, height: 390)
        .onAppear {
            appState.refreshPermissionStatus()
            runningApps = appState.runningRegularApps()
            if !appState.hasAccessibilityPermission {
                selectedTab = .permissions
            }
        }
    }

    // ========================================================================
    // 标签 1：通用与行为模式
    // ========================================================================

    private var generalTab: some View {
        Form {
            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("启用 Dock 再次点击收起")
                            .font(.body)
                        Text("当应用处于前台且有可见窗口时，再次点击其 Dock 图标即可收起")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle("", isOn: $appState.isEnabled)
                        .labelsHidden()
                        .toggleStyle(.switch)
                }

                Picker("触发方式", selection: $appState.behavior) {
                    ForEach(MinimizeBehavior.allCases) { mode in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(mode.title)
                        }
                        .tag(mode)
                    }
                }
                .pickerStyle(.radioGroup)

                Text(appState.behavior.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if appState.behavior == .minimizeWindows {
                    Toggle(isOn: $appState.fallbackToHideWhenUnminimizable) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("不支持最小化时自动回退为隐藏")
                            Text("兼容无标准最小化按钮的应用或自定义面板窗口")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            } header: {
                Text("窗口行为")
            }

            Section {
                Toggle(isOn: Binding(
                    get: { appState.launchAtLoginEnabled },
                    set: { appState.setLaunchAtLogin($0) }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("登录 macOS 时自动启动")
                        Text(appState.launchAtLoginHint)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("系统集成")
            }
        }
        .formStyle(.grouped)
    }

    // ========================================================================
    // 标签 2：排除应用名单
    // ========================================================================

    private var exclusionsTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("列表中的应用在点击其 Dock 图标时将保持 macOS 原生行为，不会被自动最小化或隐藏。")
                .font(.caption)
                .foregroundStyle(.secondary)

            if appState.excludedApps.isEmpty {
                ContentUnavailableView(
                    "暂无排除应用",
                    systemImage: "checkmark.circle",
                    description: Text("所有常规应用均可使用再次点击 Dock 图标收起功能")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(appState.excludedApps) { entry in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.displayName)
                                    .font(.body)
                                Text(entry.bundleIdentifier)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button(role: .destructive) {
                                appState.removeExcludedApp(bundleIdentifier: entry.bundleIdentifier)
                                runningApps = appState.runningRegularApps()
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                            .help("移除排除")
                        }
                        .padding(.vertical, 2)
                    }
                }
                .listStyle(.inset(alternatesRowBackgrounds: true))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            HStack {
                Menu("从正在运行的应用添加") {
                    if runningApps.isEmpty {
                        Text("没有可添加的运行中应用")
                    } else {
                        ForEach(runningApps) { app in
                            Button(app.displayName) {
                                appState.addExcludedApp(
                                    bundleIdentifier: app.bundleIdentifier,
                                    displayName: app.displayName
                                )
                                runningApps = appState.runningRegularApps()
                            }
                        }
                    }
                }
                .onHover { _ in
                    runningApps = appState.runningRegularApps()
                }

                Button("从应用程序选择…") {
                    pickApplicationBundle()
                }

                Spacer()
            }
        }
    }

    // ========================================================================
    // 标签 3：权限向导与运行诊断
    // ========================================================================

    private var permissionsTab: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("辅助功能权限")
                        .font(.headline)
                    Text(
                        appState.hasAccessibilityPermission
                            ? "已授权，ClickAgain 正在正常监听 Dock 图标点击。"
                            : "尚未授权，请按以下步骤启用权限，无需重启应用。"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                Spacer()
                StatusBadgeView(status: appState.engineStatus)
            }
            .padding(14)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 10) {
                stepRow(
                    number: "1",
                    title: "打开“系统设置 → 隐私与安全性 → 辅助功能”",
                    detail: "点击下方按钮可直接跳转至辅助功能授权列表。"
                )
                stepRow(
                    number: "2",
                    title: "勾选开启 ClickAgain",
                    detail: "若列表中尚未出现 ClickAgain，可点击左下角“+”手动添加应用。"
                )
                stepRow(
                    number: "3",
                    title: "自动生效",
                    detail: "授权完成后状态会自动变为“运行中”，点击任意前台应用的 Dock 图标即可体验。"
                )
            }

            Spacer()

            HStack {
                Button("请求并打开系统设置") {
                    appState.requestAccessibilityPermission()
                }
                .buttonStyle(.borderedProminent)

                Button("重新检测权限") {
                    appState.refreshPermissionStatus()
                }
                .buttonStyle(.bordered)

                Spacer()
            }
        }
    }

    // ========================================================================
    // 标签 4：软件介绍与关于
    // ========================================================================

    private var aboutTab: some View {
        VStack(spacing: 14) {
            Spacer(minLength: 6)

            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 72, height: 72)

            VStack(spacing: 4) {
                Text("ClickAgain")
                    .font(.title2.weight(.semibold))
                Text("版本 \(appVersionText)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Text("再次点击程序坞（Dock）中已激活应用的图标，即可自动最小化窗口或隐藏到后台，让 macOS 拥有如 Windows 任务栏般自然顺手的窗口收起体验。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 24)

            StudioAttributionView(font: .subheadline)
                .padding(.top, 4)

            Spacer(minLength: 6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var appVersionText: String {
        let shortVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
        let buildNumber = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(shortVersion) (\(buildNumber))"
    }

    private func stepRow(number: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(number)
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(Color.accentColor, in: Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func pickApplicationBundle() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications")

        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let bundle = Bundle(url: url),
              let bundleID = bundle.bundleIdentifier else {
            return
        }
        let displayName = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
            ?? url.deletingPathExtension().lastPathComponent

        appState.addExcludedApp(bundleIdentifier: bundleID, displayName: displayName)
        runningApps = appState.runningRegularApps()
    }
}
