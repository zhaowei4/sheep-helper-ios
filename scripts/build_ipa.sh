#!/usr/bin/env bash
# 在 macOS 上本地构建未签名 IPA（需要：Xcode、xcodegen：brew install xcodegen）
set -euo pipefail
cd "$(dirname "$0")/.."

echo "==> 0/4 还原二进制资源（templates.bin / 测试截图 / App 图标）"
python3 tools/fetch_assets.py

echo "==> 1/4 运行 SheepCore 单元测试"
swift test --package-path SheepCore

echo "==> 2/4 生成 Xcode 工程"
xcodegen generate

echo "==> 3/4 xcodebuild (Release / iphoneos / 不签名)"
xcodebuild \
  -project SheepHelper.xcodeproj \
  -scheme SheepHelper \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  DEVELOPMENT_TEAM="" \
  build

APP="build/Build/Products/Release-iphoneos/SheepHelper.app"
test -d "$APP"

echo "==> 4/4 打包 IPA"
rm -rf Payload SheepHelper-unsigned.ipa
mkdir -p Payload
cp -R "$APP" Payload/
zip -qry SheepHelper-unsigned.ipa Payload
rm -rf Payload
ls -lh SheepHelper-unsigned.ipa
echo "完成：$(pwd)/SheepHelper-unsigned.ipa（用 TrollStore 安装）"
