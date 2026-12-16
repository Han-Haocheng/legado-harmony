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

# Flutter 前端（issue #511 B0）：工具链 pin 见 FLUTTER.lock，har 前置与断言见 scripts/prepare-flutter-har.sh。
# 工具链缺失时只跳过 Flutter 侧（FLUTTER_USED=0），ArkTS 侧照常构建。
source "$REPO_ROOT/scripts/_flutter-toolchain.sh"
FLUTTER_USED=0

# SDK / hvigor 解析与 scripts/gate-harmony-reach.mjs **同源**：唯一实现 scripts/_deveco-toolchain.sh（#333）。
# 口径背景（2026-12-13 实测，issue #172 SDK 26.0.1 之后）：整机 HAP 的 @kit.UIDesignKit 等 hms kits
# 只有 HarmonyOS SDK（/opt/deveco-sdk/HarmonySDK/26.0.1）里有，路由键是 DEVECO_SDK_HOME；
# 旧 .ohos-tools(6.26.9)+空 DEVECO 的直连链路已打不出整机 HAP（00303217/00303313 实测）。
# 故优先 DevEco cmdline-tools 自带 hvigor（6.26.22，官方 hvigorw 同款、免网络安装），缺了回退旧链路；
# cmdline-tools 平铺布局所需的 @ohos/ 软链壳也由该解析脚本建在 <repo>/.tmp-work/hvigor-shim。
source "$REPO_ROOT/scripts/_deveco-toolchain.sh"
deveco_resolve_toolchain || exit 1
if [ -n "$DEVECO_SDK_HOME" ]; then export DEVECO_SDK_HOME; fi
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
# 由上方 scripts/_deveco-toolchain.sh 给（空值 export 会撞 hvigor 00303217，2026-12-13 实测）。
# NODE_PATH shim：hvigorfile.ts import '@ohos/hvigor-ohos-plugin' 经 NODE_PATH 解析；
# cmdline-tools 目录布局是 hvigor/、hvigor-ohos-plugin/ 平铺，需要一层 @ohos/ 软链壳。

if [ "$SOURCE" = "main" ]; then
  # ── Flutter 前置（issue #511 B0 资产落位 (i)）：先 flutter build har 产出 flutter_module/.ohos，再进 hvigor ──
  # 顺序是硬约束：hvigor 读的是 flutter_module/.ohos/flutter_module 这个节点（含 rawfile/flutter_assets）。
  if [ -d "$REPO_ROOT/flutter_module" ] && flutter_resolve_toolchain; then
    # HOME/OHOS_SDK_HOME/HOS_SDK_HOME 由 flutter_resolve_toolchain 导出（同时供 hvigor 内的 FlutterTask 与 ohpm 用）
    bash "$REPO_ROOT/scripts/prepare-flutter-har.sh" "$BUILD_MODE" || exit 1
    FLUTTER_USED=1
  else
    echo "[build.sh] 未找到 Flutter 工具链（$FLUTTER_BIN）：跳过 flutter build har"
  fi

  # ── main 包：现有流程不动（拍板 P3：旧名保留 + 额外带来源名副本，装机链零改动）────
  cd "$HARMONY_DIR"
  OHOS_BASE_SDK_HOME="$SDK_HOME" \
  NODE_HOME="${NODE_HOME:-/usr/bin}" \
  NODE_PATH="$HVIGOR_HOME" \
  node "$HVIGOR_JS" \
    --mode module -p product=default -p buildMode="$BUILD_MODE" assembleHap --no-daemon

  mkdir -p "$REPO_ROOT/out"
  cp -f "$MAIN_OUT_DIR/entry-default-unsigned.hap" "$MAIN_HAP_COPY"

  # ── Flutter 资产后置断言（issue #511 B0 资产落位 (ii)，过渡性 fail-closed 守卫）──
  # debug HAP 必须恰好带 1 份 flutter_assets/kernel_blob.bin；缺/多都退 1，不静默通过。
  # (i) 稳定生效并复核后本断言按卡面口径摘除（不留两套）。
  if [ "$FLUTTER_USED" = "1" ] && [ "$BUILD_MODE" = "debug" ]; then
    KERNEL_COUNT="$(unzip -l "$MAIN_OUT_DIR/entry-default-unsigned.hap" 2>/dev/null | grep -c 'flutter_assets/kernel_blob.bin' || true)"
    if [ "$KERNEL_COUNT" != "1" ]; then
      echo "FAIL(flutter-assets): HAP 内 flutter_assets/kernel_blob.bin 计数=$KERNEL_COUNT，期望 1" >&2
      echo "  定因入口：仓根 build-profile.json5 的 flutter_module 节点 + hvigorconfig.ts injectNativeModules" >&2
      exit 1
    fi
    echo "Flutter 资产断言：kernel_blob=$KERNEL_COUNT（mode=$BUILD_MODE）"
  fi

  echo
  echo "产物：$MAIN_OUT_DIR/entry-default-unsigned.hap"
  echo "副本：$MAIN_HAP_COPY"
else
  # ── subtree 包（拍板 P1/P2）：split lib/quickjs → 临时 worktree → @legado/jsengine HAR。
  # split 出模块完整历史（含 libs/arm64-v8a/libquickjsbridge.so 随树带走）。split 根同时充当
  # 「模块目录」与「工程根」，两个角色在 hvigor 里要不同的 build-profile.json5（工程级挂
  # modules[]、模块级是 apiType/targets），所以把 split 内容整体挪进 quickjs/ 子目录当模块，
  # 工程根另写项目级 profile + 根 oh-package + hvigor-config + AppScope（独立 HAR 工程布局，实测可行）。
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
  cd "$SPLIT_WT"
  OHOS_BASE_SDK_HOME="$SDK_HOME" \
  NODE_HOME="${NODE_HOME:-/usr/bin}" \
  NODE_PATH="$HVIGOR_HOME" \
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
