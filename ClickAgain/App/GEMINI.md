# App/
> L2 | Parent: ../GEMINI.md

Member list
- `ClickAgainApp.swift`: 应用入口与生命周期代理，装配 `MenuBarExtra` 菜单栏图标、设置窗口与首次启动权限提示
- `AppState.swift`: `@MainActor @Observable` 全局状态中枢，桥接偏好持久化、辅助功能权限轮询、`DockClickEngine` 启停以及 `ReleaseUpdater` 实时检查与一键更新状态
- `LaunchAtLoginManager.swift`: `SMAppService.mainApp` 封装，读写开机自启动状态与注册错误提示

[PROTOCOL]: Update this header on change, then check GEMINI.md
