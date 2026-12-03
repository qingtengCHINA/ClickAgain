#!/usr/bin/env zsh
# [INPUT]: 依赖 scripts/build.sh、scripts/generate_dmg_background.swift、create-dmg 与 dist/ClickAgain.app
# [OUTPUT]: 生成带 2x Retina 极简背景图、自定义卷标与精确图标排版的安装包 dist/ClickAgain-<version>.dmg
# [POS]: scripts 模块的发布打包脚本，产出可直接分发的高颜值 macOS DMG 安装包
# [PROTOCOL]: Update this header on change, then check GEMINI.md

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

# 1. 确保先构建最新 Release 版本
./scripts/build.sh

APP_PATH="$ROOT_DIR/dist/ClickAgain.app"
VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP_PATH/Contents/Info.plist")"
ICON_SRC="$APP_PATH/Contents/Resources/AppIcon.icns"
FINAL_DMG="$ROOT_DIR/dist/ClickAgain-${VERSION}.dmg"

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/clickagain-dmg.XXXXXX")"
STAGING_DIR="$TMP_ROOT/staging"
BG_IMAGE="$TMP_ROOT/dmg-background.png"

cleanup() {
  rm -rf "$TMP_ROOT"
}
trap cleanup EXIT

# 2. 渲染 @2x Retina (1320x840, 144DPI) 极简高级安装器背景图
echo "正在生成 Retina 安装器背景图..."
swift "$ROOT_DIR/scripts/generate_dmg_background.swift" "$BG_IMAGE" "$VERSION"

# 3. 准备干净的源目录（仅放 ClickAgain.app，Applications 快捷方式由 create-dmg 定位生成）
mkdir -p "$STAGING_DIR"
cp -R "$APP_PATH" "$STAGING_DIR/ClickAgain.app"

# 若存在同名残留挂载卷，先卸载避免冲突
for vol in /Volumes/ClickAgain*(N); do
  hdiutil detach "$vol" -force >/dev/null 2>&1 || true
done

rm -f "$FINAL_DMG"

# 4. 使用 create-dmg 生成带精确 Finder 排版、隐藏工具栏/路径栏与自定义背景的压缩 DMG
echo "正在构建精致排版 DMG 镜像..."
create-dmg \
  --volname "ClickAgain" \
  --volicon "$ICON_SRC" \
  --background "$BG_IMAGE" \
  --window-pos 260 180 \
  --window-size 660 448 \
  --icon-size 104 \
  --text-size 13 \
  --icon "ClickAgain.app" 185 205 \
  --hide-extension "ClickAgain.app" \
  --app-drop-link 475 205 \
  --no-internet-enable \
  --format UDZO \
  "$FINAL_DMG" \
  "$STAGING_DIR"

hdiutil verify "$FINAL_DMG" >/dev/null

DMG_SIZE="$(du -h "$FINAL_DMG" | awk '{print $1}')"
echo "DMG 打包完成：$FINAL_DMG ($DMG_SIZE)"
