#!/usr/bin/env zsh
# [INPUT]: 依赖 xcodegen、xcodebuild 与当前仓库根目录的 project.yml
# [OUTPUT]: 编译 Release 版本 ClickAgain.app 至 dist/ClickAgain.app，支持 --install 复制到 /Applications
# [POS]: scripts 模块的一键构建与安装脚本
# [PROTOCOL]: Update this header on change, then check GEMINI.md

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

echo "1/3 生成 Xcode 工程..."
xcodegen generate

echo "2/3 编译 Release 版本 ClickAgain.app..."
xcodebuild \
  -project ClickAgain.xcodeproj \
  -scheme ClickAgain \
  -configuration Release \
  -derivedDataPath build \
  build

echo "3/3 导出至 dist/ClickAgain.app..."
rm -rf dist
mkdir -p dist
cp -R build/Build/Products/Release/ClickAgain.app dist/ClickAgain.app

if [[ "${1:-}" == "--install" ]]; then
  echo "安装至 /Applications/ClickAgain.app..."
  rm -rf /Applications/ClickAgain.app
  cp -R dist/ClickAgain.app /Applications/ClickAgain.app
  echo "完成！可运行: open /Applications/ClickAgain.app"
else
  echo "完成！可运行: open dist/ClickAgain.app"
fi
