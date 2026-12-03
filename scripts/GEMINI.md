# scripts/
> L2 | Parent: ../GEMINI.md

Member list
- `generate_icon.swift`: 使用 CoreGraphics 离线绘制并输出 macOS `AppIcon.appiconset` 全分辨率 PNG 与 `AccentColor.colorset`
- `generate_dmg_background.swift`: 使用 CoreGraphics + ImageIO 生成 660x420pt (`@2x 1320x840px, 144DPI`) 极简高级苹果风 DMG 安装器背景图
- `build.sh`: 一键生成工程、编译 Release 版 `dist/ClickAgain.app`，支持 `--install` 参数安装到 `/Applications`
- `package_dmg.sh`: 构建最新 Release 应用、渲染 Retina 背景图并使用 `create-dmg` 打包带精确 Finder 排版与自定义卷标的 `dist/ClickAgain-<version>.dmg`

[PROTOCOL]: Update this header on change, then check GEMINI.md
