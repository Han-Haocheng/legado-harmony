#!/usr/bin/env bash
# scripts/_flutter-toolchain.sh —— Flutter-OH 工具链环境唯一实现（issue #511 B0）。
#
# 与 scripts/_deveco-toolchain.sh 同形：只被 source，不单独执行。source 后可用：
#   flutter_resolve_toolchain   -> 0 = 可用（并已 export 全部环境）；1 = 工具链缺失（不 export 任何东西）
#   FLUTTER_BIN / FLUTTER_OH_ROOT / FLUTTER_HOME
#
# 三个已实证的坑（PoC 留档 docs/facts/flutter-poc-c-route.md）：
#   1. $HOME 只读（EROFS）-> HOME/PUB_CACHE 重定向到工具链目录（ohpm 也认这个 HOME）
#   2. OHOS_SDK_HOME 必须指向「数字版本目录 + toolchains」的合法 SDK 根，否则 flutter_tools 的
#      OhosSdk 会 whichAll('hdc') 扫到 /lost+found 直接崩；HOS_SDK_HOME 单独给 DevEco SDK
#   3. 不改 DEVECO_SDK_HOME（hvigor 侧要它；flutter 侧 HmosSdk 先看它，指向 /opt/deveco-sdk 同样合法）

FLUTTER_OH_ROOT="${FLUTTER_OH_ROOT:-$REPO_ROOT/.tmp-work/flutter-oh}"
FLUTTER_BIN="$FLUTTER_OH_ROOT/flutter_flutter/bin/flutter"
FLUTTER_HOME="$FLUTTER_OH_ROOT/home"
FLUTTER_FAKE_SDK="$FLUTTER_OH_ROOT/ohos-sdk-root"

flutter_resolve_toolchain() {
  [ -x "$FLUTTER_BIN" ] || return 1
  mkdir -p "$FLUTTER_HOME/.pub-cache" || return 1
  [ -w "$FLUTTER_HOME" ] || return 1
  if [ ! -d "$FLUTTER_FAKE_SDK/26/toolchains" ]; then
    mkdir -p "$FLUTTER_FAKE_SDK/26" || return 1
    for e in ets js native previewer toolchains; do
      [ -e "/opt/deveco-sdk/openharmony-sdk/26.0.0/$e" ] || return 1
      ln -sfn "/opt/deveco-sdk/openharmony-sdk/26.0.0/$e" "$FLUTTER_FAKE_SDK/26/$e" || return 1
    done
  fi
  export HOME="$FLUTTER_HOME"
  export PUB_CACHE="$FLUTTER_HOME/.pub-cache"
  export PUB_HOSTED_URL="${PUB_HOSTED_URL:-https://pub.flutter-io.cn}"
  export FLUTTER_STORAGE_BASE_URL="${FLUTTER_STORAGE_BASE_URL:-https://storage.flutter-io.cn}"
  export OHOS_SDK_HOME="$FLUTTER_FAKE_SDK"
  export HOS_SDK_HOME="${HOS_SDK_HOME:-/opt/deveco-sdk/HarmonySDK}"
  export PATH="$FLUTTER_OH_ROOT/flutter_flutter/bin:$PATH"
  return 0
}
