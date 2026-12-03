# ClickAgain - macOS 再次点击 Dock 图标自动最小化/隐藏当前应用的原生菜单栏工具

Swift 6.0 + SwiftUI + AppKit + ApplicationServices (AXUIElement) + CoreGraphics (CGEventTap) + ServiceManagement (SMAppService) + XcodeGen

<directory>
ClickAgain/ - macOS 应用主源码与资源（4 个子模块：App、Core、Storage、UI 与 Resources）
ClickAgainTests/ - 基于 Swift Testing 的单元测试套件
scripts/ - 离线构建、图标生成、Retina DMG 背景渲染与安装包打包脚本
</directory>

<config>
project.yml - XcodeGen 工程描述文件，定义 ClickAgain 应用与 ClickAgainTests 测试目标
README.md - 英文版开源主页说明文档（含双语切换、徽章、功能对比与构建指南）
README.zh-CN.md - 简体中文版开源说明文档
LICENSE - MIT 开源协议（QingTengStudio）
ClickAgain/Resources/Info.plist - 应用元数据，启用 LSUIElement 菜单栏模式并声明辅助功能说明
ClickAgain/Resources/ClickAgain.entitlements - 应用权限配置，关闭 App Sandbox 以支持全局 CGEventTap 与跨进程 AXUIElement
</config>

[PROTOCOL]: Update this header on change, then check GEMINI.md
