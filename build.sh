#!/usr/bin/env bash
# 一键出可安装包
#
#   ./build.sh                 普通未签名 ipa（Sideloadly / AltStore 用）
#   ./build.sh troll           TrollStore 专用：注入沙盒豁免权利后再打包
#   ./build.sh sign            用本机证书签名
#   ./build.sh test            只跑单测
#
# 产物都在 build/ 下。
set -euo pipefail
cd "$(dirname "$0")"

MODE="${1:-plain}"

echo "==> 检查工具"
if ! command -v xcodebuild >/dev/null; then
  echo "需要 Xcode：https://apps.apple.com/app/xcode/id497799835" >&2
  exit 1
fi
if ! command -v xcodegen >/dev/null; then
  echo "==> 安装 xcodegen"
  if command -v brew >/dev/null; then
    brew install xcodegen
  else
    echo "请先装 Homebrew，或手动装 xcodegen" >&2
    exit 1
  fi
fi

if [ "$MODE" = "test" ]; then
  echo "==> swift test"
  swift test
  exit 0
fi

echo "==> 生成 Xcode 工程"
xcodegen generate

echo "==> 编译（Release / iphoneos / 不签名）"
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

APP="build/DSHGo.xcarchive/Products/Applications/DSHGo.app"
if [ ! -d "$APP" ]; then
  echo "找不到产物：$APP" >&2
  exit 1
fi

pack() {
  local name="$1"
  rm -rf build/Payload
  mkdir -p build/Payload
  cp -R "$APP" build/Payload/
  ( cd build && rm -f "$name" && zip -qry "$name" Payload )
  echo "产物：$(pwd)/build/$name"
}

case "$MODE" in
  troll)
    echo "==> TrollStore 模式：注入沙盒豁免权利"
    if ! command -v ldid >/dev/null; then
      echo "==> 安装 ldid"
      if command -v brew >/dev/null; then
        brew install ldid || brew install ProcursusTeam/ldid/ldid
      else
        echo "需要 ldid：https://github.com/ProcursusTeam/ldid" >&2
        exit 1
      fi
    fi
    BIN="$APP/DSHGo"
    if [ ! -f "$BIN" ]; then
      echo "找不到主二进制：$BIN" >&2
      exit 1
    fi
    ldid -STrollStore.entitlements "$BIN"
    echo "--- 注入结果 ---"
    ldid -e "$BIN" | head -20
    pack "DSHGo-trollstore.ipa"
    echo ""
    echo "装法（任选）："
    echo "  A) 传到手机 → 文件 App 里长按 → 共享 → TrollStore"
    echo "  B) 手机 Safari 打开 trollstore:// 链接直接装"
    echo "  C) TrollStore 里点右上角 + → 选这个 ipa"
    ;;

  sign)
    echo "==> 本机自签"
    rm -rf build/signed && mkdir -p build/signed
    rm -rf build/Payload && mkdir -p build/Payload
    cp -R "$APP" build/Payload/
    codesign -f -s - --deep build/Payload/DSHGo.app
    ( cd build && zip -qry DSHGo-signed.ipa Payload )
    echo "产物：$(pwd)/build/DSHGo-signed.ipa"
    ;;

  *)
    pack "DSHGo-unsigned.ipa"
    echo ""
    echo "下一步："
    echo "  * TrollStore 用户：./build.sh troll 出带沙盒豁免的包"
    echo "  * 自签用户：Sideloadly 拖入 ipa，填 Apple ID"
    ;;
esac
