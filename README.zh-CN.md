<div align="center">
  <img src="ClickAgain/Resources/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png" width="112" height="112" alt="ClickAgain 应用图标" />
  <h1>ClickAgain</h1>
  <p><strong>再次点击程序坞（Dock）图标自动最小化或隐藏当前应用，为 macOS 带来如 Windows 任务栏般自然顺手的窗口收起体验。</strong></p>

  <p>
    <a href="https://github.com/qingtengCHINA/ClickAgain/releases/latest">
      <img src="https://img.shields.io/github/v/release/qingtengCHINA/ClickAgain?style=flat-square&color=2563EB&label=最新版本" alt="最新版本" />
    </a>
    <img src="https://img.shields.io/badge/macOS-14.0%2B-111827?style=flat-square&logo=apple&logoColor=white" alt="macOS 14.0+" />
    <img src="https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6.0" />
    <a href="LICENSE">
      <img src="https://img.shields.io/badge/License-MIT-10B981?style=flat-square" alt="MIT 开源协议" />
    </a>
  </p>

  <p>
    <a href="README.md">English</a> · <strong>简体中文</strong>
  </p>

  <p>
    <a href="https://github.com/qingtengCHINA/ClickAgain/releases/latest">下载最新 DMG</a> ·
    <a href="https://qingtengstudio.com/">QingTengStudio 官网</a> ·
    <a href="https://github.com/qingtengCHINA/ClickAgain/issues">问题反馈</a>
  </p>
</div>

---

## 为什么做 ClickAgain？

在 Windows 上，打开微信、邮件或浏览器后，再点一下任务栏图标就能顺手把窗口最小化到后台；但在 macOS 上，再次点击前台应用的 Dock 图标毫无反应，每次都得去左上角找黄色圆点或按 `⌘M` / `⌘H`。

**ClickAgain** 由 **[QingTengStudio](https://qingtengstudio.com/)** 开发出品，是一款纯原生 Swift 6 编写的轻量级菜单栏小工具，帮你自然补齐这块肌肉记忆。

| 操作场景 | macOS 原生行为 | 开启 ClickAgain 后 |
| :--- | :--- | :--- |
| 点击后台应用的 Dock 图标 | 切换该应用到前台 | 切换该应用到前台 *（保持不变）* |
| 再次点击**当前前台应用**的 Dock 图标 | 无反应 | **自动最小化窗口或隐藏应用** |
| 前台应用**没有可见窗口**时点击图标 | 重新打开或恢复窗口 | 重新打开或恢复窗口 *（保持不变）* |
| 拖拽排序、长按菜单或 `⌘`/`⌥`/`⌃`/`⇧` 组合点击 | 原生 Dock 手势 | 原生 Dock 手势 *（保持不变）* |

---

## 核心特性

- **双模式自由切换**
  - **最小化窗口**：使用系统原生缩放动画收起当前桌面空间的可见标准窗口，自动跳过原生全屏窗口，对不支持最小化的特殊窗口可自动回退为隐藏。
  - **隐藏应用**：直接将整个应用隐藏到后台（等效 `⌘H`），不在 Dock 右侧产生额外窗口缩略图，桌面更清爽。
- **高精度防误触与零感性能**
  - 屏内非边缘区域普通点击在纳秒级直接过滤，日常操作零 AX IPC 性能开销。
  - 采用三层应用匹配（`Bundle ID` → 解析软链后的 `Bundle URL` → 本地化应用名），精准兼容 Safari Cryptex 路径与中文应用名。
  - 完整感知多显示器与多桌面空间（Spaces）；支持 `CGEventTap` 超时自动恢复与睡眠唤醒自愈。
- **实时 GitHub Release 检查与一键更新**
  - 启动静默检测 + 随时手动检查 GitHub 最新 Release 版本，内置语义化版本号比较。
  - 支持在状态栏与「偏好设置 → 关于」中**一键更新**：实时显示下载进度，静默挂载校验 `CFBundleIdentifier`，原子替换（失败自动回滚）并无缝重启至新版。
- **极简苹果风原生菜单栏体验**
  - 纯 SwiftUI + AppKit（`LSUIElement`），采用卡片分层设计与双模式视觉选择卡片，支持应用排除名单、`SMAppService` 开机自启动与一键 **退出应用**（`⌘Q`）。
- **纯净隐私、单一权限**
  - 仅需授予单一「辅助功能」权限，无广告、无数据埋点、无多余后台联网。

---

## 安装与使用

### Homebrew 安装（推荐）

```zsh
brew install --cask qingtengCHINA/tap/clickagain
```

### 直接下载安装包（已通过 Developer ID 签名与 Apple 官方公证）

1. 前往 [GitHub Releases](https://github.com/qingtengCHINA/ClickAgain/releases/latest) 下载最新的通用版 `ClickAgain-x.x.x.dmg`（同时支持 Apple Silicon 与 Intel Mac）。
2. 双击打开安装包，将左侧的 **ClickAgain** 拖入右侧 **Applications** 文件夹。
3. 启动 **ClickAgain**，在 **系统设置 → 隐私与安全性 → 辅助功能** 中勾选允许 `ClickAgain`（授权后自动生效，无需重启）。

> **小技巧**：在 macOS 的「系统设置 → 桌面与程序坞」中开启 **将窗口最小化到应用程序图标**，搭配 ClickAgain 的 **最小化窗口** 模式，即可获得最接近 Windows 任务栏的流畅体验。

---

## 系统要求

- macOS 14.0 (Sonoma) 及以上（Universal 通用二进制：支持 Apple Silicon 与 Intel）
- 辅助功能（Accessibility）权限

---

## 从源码构建

```zsh
# 安装 XcodeGen（如尚未安装）
brew install xcodegen

# 编译 Release 版 ClickAgain.app（加 --install 可直接安装到 /Applications）
./scripts/build.sh

# 运行 Swift Testing 单元测试套件
xcodebuild -project ClickAgain.xcodeproj -scheme ClickAgain -configuration Debug -derivedDataPath build test

# 打包带 2x Retina 极简背景的 DMG 安装镜像（输出至 dist/ClickAgain-<version>.dmg）
./scripts/package_dmg.sh
```

---

## 项目结构

```text
ClickAgain/
├── App/          # 应用入口、@Observable 全局状态中枢与 SMAppService 开机自启动
├── Core/         # CGEventTap 引擎、Dock AX 探针、纯函数判定策略、窗口控制器与 GitHub 更新器
├── Storage/      # UserDefaults 偏好持久化与排除名单模型
├── UI/           # 极简苹果风菜单栏面板、四标签设置窗口与复用组件
└── Resources/    # Info.plist（LSUIElement）、Entitlements 与 AppIcon 图标资源
ClickAgainTests/  # Swift Testing 单元测试套件（点击策略、偏好持久化、版本解析与更新判定）
scripts/          # 图标生成、Retina DMG 背景渲染、Release 构建与 create-dmg 打包脚本
```

---

## 出品与开源协议

由 **[QingTengStudio](https://qingtengstudio.com/)** 开发出品。  
本项目基于 [MIT License](LICENSE) 开源。
