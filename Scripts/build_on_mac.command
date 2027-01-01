#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# 君宝AI · macOS 一键构建脚本
#
# 作用：在已安装 Xcode 的 macOS（含黑苹果）上，从源码一路构建出未签名 IPA。
#       全程无需 Apple 开发者账号、无需签名证书。
#
# 用法（任选其一）：
#   1) 在 Finder 里双击本文件
#   2) 终端执行：./Scripts/build_on_mac.command
#   3) 内存小于 12GB 时建议限制并行度：JOBS=4 ./Scripts/build_on_mac.command
#
# 产物：build/JunbaoAI.ipa（未签名，约 1.03 GB）
#
# 前置：已安装 Xcode（App Store 下载），并执行过一次
#       sudo xcode-select -s /Applications/Xcode.app
# ---------------------------------------------------------------------------

set -uo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR" || exit 1

LOG_FILE="$ROOT_DIR/build/build-on-mac.log"
mkdir -p "$ROOT_DIR/build"

step()  { printf "\n\033[1;36m==> %s\033[0m\n" "$1"; }
info()  { printf "    %s\n" "$1"; }
warn()  { printf "\033[1;33m[警告] %s\033[0m\n" "$1"; }
fail()  { printf "\n\033[1;31m[失败] %s\033[0m\n" "$1"; printf "\n详细日志：%s\n" "$LOG_FILE"; pause_exit 1; }

pause_exit() {
  echo
  if [ -t 0 ]; then read -r -p "按回车键关闭窗口..." _ || true; fi
  exit "${1:-0}"
}

# 全部输出同时写入日志，便于出错时排查
exec > >(tee -a "$LOG_FILE") 2>&1
echo "===== 君宝AI 构建开始：$(date) ====="

# ---------------------------------------------------------------------------
step "0/6 环境自检"
MACOS_VER="$(sw_vers -productVersion)"
MACOS_MAJOR="${MACOS_VER%%.*}"
MACOS_MINOR="$(printf '%s' "$MACOS_VER" | cut -d. -f2)"
info "macOS 版本：$MACOS_VER"
case "$MACOS_MAJOR" in
  13) info "本机可用 Xcode：14.3.1（13.0+）或 15.2（需 13.5+）；Xcode 15.3 起要求 macOS 14" ;;
  14) info "本机可用 Xcode：15.x ~ 16.2" ;;
  15) info "本机可用 Xcode：16.3 及更高" ;;
  *)  info "本机可用 Xcode：14.3.1 及更高" ;;
esac
info "CPU 架构：$(uname -m)"
info "内存大小：$(( $(sysctl -n hw.memsize) / 1024 / 1024 / 1024 )) GB"

if ! xcode-select -p >/dev/null 2>&1; then
  fail "未检测到 Xcode。请先从 App Store 安装 Xcode，然后执行：
       sudo xcode-select -s /Applications/Xcode.app"
fi
XCODE_PATH="$(xcode-select -p)"
info "Xcode 路径：$XCODE_PATH"
XC_VER="$(xcodebuild -version 2>/dev/null | awk 'NR==1{print $2}')"
info "Xcode 版本：${XC_VER:-未知}"
if [ -n "$XC_VER" ]; then
  XC_MAJOR="${XC_VER%%.*}"
  if [ "$MACOS_MAJOR" = "13" ] && [ "${MACOS_MINOR:-0}" -lt 5 ] 2>/dev/null && [ "${XC_MAJOR:-0}" -ge 15 ] 2>/dev/null; then
    fail "Xcode $XC_VER 要求 macOS 13.5 或更高，当前系统是 $MACOS_VER。二选一：
         1) 系统升级到 macOS 13.5+，继续用当前 Xcode（推荐）；
         2) 保持现有系统，改装 Xcode 14.3.1（支持 macOS 13.0+，本工程同样可完整构建）。
       Xcode 14.3.1 下载：https://developer.apple.com/download/all/ （Apple ID 登录，免费）"
  fi
  if [ "${XC_MAJOR:-0}" -lt 14 ] 2>/dev/null; then
    fail "Xcode $XC_VER 版本过低。本工程需要 Xcode 14.3.1 或更高（Swift 5 / C++17 / iOS 14.7 部署目标）。"
  fi
