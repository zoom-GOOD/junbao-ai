#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# 把未签名的 JunbaoAI.app 手工打包成未签名 IPA
#
# 用法：
#   Scripts/package_ipa.sh build/DerivedData/Build/Products/Release-iphoneos/JunbaoAI.app
#   （不带参数时自动在 build/DerivedData 下搜索 Release-iphoneos 的 .app）
#
# 产物：build/JunbaoAI.ipa（未签名）
# ---------------------------------------------------------------------------
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="${BUILD_DIR:-$ROOT_DIR/build}"
OUTPUT_IPA="${OUTPUT_IPA:-$BUILD_DIR/JunbaoAI.ipa}"
APP_PATH="${1:-}"

if [ -z "$APP_PATH" ]; then
  APP_PATH="$(find "$BUILD_DIR" -type d -name "JunbaoAI.app" -path "*Release-iphoneos*" | head -n 1 || true)"
fi

if [ -z "$APP_PATH" ] || [ ! -d "$APP_PATH" ]; then
  echo "!! 找不到 JunbaoAI.app，请先执行 xcodebuild 并把路径作为第一个参数传入" >&2
  exit 1
fi

echo "==> App 包：$APP_PATH"

# 关键校验：模型权重必须真的被打进 App，否则装机后必然加载失败
GGUF_COUNT="$(find "$APP_PATH" -maxdepth 2 -name "*.gguf" | wc -l | tr -d ' ')"
if [ "$GGUF_COUNT" -eq 0 ]; then
  echo "!! App 包内没有 .gguf 权重，请先执行 Scripts/download_model.sh" >&2
  exit 1
fi
echo "==> 包内权重："
find "$APP_PATH" -maxdepth 2 -name "*.gguf" -exec ls -lh {} \; | sed 's/^/    /'

STAGE_DIR="$BUILD_DIR/ipa-stage"
rm -rf "$STAGE_DIR"
mkdir -p "$STAGE_DIR/Payload"
cp -R "$APP_PATH" "$STAGE_DIR/Payload/"

rm -f "$OUTPUT_IPA"
( cd "$STAGE_DIR" && zip -qry "$OUTPUT_IPA" Payload )

echo "==> 未签名 IPA 生成完成：$OUTPUT_IPA"
ls -lh "$OUTPUT_IPA"
echo "==> 说明：该 IPA 未做任何代码签名，需通过 TrollStore / AltStore / Sideloadly 自行签名或安装"
