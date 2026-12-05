#!/usr/bin/env zsh
# [INPUT]: 依赖 scripts/build.sh、scripts/generate_dmg_background.swift、create-dmg、codesign、asc notarization 与 xcrun stapler
# [OUTPUT]: 生成经 Developer ID 签名与 Apple 公证装订的 2x Retina 安装包 dist/ClickAgain-<version>.dmg
# [POS]: scripts 模块的发布打包脚本，产出通过 Gatekeeper 校验的正式 macOS DMG 安装包
# [PROTOCOL]: Update this header on change, then check GEMINI.md

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

NOTARIZE_FLAG=0
UNIVERSAL_FLAG=0

for arg in "$@"; do
  case "$arg" in
    --notarize) NOTARIZE_FLAG=1 ;;
    --universal) UNIVERSAL_FLAG=1 ;;
  esac
done

# 开启 --notarize 时默认自动匹配本机 Developer ID Application 证书并启用 Universal Binary
if [[ "$NOTARIZE_FLAG" -eq 1 ]]; then
  UNIVERSAL_FLAG=1
  if [[ -z "${SIGN_IDENTITY:-}" ]]; then
    SIGN_IDENTITY="$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application:[^"]*\)".*/\1/p' | head -n 1)"
    if [[ -z "$SIGN_IDENTITY" ]]; then
      echo "错误：未在钥匙串中找到 Developer ID Application 证书" >&2
      exit 1
    fi
  fi
  if [[ -z "${DEVELOPMENT_TEAM:-}" ]]; then
    DEVELOPMENT_TEAM="$(echo "$SIGN_IDENTITY" | sed -n 's/.*(\([A-Z0-9]*\)).*/\1/p')"
  fi
  export SIGN_IDENTITY DEVELOPMENT_TEAM
fi

# 1. 构建 Release 应用（含 Developer ID 签名与 Universal Binary）
BUILD_FLAGS=()
if [[ "$UNIVERSAL_FLAG" -eq 1 ]]; then
  BUILD_FLAGS+=(--universal)
fi
./scripts/build.sh "${BUILD_FLAGS[@]}"

APP_PATH="$ROOT_DIR/dist/ClickAgain.app"
VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP_PATH/Contents/Info.plist")"
ICON_SRC="$APP_PATH/Contents/Resources/AppIcon.icns"
FINAL_DMG="$ROOT_DIR/dist/ClickAgain-${VERSION}.dmg"

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/clickagain-dmg.XXXXXX")"
STAGING_DIR="$TMP_ROOT/staging"
BG_IMAGE="$TMP_ROOT/dmg-background.png"
APP_ZIP="$TMP_ROOT/ClickAgain-${VERSION}.zip"

cleanup() {
  rm -rf "$TMP_ROOT"
}
trap cleanup EXIT

# 2. 若启用公证：先对 ClickAgain.app 提交 Apple 公证并装订票据（确保离线拷贝也能通过 Gatekeeper）
if [[ "$NOTARIZE_FLAG" -eq 1 ]]; then
  echo "正在打包 ClickAgain.app 并提交 Apple 公证..."
  ditto -c -k --sequesterRsrc --keepParent "$APP_PATH" "$APP_ZIP"
  asc notarization submit --file "$APP_ZIP" --wait
  xcrun stapler staple "$APP_PATH"
  xcrun stapler validate "$APP_PATH"
  spctl -a -vvv -t exec "$APP_PATH"
fi

# 3. 渲染 @2x Retina (1320x840, 144DPI) 极简高级安装器背景图
echo "正在生成 Retina 安装器背景图..."
swift "$ROOT_DIR/scripts/generate_dmg_background.swift" "$BG_IMAGE" "$VERSION"

# 4. 准备干净的源目录（仅放已装订票据的 ClickAgain.app）
mkdir -p "$STAGING_DIR"
ditto "$APP_PATH" "$STAGING_DIR/ClickAgain.app"

for vol in /Volumes/ClickAgain*(N); do
  hdiutil detach "$vol" -force >/dev/null 2>&1 || true
done

rm -f "$FINAL_DMG"

# 5. 使用 create-dmg 生成带精确 Finder 排版、隐藏工具栏/路径栏与自定义背景的压缩 DMG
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

# 6. 若启用公证：对 DMG 本体执行 Developer ID 签名、Apple 公证、装订票据与 Gatekeeper 校验
if [[ "$NOTARIZE_FLAG" -eq 1 ]]; then
  echo "正在为 DMG 进行 Developer ID 签名与 Apple 公证..."
  codesign --force --timestamp --sign "$SIGN_IDENTITY" "$FINAL_DMG"
  codesign --verify --verbose=2 "$FINAL_DMG"
  asc notarization submit --file "$FINAL_DMG" --wait
  xcrun stapler staple "$FINAL_DMG"
  xcrun stapler validate "$FINAL_DMG"
  spctl -a -vvv -t open --context context:primary-signature "$FINAL_DMG"
fi

hdiutil verify "$FINAL_DMG" >/dev/null

DMG_SIZE="$(du -h "$FINAL_DMG" | awk '{print $1}')"
DMG_SHA256="$(shasum -a 256 "$FINAL_DMG" | awk '{print $1}')"
echo "DMG 打包完成：$FINAL_DMG ($DMG_SIZE)"
echo "SHA256: $DMG_SHA256"