fi

SDK_VER="$(xcrun --sdk iphoneos --show-sdk-version 2>/dev/null || echo '')"
if [ -z "$SDK_VER" ]; then
  fail "找不到 iOS SDK（iphoneos）。请确认 Xcode 完整安装，而不是只有 Command Line Tools。"
fi
info "iOS SDK 版本：$SDK_VER"

# 内存 <= 8GB 时自动降低并行度，避免编译期内存耗尽
MEM_GB=$(( $(sysctl -n hw.memsize) / 1024 / 1024 / 1024 ))
if [ -z "${JOBS:-}" ]; then
  if [ "$MEM_GB" -le 9 ]; then JOBS=3; else JOBS="$(sysctl -n hw.ncpu)"; fi
fi
info "编译并行度：$JOBS"

# ---------------------------------------------------------------------------
step "1/6 检查并安装依赖（cmake / xcodegen）"
MISSING=()
for tool in cmake xcodegen; do
  command -v "$tool" >/dev/null 2>&1 || MISSING+=("$tool")
done

TOOLS_DIR="$ROOT_DIR/build/tools"

# Homebrew 已停止支持旧 macOS 时会拒绝安装，这里提供官方二进制兜底
install_cmake_manual() {
  local ver="3.29.6"
  local url="https://github.com/Kitware/CMake/releases/download/v${ver}/cmake-${ver}-macos-universal.tar.gz"
  info "改用 CMake 官方二进制（${ver}）..."
  mkdir -p "$TOOLS_DIR"
  curl -fL --retry 3 --connect-timeout 20 -o "$TOOLS_DIR/cmake.tar.gz" "$url" || return 1
  tar -xzf "$TOOLS_DIR/cmake.tar.gz" -C "$TOOLS_DIR" || return 1
  local appdir
  appdir="$(find "$TOOLS_DIR" -maxdepth 2 -type d -name 'cmake-*.app' 2>/dev/null | head -n 1)"
  [ -n "$appdir" ] || return 1
  export PATH="$appdir/Contents/bin:$PATH"
  hash -r 2>/dev/null || true
  command -v cmake >/dev/null 2>&1
}

install_xcodegen_manual() {
  local ver="2.43.0"
  local url="https://github.com/yonaskolb/XcodeGen/releases/download/${ver}/xcodegen.zip"
  info "改用 XcodeGen 官方二进制（${ver}）..."
  mkdir -p "$TOOLS_DIR"
  curl -fL --retry 3 --connect-timeout 20 -o "$TOOLS_DIR/xcodegen.zip" "$url" || return 1
  rm -rf "$TOOLS_DIR/xcodegen"
  unzip -oq "$TOOLS_DIR/xcodegen.zip" -d "$TOOLS_DIR" || return 1
  export PATH="$TOOLS_DIR/xcodegen:$PATH"
  hash -r 2>/dev/null || true
  command -v xcodegen >/dev/null 2>&1
}

for tool in "${MISSING[@]}"; do
  installed=0
  if command -v brew >/dev/null 2>&1; then
    info "尝试 Homebrew 安装 $tool ..."
    brew install "$tool" >/dev/null 2>&1 && installed=1
  fi
  if [ "$installed" -ne 1 ]; then
    "install_${tool}_manual" || fail "自动安装 $tool 失败。请手动安装后重跑本脚本：
       CMake：https://cmake.org/download/ （macOS universal .tar.gz，解压后把 bin 加进 PATH）
       XcodeGen：https://github.com/yonaskolb/XcodeGen/releases （下载 xcodegen.zip 解压，把目录加进 PATH）"
  fi
  info "$tool 就绪：$(command -v "$tool")"
done
info "cmake：$(cmake --version | head -n 1)"
info "xcodegen：$(xcodegen --version 2>&1 | head -n 1)"

