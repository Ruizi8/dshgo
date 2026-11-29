#!/usr/bin/env bash
# 一键出可安装包：生成工程 → 编译 → 打 ipa（未签名）
# 用法：  ./build.sh            产出 build/DSHGo-unsigned.ipa
#         ./build.sh sign     顺带用本机证书签一下（需已配置签名）
set -euo pipefail
cd "$(dirname "$0")"

echo "==> 1/4 检查工具"
if ! command -v xcodebuild >/dev/null; then
  echo "需要 Xcode：https://apps.apple.com/app/xcode/id497799835" >&2
  exit 1
fi
if ! command -v xcodegen >/dev/null; then
  echo "==> 安装 xcodegen"
  if command -v brew >/dev/null; then
    brew install xcodegen
  else
    echo "请先装 Homebrew，或手动装 xcodegen：https://github.com/yonaskolb/XcodeGen" >&2
    exit 1
  fi
fi

echo "==> 2/4 生成 Xcode 工程"
xcodegen generate

echo "==> 3/4 编译（Release / iphoneos / 不签名）"
rm -rf build
xcodebuild \
  -project DSHGo.xcodeproj \
  -scheme DSHGo \
  -configuration Release \
  -sdk iphoneos \
  -derivedDataPath build/dd \
  -archivePath build/DSHGo.xcarchive \
  CODE_SIGN_IDENTITY="" \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGNING_ALLOWED=NO \
  archive

echo "==> 4/4 打 ipa"
APP="build/DSHGo.xcarchive/Products/Applications/DSHGo.app"
if [ ! -d "$APP" ]; then
  echo "找不到产物：$APP" >&2
  exit 1
fi
rm -rf build/Payload
mkdir -p build/Payload
cp -R "$APP" build/Payload/
( cd build && rm -f DSHGo-unsigned.ipa && zip -qry DSHGo-unsigned.ipa Payload )

echo ""
echo "产物：$(pwd)/build/DSHGo-unsigned.ipa"
echo "下一步二选一："
echo "  A) 用 Sideloadly / AltStore 装：直接把 ipa 拖进去，填你的 Apple ID 即可"
echo "  B) 自己签："
echo "       unzip -o build/DSHGo-unsigned.ipa -d build/signed"
echo "       codesign -f -s - --deep build/signed/Payload/DSHGo.app"
echo "       ( cd build/signed && zip -qry ../DSHGo-signed.ipa Payload )"

if [ "${1:-}" = "sign" ]; then
  echo ""
  echo "==> 追加：本机自签"
  rm -rf build/signed && mkdir -p build/signed
  unzip -qo build/DSHGo-unsigned.ipa -d build/signed
  codesign -f -s - --deep build/signed/Payload/DSHGo.app
  ( cd build/signed && zip -qry ../DSHGo-signed.ipa Payload )
  echo "已签名：$(pwd)/build/DSHGo-signed.ipa"
fi
