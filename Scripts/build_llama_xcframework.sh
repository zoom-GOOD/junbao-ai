#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# 构建 llama.cpp 静态 XCFramework（仅 iOS 真机 arm64）
#
# 产物：Frameworks/llama.xcframework
#   └── ios-arm64/
#         ├── libllama_all.a   （llama + ggml + ggml-cpu + ggml-metal 合并后的静态库）
#         └── Headers/*.h      （llama.h 与 ggml 头文件）
#
# 用法：
#   Scripts/build_llama_xcframework.sh
#   LLAMA_CPP_REF=b6123 Scripts/build_llama_xcframework.sh   # 默认即 b6123，已固定
# ---------------------------------------------------------------------------
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LLAMA_CPP_REPO="${LLAMA_CPP_REPO:-https://github.com/ggml-org/llama.cpp.git}"
# 版本已固定：b6123（2025-08-09）。这是最后一个仍在用 bXXXX 顺序编号、
# 且对 Xcode 14.x / clang 15（macOS 13）友好的稳定点。
# llama.cpp 上游现已进入 v1.x 语义化版本，master 会要求更新的 CMake 与 C++ 标准，
# 在 macOS 13 + Xcode 14.3.1 上大概率编译失败，因此不要改回 master。
LLAMA_CPP_REF="${LLAMA_CPP_REF:-b6123}"
IOS_DEPLOYMENT_TARGET="${IOS_DEPLOYMENT_TARGET:-14.7}"
WORK_DIR="${WORK_DIR:-$ROOT_DIR/.build/llama.cpp}"
BUILD_DIR="$WORK_DIR/build-ios"
STAGE_DIR="$ROOT_DIR/.build/xcframework-stage"
OUT_XCFRAMEWORK="$ROOT_DIR/Frameworks/llama.xcframework"

echo "==> [1/5] 准备 llama.cpp 源码（$LLAMA_CPP_REF）"
if [ ! -d "$WORK_DIR/.git" ]; then
  rm -rf "$WORK_DIR"
  mkdir -p "$(dirname "$WORK_DIR")"
  if ! git clone --depth 1 --branch "$LLAMA_CPP_REF" "$LLAMA_CPP_REPO" "$WORK_DIR"; then
    echo "!! 无法克隆 llama.cpp 的 '$LLAMA_CPP_REF'，请检查网络或代理。" >&2
    echo "   网络受限时可先手动克隆到 $WORK_DIR 后重跑本脚本。" >&2
    exit 1
  fi
else
  git -C "$WORK_DIR" fetch --depth 1 origin "$LLAMA_CPP_REF"
  git -C "$WORK_DIR" checkout -q FETCH_HEAD
fi
echo "    llama.cpp commit: $(git -C "$WORK_DIR" rev-parse --short HEAD)"

echo "==> [2/5] 配置 CMake（静态库 / arm64 / Metal / Accelerate）"
rm -rf "$BUILD_DIR"
cmake -S "$WORK_DIR" -B "$BUILD_DIR" \
  -DCMAKE_SYSTEM_NAME=iOS \
  -DCMAKE_OSX_SYSROOT=iphoneos \
  -DCMAKE_OSX_ARCHITECTURES=arm64 \
  -DCMAKE_OSX_DEPLOYMENT_TARGET="$IOS_DEPLOYMENT_TARGET" \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_XCODE_ATTRIBUTE_CODE_SIGNING_ALLOWED=NO \
  -DBUILD_SHARED_LIBS=OFF \
  -DLLAMA_BUILD_TESTS=OFF \
  -DLLAMA_BUILD_EXAMPLES=OFF \
  -DLLAMA_BUILD_SERVER=OFF \
  -DLLAMA_BUILD_TOOLS=OFF \
  -DLLAMA_CURL=OFF \
  -DGGML_NATIVE=OFF \
  -DGGML_METAL=ON \
  -DGGML_METAL_EMBED_LIBRARY=ON \
  -DGGML_ACCELERATE=ON \
  -DGGML_BLAS=OFF \
  -DGGML_OPENMP=OFF

echo "==> [3/5] 编译（可并行，约 5-15 分钟）"
# 内存吃紧的机器（如 8GB 黑苹果）请设 JOBS=2 或 4，避免编译期 OOM
JOBS="${JOBS:-$(sysctl -n hw.ncpu)}"
echo "    并行任务数：$JOBS"
cmake --build "$BUILD_DIR" --config Release -j "$JOBS"

echo "==> [4/5] 合并静态库并收集头文件"
rm -rf "$STAGE_DIR"
mkdir -p "$STAGE_DIR/include"

STATIC_LIBS="$(find "$BUILD_DIR" -name "*.a" -type f | sort)"
if [ -z "$STATIC_LIBS" ]; then
  echo "!! 未找到任何 .a 静态库，构建可能失败" >&2
  exit 1
fi
echo "    找到静态库："
echo "$STATIC_LIBS" | sed 's/^/      /'

# shellcheck disable=SC2086
libtool -static -o "$STAGE_DIR/libllama_all.a" $STATIC_LIBS

find "$WORK_DIR/include" "$WORK_DIR/ggml/include" -maxdepth 1 -name "*.h" -type f \
  -exec cp {} "$STAGE_DIR/include/" \;
# 老版本 llama.cpp 把头文件平铺在仓库根目录，这里兜底再收集一次
find "$WORK_DIR" -maxdepth 1 -name "llama.h" -type f -exec cp {} "$STAGE_DIR/include/" \;
echo "    头文件数量：$(find "$STAGE_DIR/include" -name '*.h' | wc -l | tr -d ' ')"

echo "==> [5/5] 生成 XCFramework"
rm -rf "$OUT_XCFRAMEWORK"
mkdir -p "$(dirname "$OUT_XCFRAMEWORK")"
xcodebuild -create-xcframework \
  -library "$STAGE_DIR/libllama_all.a" \
  -headers "$STAGE_DIR/include" \
  -output "$OUT_XCFRAMEWORK"

echo "==> 完成：$OUT_XCFRAMEWORK"
find "$OUT_XCFRAMEWORK" -maxdepth 2 -name "*.a" -o -maxdepth 2 -name "Headers" | sed 's/^/    /'
