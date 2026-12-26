#!/usr/bin/env bash
# scripts/_deveco-toolchain.sh —— DevEco 工具链（SDK / hvigor / DEVECO_SDK_HOME）解析唯一真源（#333）
#
# build.sh 与 scripts/gate-harmony-reach.mjs 都从这里取前置，不再各写一套默认值（2026-12-16 起
# 也统一带上 Flutter 侧环境：flutter 工具链可用时 export HOME/OHOS_SDK_HOME/HOS_SDK_HOME，见文件末尾）：
# 修前 gate-harmony-reach 的缺省是 OHOS_BASE_SDK_HOME + <repo>/.ohos-tools（hvigor 6.26.9），
# 与 build.sh 的 cmdline-tools hvigor（6.26.22）+ DEVECO_SDK_HOME=/opt/deveco-sdk 不同源，裸跑必红。
#
# 解析顺序（与 build.sh 历史口径一致，背景见 docs/facts/pdf-pipeline.md「工具链」与 issue #172）：
#   SDK_HOME : OHOS_BASE_SDK_HOME → <repo>/.ohos-sdk/linux（含 26.0.0/ets）
#              → /opt/deveco-sdk/openharmony-sdk（含 26.0.0/ets）→ <repo>/.ohos-sdk/linux
#   hvigor   : /opt/deveco-sdk/cmdline-tools/hvigor（含 hvigor/bin/hvigor.js 时优先）
#              → $HVIGOR_HOME → <repo>/.ohos-tools/node_modules
#   DEVECO_SDK_HOME : 走 cmdline-tools 时默认 /opt/deveco-sdk；走 .ohos-tools 时不设默认
#                     （hms kits 的路由键；空值 export 会撞 hvigor 00303217，2026-12-13 实测）。
#
# cmdline-tools 是 hvigor/ 与 hvigor-ohos-plugin/ 平铺布局，hvigorfile.ts 的
# import '@ohos/hvigor-ohos-plugin' 要一层 @ohos/ 软链壳：解析时一并建在
# <repo>/.tmp-work/hvigor-shim（与 build.sh 共用同一路径），并把 HVIGOR_HOME 指向它（供 NODE_PATH）。
#
# 用法：
#   1) source：source <repo>/scripts/_deveco-toolchain.sh
#             deveco_resolve_toolchain || exit 1     # 成功 0；失败 1 且已打 stderr 原因
#      结果变量：SDK_HOME / HVIGOR_HOME / HVIGOR_JS / HVIGOR_SHIM_SRC / DEVECO_SDK_HOME
#   2) 直跑：bash <repo>/scripts/_deveco-toolchain.sh --print
#      打印 KEY=value 行；缺 hvigor 时值留空、rc 仍 0（是否 fail-closed 由调用方判）。
set -uo pipefail

deveco_runtime_repo_root() {
  # 仓根 = 本脚本所在 scripts/ 的上一级
  ( cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd )
}

