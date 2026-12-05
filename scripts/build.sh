#!/usr/bin/env zsh
# [INPUT]: 依赖 xcodegen、xcodebuild、codesign 与当前仓库根目录的 project.yml
# [OUTPUT]: 编译 Release 版本 ClickAgain.app 至 dist/ClickAgain.app，支持 Developer ID 签名、Universal Binary 与 --install
# [POS]: scripts 模块的一键构建、签名与安装脚本
# [PROTOCOL]: Update this header on change, then check GEMINI.md

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

INSTALL_FLAG=0
UNIVERSAL_FLAG=0
SIGN_IDENTITY="${SIGN_IDENTITY:-}"
DEVELOPMENT_TEAM="${DEVELOPMENT_TEAM:-}"

for arg in "$@"; do
  case "$arg" in
    --install) INSTALL_FLAG=1 ;;
    --universal) UNIVERSAL_FLAG=1 ;;
  esac
done

echo "1/3 生成 Xcode 工程..."
xcodegen generate

BUILD_ARGS=(
  -project ClickAgain.xcodeproj
  -scheme ClickAgain
  -configuration Release
  -derivedDataPath build
  CODE_SIGN_STYLE=Manual
  CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO
  ENABLE_HARDENED_RUNTIME=YES
)

if [[ "$UNIVERSAL_FLAG" -eq 1 ]]; then
  echo "启用 Universal Binary（arm64 + x86_64）构建..."
  BUILD_ARGS+=(
    ARCHS="arm64 x86_64"
    ONLY_ACTIVE_ARCH=NO
  )
fi

if [[ -n "$SIGN_IDENTITY" ]]; then
  echo "使用指定签名证书：$SIGN_IDENTITY"
  BUILD_ARGS+=(
    CODE_SIGN_IDENTITY="$SIGN_IDENTITY"
    OTHER_CODE_SIGN_FLAGS="--timestamp"
  )
  if [[ -n "$DEVELOPMENT_TEAM" ]]; then
    BUILD_ARGS+=(DEVELOPMENT_TEAM="$DEVELOPMENT_TEAM")
  fi
fi

echo "2/3 编译 Release 版本 ClickAgain.app..."
xcodebuild "${BUILD_ARGS[@]}" build

echo "3/3 导出至 dist/ClickAgain.app..."
rm -rf dist/ClickAgain.app
mkdir -p dist
ditto build/Build/Products/Release/ClickAgain.app dist/ClickAgain.app

# 使用显式 hardened runtime 与时间戳做最终校验签名，确保符合 Apple 公证要求
if [[ -n "$SIGN_IDENTITY" ]]; then
  codesign \
    --force \
    --deep \
    --options runtime \
    --timestamp \
    --entitlements ClickAgain/Resources/ClickAgain.entitlements \
    --sign "$SIGN_IDENTITY" \
    dist/ClickAgain.app
  codesign --verify --deep --strict --verbose=2 dist/ClickAgain.app
fi

if [[ "$INSTALL_FLAG" -eq 1 ]]; then
  echo "安装至 /Applications/ClickAgain.app..."
  rm -rf /Applications/ClickAgain.app
  ditto dist/ClickAgain.app /Applications/ClickAgain.app
  echo "完成！可运行: open /Applications/ClickAgain.app"
else
  echo "完成！可运行: open dist/ClickAgain.app"
fi
