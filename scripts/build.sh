#!/usr/bin/env bash
# 构建鸿蒙 HAP。用法：scripts/build.sh [debug|release]
# 依赖见 docs/BUILDING.md（OpenHarmony SDK 26 + hvigor 6.26.x）。
set -euo pipefail

HARMONY_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# 2026-11-29 起仓根即产品树根（不再是父仓的 harmony/ 子树）；
# 在 git worktree 里"上一级"是 .dsh-ops/worktrees，取它会找不到 SDK —— 所以根就是脚本上一级。
REPO_ROOT="$HARMONY_DIR"

# SDK 解析顺序：显式环境变量 → 仓内 .ohos-sdk → 系统 /opt/deveco-sdk/openharmony-sdk
if [ -n "${OHOS_BASE_SDK_HOME:-}" ]; then
  SDK_HOME="$OHOS_BASE_SDK_HOME"
elif [ -d "$REPO_ROOT/.ohos-sdk/linux/26.0.0/ets" ]; then
  SDK_HOME="$REPO_ROOT/.ohos-sdk/linux"
elif [ -d "/opt/deveco-sdk/openharmony-sdk/26.0.0/ets" ]; then
  SDK_HOME="/opt/deveco-sdk/openharmony-sdk"
else
  SDK_HOME="$REPO_ROOT/.ohos-sdk/linux"
fi
HVIGOR_HOME="${HVIGOR_HOME:-$REPO_ROOT/.ohos-tools/node_modules}"
BUILD_MODE="${1:-debug}"

# issue #172 SDK 26.0.1 (HarmonySDK) layout: openharmony/ + hms/ under root, no 26.0.0 version dir
if [ ! -d "$SDK_HOME/26.0.0/ets" ] && [ ! -d "$SDK_HOME/openharmony/ets" ]; then
  echo "缺少 OpenHarmony SDK：$SDK_HOME/26.0.0/ets" >&2
  echo "下载与目录要求见 docs/BUILDING.md" >&2
  exit 1
fi
if [ ! -f "$HVIGOR_HOME/@ohos/hvigor/bin/hvigor.js" ]; then
  echo "缺少 hvigor：$HVIGOR_HOME/@ohos/hvigor/bin/hvigor.js" >&2
  exit 1
fi

# HarmonyOS runtime: DEVECO_SDK_HOME passthrough; hms kits via @kit.UIDesignKit (issue #172, HDS redesign)
export DEVECO_SDK_HOME="${DEVECO_SDK_HOME:-}"

cd "$HARMONY_DIR"
OHOS_BASE_SDK_HOME="$SDK_HOME" \
NODE_HOME="${NODE_HOME:-/usr/bin}" \
NODE_PATH="$HVIGOR_HOME" \
node "$HVIGOR_HOME/@ohos/hvigor/bin/hvigor.js" \
  --mode module -p product=default -p buildMode="$BUILD_MODE" assembleHap --no-daemon

echo
echo "产物：$HARMONY_DIR/entry/build/default/outputs/default/entry-default-unsigned.hap"