deveco_resolve_toolchain() {
  local quiet="${1:-}"
  local root
  root="$(deveco_runtime_repo_root)"

  # ── SDK ───────────────────────────────────────────────────────────────────
  if [ -n "${OHOS_BASE_SDK_HOME:-}" ]; then
    SDK_HOME="$OHOS_BASE_SDK_HOME"
  elif [ -d "$root/.ohos-sdk/linux/26.0.0/ets" ]; then
    SDK_HOME="$root/.ohos-sdk/linux"
  elif [ -d "/opt/deveco-sdk/openharmony-sdk/26.0.0/ets" ]; then
    SDK_HOME="/opt/deveco-sdk/openharmony-sdk"
  else
    SDK_HOME="$root/.ohos-sdk/linux"
  fi

  # ── hvigor ────────────────────────────────────────────────────────────────
  local cmdline_hvigor="/opt/deveco-sdk/cmdline-tools/hvigor"
  local fallback_hvigor="${HVIGOR_HOME:-$root/.ohos-tools/node_modules}"
  DEVECO_SDK_HOME="${DEVECO_SDK_HOME:-}"

  if [ -f "$cmdline_hvigor/hvigor/bin/hvigor.js" ]; then
    HVIGOR_JS="$cmdline_hvigor/hvigor/bin/hvigor.js"
    HVIGOR_SHIM_SRC="$cmdline_hvigor"
    DEVECO_SDK_HOME="${DEVECO_SDK_HOME:-/opt/deveco-sdk}"
    HVIGOR_HOME="$root/.tmp-work/hvigor-shim"
    mkdir -p "$HVIGOR_HOME/@ohos"
    ln -sfn "$cmdline_hvigor/hvigor" "$HVIGOR_HOME/@ohos/hvigor"
    ln -sfn "$cmdline_hvigor/hvigor-ohos-plugin" "$HVIGOR_HOME/@ohos/hvigor-ohos-plugin"
  elif [ -f "$fallback_hvigor/@ohos/hvigor/bin/hvigor.js" ]; then
    HVIGOR_HOME="$fallback_hvigor"
    HVIGOR_JS="$fallback_hvigor/@ohos/hvigor/bin/hvigor.js"
    HVIGOR_SHIM_SRC="$fallback_hvigor/@ohos"
  else
    HVIGOR_HOME=""
    HVIGOR_JS=""
    HVIGOR_SHIM_SRC=""
    if [ "$quiet" != "quiet" ]; then
      printf '缺少 hvigor：%s/hvigor/bin/hvigor.js 与 %s/@ohos/hvigor/bin/hvigor.js 都不存在\n' "$cmdline_hvigor" "$fallback_hvigor" >&2
    fi
    return 1
  fi
  # #333 shim 路线缺口（c6a 实测复现）：解析结果只落在 shell 变量，子进程（hvigor）看不到 →
  # reach/build 的 shim 路线必须手动 export DEVECO_SDK_HOME 才不假红 hvigorExitCode=255。
  # 只在非空时 export（空值 export 会撞 hvigor 00303217，2026-12-13 实测）。
  if [ -n "$DEVECO_SDK_HOME" ]; then
    export DEVECO_SDK_HOME
  fi

  # Flutter 前端（issue #511 B0）：flutter 工具链可用时在同一处导出 HOME / OHOS_SDK_HOME / HOS_SDK_HOME。
  # 为什么必须在这里：① hvigor 的 ohpm install 只认 HOME（OHPM_HOME 无效），而本机 $HOME/.ohpm 是 EROFS；
  # ② hvigor 内嵌的 flutter FlutterTask 需要 OHOS_SDK_HOME 指向合法 SDK 根（否则 flutter_tools 扫 /lost+found 崩）。
  # 工具链不在的机器上 flutter_resolve_toolchain 直接返回 1，本分支不做任何 export（行为与改动前一致）。
  if [ -f "$root/scripts/_flutter-toolchain.sh" ]; then
    # shellcheck source=scripts/_flutter-toolchain.sh
    REPO_ROOT="$root"
    # shellcheck disable=SC1091
    source "$root/scripts/_flutter-toolchain.sh"
    flutter_resolve_toolchain || true
  fi
  return 0
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  case "${1:-}" in
    --print)
      deveco_resolve_toolchain quiet || true
      printf 'SDK_HOME=%s\n' "$SDK_HOME"
      printf 'HVIGOR_HOME=%s\n' "$HVIGOR_HOME"
      printf 'HVIGOR_JS=%s\n' "$HVIGOR_JS"
      printf 'HVIGOR_SHIM_SRC=%s\n' "$HVIGOR_SHIM_SRC"
      printf 'DEVECO_SDK_HOME=%s\n' "$DEVECO_SDK_HOME"
      exit 0
      ;;
    *) printf '用法：bash %s --print（打印 SDK_HOME/HVIGOR_HOME/HVIGOR_JS/HVIGOR_SHIM_SRC/DEVECO_SDK_HOME）\n' "$0" >&2; exit 2 ;;
  esac
fi
