# Core/
> L2 | Parent: ../GEMINI.md

Member list
- `DockClickModels.swift`: 领域值类型与枚举（`MinimizeBehavior`、`DockItemInfo`、`RunningAppSnapshot`、`ClickPolicyConfig`、`ClickDecision`、`EngineStatus`、`WindowActionResult`）
- `ClickDecisionPolicy.swift`: 无副作用纯判定引擎，负责三层应用匹配、屏幕边缘预过滤、拖拽/长按/修饰键/防抖与可见窗口判定
- `AccessibilityPermission.swift`: `AXIsProcessTrusted` 权限查询、系统弹窗申请与辅助功能设置面板跳转
- `DockInspector.swift`: `com.apple.dock` 辅助功能探针，按坐标查询 `AXDockItem` 并缓存解析出的 Bundle Identifier
- `WindowController.swift`: 基于 `CGWindowList`（当前空间感知）与 `AXUIElement` 执行标准窗口最小化或应用隐藏，并跳过原生全屏窗口
- `DockClickEngine.swift`: 主 RunLoop 绑定的 `CGEventTap` 监听引擎，追踪按下/抬起配对并自动恢复超时禁用与睡眠唤醒状态
- `ReleaseUpdater.swift`: `SemanticVersion` 版本比较、GitHub Releases 实时检查、流式下载 DMG、静默挂载校验及原子替换重启的一键更新引擎

[PROTOCOL]: Update this header on change, then check GEMINI.md
