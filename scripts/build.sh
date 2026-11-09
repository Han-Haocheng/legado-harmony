#!/usr/bin/env bash
# 构建鸿蒙 HAP。用法：scripts/build.sh [debug|release]
# 依赖见 docs/BUILDING.md（OpenHarmony SDK 26 + hvigor 6.26.x）。
set -euo pipefail

HARMONY_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_ROOT="$(cd "$HARMONY_DIR/.." && pwd)"

SDK_HOME="${OHOS_BASE_SDK_HOME:-$REPO_ROOT/.ohos-sdk/linux}"
HVIGOR_HOME="${HVIGOR_HOME:-$REPO_ROOT/.ohos-tools/node_modules}"
BUILD_MODE="${1:-debug}"

if [ ! -d "$SDK_HOME/26.0.0/ets" ]; then
  echo "缺少 OpenHarmony SDK：$SDK_HOME/26.0.0/ets" >&2
  echo "下载与目录要求见 docs/BUILDING.md" >&2
  exit 1
fi
if [ ! -f "$HVIGOR_HOME/@ohos/hvigor/bin/hvigor.js" ]; then
  echo "缺少 hvigor：$HVIGOR_HOME/@ohos/hvigor/bin/hvigor.js" >&2
  exit 1
fi

cd "$HARMONY_DIR"
OHOS_BASE_SDK_HOME="$SDK_HOME" \
NODE_HOME="${NODE_HOME:-/usr/bin}" \
NODE_PATH="$HVIGOR_HOME" \
node "$HVIGOR_HOME/@ohos/hvigor/bin/hvigor.js" \
  --mode module -p product=default -p buildMode="$BUILD_MODE" assembleHap --no-daemon

echo
echo "产物：$HARMONY_DIR/entry/build/default/outputs/default/entry-default-unsigned.hap"
