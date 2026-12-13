#!/usr/bin/env bash
# 构建鸿蒙 HAP / HAR 双包（issue #194，拍板 P1/P2/P3）。用法：
#   scripts/build.sh [debug|release] [--source=<main|subtree>]
# 依赖见 docs/BUILDING.md（OpenHarmony SDK 26 + hvigor 6.26.x）。
# --source=main（默认）：现有流程不动，打 entry HAP——保留旧名 entry-default-unsigned.hap，
#   并额外复制一份 legado-<versionName>-main-<短sha>.hap 副本（装机脚本默认值不受影响）。
# --source=subtree：git subtree split lib/quickjs → 临时 worktree → 生成项目级 build-profile →
#   assembleHar 打 @legado/jsengine HAR（unsigned，库包不签名不安装），产物
#   legado-jsengine-<versionName>-subtree-<短sha>.har。
# 版本号一律从 AppScope/app.json5 现读，不写死；短 sha 取当前 HEAD（两条产物同源可对账）。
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
# hvigor 解析（2026-12-13 实测，issue #172 SDK 26.0.1 之后）：整机 HAP 的 @kit.UIDesignKit 等 hms kits
# 只有 HarmonyOS SDK（/opt/deveco-sdk/HarmonySDK/26.0.1）里有，路由键是 DEVECO_SDK_HOME；
# 旧 .ohos-tools(6.26.9)+空 DEVECO 的直连链路已打不出整机 HAP（00303217/00303313 实测）。
# 优先 DevEco cmdline-tools 自带 hvigor（6.26.22，官方 hvigorw 同款、免网络安装，同
# arkui-kit packages/harmony/build.sh 的验证组合）；缺了回退 .ohos-tools 旧链路。
CMDLINE_HVIGOR="/opt/deveco-sdk/cmdline-tools/hvigor"
if [ -f "$CMDLINE_HVIGOR/hvigor/bin/hvigor.js" ]; then
  HVIGOR_JS="$CMDLINE_HVIGOR/hvigor/bin/hvigor.js"
  HVIGOR_SHIM_SRC="$CMDLINE_HVIGOR"
  DEVECO_SDK_HOME="${DEVECO_SDK_HOME:-/opt/deveco-sdk}"
  export DEVECO_SDK_HOME
elif [ -f "$HVIGOR_HOME/@ohos/hvigor/bin/hvigor.js" ]; then
  HVIGOR_JS="$HVIGOR_HOME/@ohos/hvigor/bin/hvigor.js"
  HVIGOR_SHIM_SRC="$HVIGOR_HOME/@ohos"
else
  echo "缺少 hvigor：$CMDLINE_HVIGOR/hvigor/bin/hvigor.js 与 $HVIGOR_HOME/@ohos/hvigor/bin/hvigor.js 都不存在" >&2
  exit 1
fi
BUILD_MODE="debug"
SOURCE="main"
for arg in "$@"; do
  case "$arg" in
    debug|release) BUILD_MODE="$arg" ;;
    --source=main|--source=subtree) SOURCE="${arg#--source=}" ;;
    *)
      echo "未知参数：$arg（用法：scripts/build.sh [debug|release] [--source=<main|subtree>]）" >&2
      exit 2
      ;;
  esac
done

