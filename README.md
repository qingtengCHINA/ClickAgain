# ClickAgain

> 再次点击程序坞（Dock）图标，自动最小化或隐藏当前活跃应用，为 macOS 带来如 Windows 任务栏般自然顺手的窗口收起体验。

由 **[QingTengStudio](https://qingtengstudio.com/)** 开发出品。

## 核心特性

- **一击收起，再次点击恢复**：当前台应用（如邮件、Safari、访达等）已打开窗口时，再次点击其 Dock 图标即可自动收起；再次点击即可恢复显示。
- **双模式自由切换**：
  - **最小化窗口**：使用系统原生最小化动画收起当前桌面空间的可见窗口，并自动跳过原生全屏窗口；对不支持最小化的特殊窗口支持自动回退为隐藏。
  - **隐藏应用**：直接隐藏整个应用到后台（等效 `⌘H`），不在 Dock 右侧产生额外窗口缩略图。
- **智能防误触与原生手势保护**：
  - 自动放行拖拽排序、长按菜单、修饰键组合点击（`⌘/⌥/⌃/⇧`）、废纸篓/文件夹等非应用图标。
  - 当前台应用没有可见窗口时自动放行，保留 macOS 原生重新打开/恢复窗口行为。
  - 多显示器与多桌面空间（Spaces）感知，屏内普通点击零 AX IPC 开销。
- **应用排除名单与开机自启动**：支持将特定应用加入排除名单，内置现代 `SMAppService` 开机自启动开关。
- **实时检查更新与一键升级**：内置 GitHub Releases 实时版本检测，发现新版本后支持在状态栏或设置页一键流式下载、校验并自动替换重启。
- **极简苹果风菜单栏界面**：纯 Swift 6 + SwiftUI + AppKit 编写，低内存占用，卡片化状态栏面板随时切换模式、检查更新、打开设置或退出应用。

## 安装使用

1. 前往 [Releases](https://github.com/qingtengCHINA/ClickAgain/releases/latest) 下载最新的 `ClickAgain-x.x.x.dmg`。
2. 双击打开 DMG，将 `ClickAgain.app` 拖入 `Applications` 文件夹。
3. 启动 `ClickAgain`，在 **系统设置 → 隐私与安全性 → 辅助功能** 中勾选允许 `ClickAgain`（授权后自动生效，无需重启）。

> **小技巧**：在 macOS 的「系统设置 → 桌面与程序坞」中开启 **将窗口最小化到应用程序图标**，搭配“最小化窗口”模式可获得最接近 Windows 任务栏的体验。

## 系统要求

- macOS 14.0 (Sonoma) 及以上
- 辅助功能（Accessibility）权限

## 从源码构建

```zsh
# 安装 XcodeGen（如尚未安装）
brew install xcodegen

# 编译 Release 版 ClickAgain.app（加 --install 可直接安装到 /Applications）
./scripts/build.sh

# 运行 Swift Testing 单元测试
xcodebuild -project ClickAgain.xcodeproj -scheme ClickAgain -configuration Debug -derivedDataPath build test

# 打包为 DMG 安装镜像（输出至 dist/ClickAgain-<version>.dmg）
./scripts/package_dmg.sh
```

## 项目结构

```text
ClickAgain/
├── App/          # 应用入口、AppState 状态协调器与开机自启动管理
├── Core/         # CGEventTap 引擎、Dock AX 探针、纯函数点击判定策略与窗口控制器
├── Storage/      # UserDefaults 偏好设置持久化
├── UI/           # 菜单栏弹出面板、四标签原生设置窗口与可复用组件
└── Resources/    # Info.plist、Entitlements 与 AppIcon 资源
ClickAgainTests/  # Swift Testing 单元测试套件
scripts/          # 图标生成、Release 构建与 DMG 打包脚本
```

## 开源协议

本项目基于 [MIT License](LICENSE) 开源。
