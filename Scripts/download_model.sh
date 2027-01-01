#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# 下载 Qwen2.5-1.5B-Instruct 的 GGUF 权重（Q4_K_M，约 1.0 GB）
#
# 产物：JunbaoAI/Resources/Model/qwen2.5-1.5b-instruct-q4_k_m.gguf
#
# 用法：
#   Scripts/download_model.sh
#   MODEL_BASE_URL=https://hf-mirror.com/Qwen/Qwen2.5-1.5B-Instruct-GGUF/resolve/main \
#     Scripts/download_model.sh          # 国内网络可用镜像站
# ---------------------------------------------------------------------------
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MODEL_DIR="${MODEL_DIR:-$ROOT_DIR/JunbaoAI/Resources/Model}"
FILE_NAME="${MODEL_FILE_NAME:-qwen2.5-1.5b-instruct-q4_k_m.gguf}"
MODEL_BASE_URL="${MODEL_BASE_URL:-https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF/resolve/main}"
MIN_BYTES="${MIN_BYTES:-900000000}"

TARGET="$MODEL_DIR/$FILE_NAME"
PARTIAL="$TARGET.part"

mkdir -p "$MODEL_DIR"

if [ -f "$TARGET" ]; then
  SIZE="$(wc -c < "$TARGET" | tr -d ' ')"
  if [ "$SIZE" -ge "$MIN_BYTES" ]; then
    echo "==> 已存在可用权重（$SIZE 字节），跳过下载：$TARGET"
    exit 0
  fi
  echo "==> 已有文件体积异常（$SIZE 字节），重新下载"
  rm -f "$TARGET"
fi

# 多源回退：官方源失败时自动切换镜像站（HF 的 xet-bridge 偶发 5xx / 超时）
SOURCES=(
  "$MODEL_BASE_URL"
  "https://hf-mirror.com/Qwen/Qwen2.5-1.5B-Instruct-GGUF/resolve/main"
)

OK=0
for SRC in "${SOURCES[@]}"; do
  echo "==> 尝试下载源：$SRC/$FILE_NAME"
  rm -f "$PARTIAL"
  if curl -fL --retry 3 --retry-delay 5 -C - \
      --connect-timeout 30 \
      --speed-time 60 --speed-limit 10240 \
      -o "$PARTIAL" \
      "$SRC/$FILE_NAME?download=true"; then
    SIZE="$(wc -c < "$PARTIAL" | tr -d ' ')"
    echo "==> 下载完成：$SIZE 字节（源：$SRC）"
    if [ "$SIZE" -ge "$MIN_BYTES" ] && [ "$(head -c 4 "$PARTIAL")" = "GGUF" ]; then
      OK=1
      break
    fi
    echo "!! 该源返回内容无效（体积 $SIZE），切换下一个源" >&2
  else
    echo "!! 该源下载失败，切换下一个源" >&2
  fi
done

if [ "$OK" -ne 1 ]; then
  echo "!! 所有下载源均失败：$TARGET" >&2
  exit 1
fi

SIZE="$(wc -c < "$PARTIAL" | tr -d ' ')"
if [ "$SIZE" -lt "$MIN_BYTES" ]; then
  echo "!! 权重体积不足（$SIZE < $MIN_BYTES），可能是下载中断或返回了错误页" >&2
  head -c 200 "$PARTIAL" >&2 || true
  exit 1
fi

# GGUF 魔数校验，确保不是 HTML 错误页
MAGIC="$(head -c 4 "$PARTIAL")"
if [ "$MAGIC" != "GGUF" ]; then
  echo "!! 文件头不是 GGUF（实际：$MAGIC），下载内容无效" >&2
  exit 1
fi

mv "$PARTIAL" "$TARGET"
echo "==> 已就绪：$TARGET"
ls -lh "$TARGET" || true