# 版本号真源：AppScope/app.json5 现读（不写死；正则兼容 json5 注释）。
VERSION_NAME="$(node -e 'const fs=require("fs");const j=fs.readFileSync(process.argv[1],"utf8");const m=j.match(/"versionName"\s*:\s*"([^"]+)"/);if(!m){console.error("AppScope/app.json5 缺 versionName");process.exit(1)}console.log(m[1])' "$REPO_ROOT/AppScope/app.json5")"
SHORT_SHA="$(git -C "$REPO_ROOT" rev-parse --short HEAD)"
MAIN_OUT_DIR="$REPO_ROOT/entry/build/default/outputs/default"
MAIN_HAP_COPY="$REPO_ROOT/out/legado-${VERSION_NAME}-main-${SHORT_SHA}.hap"
SUBTREE_HAR="$REPO_ROOT/out/legado-jsengine-${VERSION_NAME}-subtree-${SHORT_SHA}.har"

# issue #172 SDK 26.0.1 (HarmonySDK) layout: openharmony/ + hms/ under root, no 26.0.0 version dir
if [ ! -d "$SDK_HOME/26.0.0/ets" ] && [ ! -d "$SDK_HOME/openharmony/ets" ]; then
  echo "缺少 OpenHarmony SDK：$SDK_HOME/26.0.0/ets" >&2
  echo "下载与目录要求见 docs/BUILDING.md" >&2
  exit 1
fi
# HarmonyOS runtime: hms kits via @kit.UIDesignKit（issue #172）。DEVECO_SDK_HOME 的默认值
# 在上方 hvigor 解析块设置（空值 export 会撞 hvigor 00303217，2026-12-13 实测）。
# NODE_PATH shim：hvigorfile.ts import '@ohos/hvigor-ohos-plugin' 经 NODE_PATH 解析；
# cmdline-tools 目录布局是 hvigor/、hvigor-ohos-plugin/ 平铺，需要一层 @ohos/ 软链壳。

if [ "$SOURCE" = "main" ]; then
  # ── main 包：现有流程不动（拍板 P3：旧名保留 + 额外带来源名副本，装机链零改动）────
  cd "$HARMONY_DIR"
  SHIM_DIR="$REPO_ROOT/.tmp-work/hvigor-shim"
  mkdir -p "$SHIM_DIR/@ohos"
  ln -sfn "$HVIGOR_SHIM_SRC/hvigor" "$SHIM_DIR/@ohos/hvigor"
  ln -sfn "$HVIGOR_SHIM_SRC/hvigor-ohos-plugin" "$SHIM_DIR/@ohos/hvigor-ohos-plugin"
  OHOS_BASE_SDK_HOME="$SDK_HOME" \
  NODE_HOME="${NODE_HOME:-/usr/bin}" \
  NODE_PATH="$SHIM_DIR" \
  node "$HVIGOR_JS" \
    --mode module -p product=default -p buildMode="$BUILD_MODE" assembleHap --no-daemon

  mkdir -p "$REPO_ROOT/out"
  cp -f "$MAIN_OUT_DIR/entry-default-unsigned.hap" "$MAIN_HAP_COPY"
  echo
  echo "产物：$MAIN_OUT_DIR/entry-default-unsigned.hap"
  echo "副本：$MAIN_HAP_COPY"
else
  # ── subtree 包（拍板 P1/P2）：split lib/quickjs → 临时 worktree → @legado/jsengine HAR。
  # split 出模块完整历史（含 libs/arm64-v8a/libquickjsbridge.so 随树带走）。split 根同时充当
  # 「模块目录」与「工程根」，两个角色在 hvigor 里要不同的 build-profile.json5（工程级挂
  # modules[]、模块级是 apiType/targets），所以把 split 内容整体挪进 quickjs/ 子目录当模块，
  # 工程根另写项目级 profile + 根 oh-package + hvigor-config + AppScope（布局同
  # arkui-kit packages/harmony 的独立 HAR 工程实测）。
  SPLIT_BRANCH="tmp/dual-pack-split"
  SPLIT_WT="$REPO_ROOT/.tmp-work/dual-pack-split-wt"
  rm -rf "$SPLIT_WT"
  git -C "$REPO_ROOT" branch -D "$SPLIT_BRANCH" 2>/dev/null || true
  echo "== git subtree split --prefix=lib/quickjs（临时分支 $SPLIT_BRANCH）=="
  git -C "$REPO_ROOT" subtree split --prefix=lib/quickjs -b "$SPLIT_BRANCH" HEAD >/dev/null
  git -C "$REPO_ROOT" worktree add --detach "$SPLIT_WT" "$SPLIT_BRANCH" >/dev/null
  cleanup_split() {
    git -C "$REPO_ROOT" worktree remove --force "$SPLIT_WT" 2>/dev/null || true
    git -C "$REPO_ROOT" branch -D "$SPLIT_BRANCH" 2>/dev/null || true
  }
  trap cleanup_split EXIT

  mkdir "$SPLIT_WT/quickjs"
  find "$SPLIT_WT" -mindepth 1 -maxdepth 1 ! -name .git ! -name quickjs -exec cp -a {} "$SPLIT_WT/quickjs/" \;
  # split 根残留的是模块级文件：hvigorfile.ts(harTasks) 留在工程根会撞 00302032
  # 「no system plugins were found in hvigorfile」，必须覆写为工程级 appTasks；
  # 模块级 build-profile/oh-package 已被下方 heredoc 覆写。AppScope 只在缺时补。
  cat > "$SPLIT_WT/hvigorfile.ts" <<'TS'
import { appTasks } from '@ohos/hvigor-ohos-plugin';

export default {
  system: appTasks,
  plugins: []
}
TS
  cat > "$SPLIT_WT/oh-package.json5" <<'JSON5'
{
  "modelVersion": "6.0.0",
  "name": "legado-jsengine-pack",
  "version": "1.0.0",
  "description": "临时工程根清单：仅用于从 lib/quickjs 子树打 @legado/jsengine HAR（scripts/build.sh --source=subtree）",
  "dependencies": {}
}
JSON5
  cat > "$SPLIT_WT/build-profile.json5" <<'JSON5'
{
  "app": {
    "products": [
      {
        "name": "default",
        "compileSdkVersion": "26.0.1",
        "compatibleSdkVersion": "26.0.0",
        "targetSdkVersion": "26.0.0",
        "runtimeOS": "HarmonyOS",
        "buildOption": {
          "strictMode": {
            "caseSensitiveCheck": true,
            "useNormalizedOHMUrl": true
          }
        }
      }
    ],
    "buildModeSet": [
      { "name": "debug" },
      { "name": "release" }
    ]
  },
  "modules": [
    {
      "name": "quickjs",
      "srcPath": "./quickjs",
      "targets": [
        { "name": "default", "applyToProducts": ["default"] }
      ]
    }
  ]
}
JSON5
  mkdir -p "$SPLIT_WT/hvigor"
  cp -f "$REPO_ROOT/hvigor/hvigor-config.json5" "$SPLIT_WT/hvigor/hvigor-config.json5"
  [ -d "$SPLIT_WT/AppScope" ] || cp -a "$REPO_ROOT/AppScope" "$SPLIT_WT/AppScope"
  SHIM_DIR="$REPO_ROOT/.tmp-work/hvigor-shim"
  mkdir -p "$SHIM_DIR/@ohos"
  ln -sfn "$HVIGOR_SHIM_SRC/hvigor" "$SHIM_DIR/@ohos/hvigor"
  ln -sfn "$HVIGOR_SHIM_SRC/hvigor-ohos-plugin" "$SHIM_DIR/@ohos/hvigor-ohos-plugin"

  cd "$SPLIT_WT"
  OHOS_BASE_SDK_HOME="$SDK_HOME" \
  NODE_HOME="${NODE_HOME:-/usr/bin}" \
  NODE_PATH="$SHIM_DIR" \
  node "$HVIGOR_JS" \
    --mode module -p product=default -p module=quickjs@default -p buildMode="$BUILD_MODE" assembleHar --no-daemon

  HAR_RAW="$(ls "$SPLIT_WT"/quickjs/build/default/outputs/default/*.har 2>/dev/null | head -1 || true)"
  [ -n "$HAR_RAW" ] && [ -f "$HAR_RAW" ] || { echo "未找到 HAR 产物：$SPLIT_WT/quickjs/build/default/outputs/default/*.har" >&2; exit 1; }
  mkdir -p "$REPO_ROOT/out"
  cp -f "$HAR_RAW" "$SUBTREE_HAR"
  trap - EXIT
  cleanup_split
  echo
  echo "产物：$SUBTREE_HAR"
  echo "包名：@legado/jsengine（导出面 = lib/quickjs/Index.ets；HAR 是库，不签名不安装不上设备）"
fi