# ---------------------------------------------------------------------------
step "2/6 编译 llama.cpp 静态 XCFramework（约 5~15 分钟，视 CPU）"
info "llama.cpp 版本：已固定 b6123（不用 master，避免新工具链要求）"
chmod +x Scripts/*.sh 2>/dev/null || true

if ! JOBS="$JOBS" Scripts/build_llama_xcframework.sh; then
  warn "带 Metal 后端编译失败，自动关闭 Metal 重试（App 会退化为 CPU 推理，速度较慢但可用）"
  if ! JOBS="$JOBS" GGML_METAL=OFF Scripts/build_llama_xcframework.sh; then
    fail "llama.cpp 编译失败。若日志里是与 Metal / metallib 相关的错误，
       请在终端改用：GGML_METAL=OFF JOBS=3 ./Scripts/build_on_mac.command"
  fi
fi

if [ ! -d "Frameworks/llama.xcframework" ]; then
  fail "未生成 Frameworks/llama.xcframework，构建中止。"
fi
info "已生成 Frameworks/llama.xcframework"

# ---------------------------------------------------------------------------
step "3/6 下载模型权重 Qwen2.5-1.5B-Instruct Q4_K_M（约 1.04 GB）"
info "国内网络较慢属正常，脚本会在官方源失败时自动切镜像站"
Scripts/download_model.sh || fail "模型下载失败，请检查网络后重试本脚本（已下载部分会自动续传）。"

# ---------------------------------------------------------------------------
step "4/6 生成 Xcode 工程"
xcodegen generate --spec project.yml || fail "XcodeGen 生成工程失败，请检查 project.yml。"
info "已生成 JunbaoAI.xcodeproj"

# ---------------------------------------------------------------------------
step "5/6 编译 App（Release / arm64 / 不签名，约 5~15 分钟）"
set -o pipefail
xcodebuild \
  -project JunbaoAI.xcodeproj \
  -scheme JunbaoAI \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath build/DerivedData \
  ARCHS=arm64 \
  ONLY_ACTIVE_ARCH=NO \
  IPHONEOS_DEPLOYMENT_TARGET=14.7 \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  DEVELOPMENT_TEAM="" \
  PROVISIONING_PROFILE_SPECIFIER="" \
  build 2>&1 | tee build-xcodebuild.log

if [ "${PIPESTATUS[0]}" -ne 0 ]; then
  echo
  warn "编译失败，以下是最后 40 行错误摘要："
  grep -iE "error:|fatal error|failed" build-xcodebuild.log | tail -n 40 || tail -n 40 build-xcodebuild.log
  fail "xcodebuild 编译失败。完整日志见 build-xcodebuild.log，把该文件发给我可以直接定位。"
fi

# ---------------------------------------------------------------------------
step "6/6 打包未签名 IPA"
Scripts/package_ipa.sh build/DerivedData/Build/Products/Release-iphoneos/JunbaoAI.app \
  || fail "IPA 打包失败。"

IPA_PATH="$ROOT_DIR/build/JunbaoAI.ipa"
if [ ! -f "$IPA_PATH" ]; then
  fail "未找到产物 build/JunbaoAI.ipa"
fi

echo
printf "\033[1;32m========================================================\033[0m\n"
printf "\033[1;32m 构建成功\033[0m\n"
printf "\033[1;32m========================================================\033[0m\n"
info "IPA 路径：$IPA_PATH"
info "IPA 体积：$(du -h "$IPA_PATH" | cut -f1)"
echo
echo "下一步（在 iPhone 11 / iOS 14.7 上安装）："
echo "  1. 先把 iPhone 用数据线连到这台 Mac，或用隔空投送 / 网盘把 ipa 传到手机"
echo "  2. 手机上打开 TrollStore，点底部 + 或从「文件」选择该 ipa 安装"
echo "  3. 首次打开君宝AI 会花 1~2 分钟把权重解压到沙盒，之后即可离线对话"
echo
echo "若手机还没装 TrollStore：iOS 14.7 属于支持范围（14.0~18.5），"
echo "可用 AltStore / Sideloadly 先侧载 TrollStore 安装器，再装本 ipa 实现永久签名。"

# 自动在 Finder 中选中产物
open -R "$IPA_PATH" 2>/dev/null || true

echo
info "完整日志：$LOG_FILE"
pause_exit 0