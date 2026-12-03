#!/usr/bin/env zsh
# [INPUT]: 依赖 scripts/build.sh、hdiutil 与 dist/ClickAgain.app
# [OUTPUT]: 生成包含 Applications 拖拽安装入口与自定义卷标的压缩安装包 dist/ClickAgain-<version>.dmg
# [POS]: scripts 模块的发布打包脚本，产出可直接分发的 macOS DMG 安装包
# [PROTOCOL]: Update this header on change, then check GEMINI.md

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

# 1. 确保先构建最新 Release 版本
./scripts/build.sh

APP_PATH="$ROOT_DIR/dist/ClickAgain.app"
VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP_PATH/Contents/Info.plist")"
VOLUME_NAME="ClickAgain"
DMG_NAME="ClickAgain-${VERSION}.dmg"
FINAL_DMG="$ROOT_DIR/dist/$DMG_NAME"
TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/clickagain-dmg.XXXXXX")"
STAGING_DIR="$TMP_ROOT/staging"
RW_DMG="$TMP_ROOT/ClickAgain-rw.dmg"

cleanup() {
  if [[ -n "${MOUNT_POINT:-}" && -d "$MOUNT_POINT" ]]; then
    hdiutil detach "$MOUNT_POINT" -force >/dev/null 2>&1 || true
  fi
  rm -rf "$TMP_ROOT"
}
trap cleanup EXIT

# 2. 准备暂存目录（ClickAgain.app + Applications 软链接）
mkdir -p "$STAGING_DIR"
cp -R "$APP_PATH" "$STAGING_DIR/ClickAgain.app"
ln -s /Applications "$STAGING_DIR/Applications"

# 3. 创建临时可读写镜像并写入自定义卷标图标
echo "正在创建 DMG 镜像..."
hdiutil create \
  -volname "$VOLUME_NAME" \
  -srcfolder "$STAGING_DIR" \
  -ov \
  -format UDRW \
  "$RW_DMG" >/dev/null

MOUNT_POINT="$(hdiutil attach -readwrite -noverify -noautoopen "$RW_DMG" | awk '/\/Volumes\// {print substr($0, index($0, "/Volumes/"))}' | tail -n 1)"

ICON_SRC="$APP_PATH/Contents/Resources/AppIcon.icns"
if [[ -f "$ICON_SRC" && -d "$MOUNT_POINT" ]]; then
  cp "$ICON_SRC" "$MOUNT_POINT/.VolumeIcon.icns"
  if command -v SetFile >/dev/null 2>&1; then
    SetFile -a C "$MOUNT_POINT" || true
  fi
fi

# 等待磁盘同步后卸载临时镜像
sync
hdiutil detach "$MOUNT_POINT" >/dev/null
MOUNT_POINT=""

# 4. 转换为高压缩率只读 UDZO DMG 并校验完整性
rm -f "$FINAL_DMG"
hdiutil convert \
  "$RW_DMG" \
  -format UDZO \
  -imagekey zlib-level=9 \
  -o "$FINAL_DMG" >/dev/null

hdiutil verify "$FINAL_DMG" >/dev/null

DMG_SIZE="$(du -h "$FINAL_DMG" | awk '{print $1}')"
echo "DMG 打包完成：$FINAL_DMG ($DMG_SIZE)"
