#!/usr/bin/env bash
# scripts/prepare-flutter-har.sh —— Flutter 前置：flutter build har 产出 flutter_module/.ohos，再交给 hvigor（issue #511 B0）。
#
# 环境与坑见 scripts/_flutter-toolchain.sh（唯一实现）；工具链 pin 见 FLUTTER.lock。
# 失败一律 fail-closed（exit 非 0），不静默降级。
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=scripts/_flutter-toolchain.sh
source "$REPO_ROOT/scripts/_flutter-toolchain.sh"

die() { echo "FAIL(prepare-flutter-har): $*" >&2; exit 1; }

MODULE_DIR="$REPO_ROOT/flutter_module"
[ -d "$MODULE_DIR" ] || die "找不到 flutter module 工程 $MODULE_DIR"
flutter_resolve_toolchain || die "找不到 flutter 工具链 $FLUTTER_BIN（先跑 PoC 工具链脚本或用 FLUTTER_OH_ROOT 指定）"

BUILD_MODE="${1:-debug}"
case "$BUILD_MODE" in
  debug|release) ;;
  *) die "未知构建模式：$BUILD_MODE（用法：prepare-flutter-har.sh [debug|release]）" ;;
esac

# 插件：不跑 npm install（devDependency @ohos/hvigor@5.2.2 在 npmjs 404，PoC 实证），改为软链工具链内源码目录
PLUGIN_SRC="$FLUTTER_OH_ROOT/flutter_flutter/packages/flutter_tools/hvigor"
[ -d "$PLUGIN_SRC" ] || die "flutter-hvigor-plugin 源码目录缺失：$PLUGIN_SRC"
mkdir -p "$REPO_ROOT/node_modules"
ln -sfn "$PLUGIN_SRC" "$REPO_ROOT/node_modules/flutter-hvigor-plugin"

( cd "$MODULE_DIR" && "$FLUTTER_BIN" build har --"$BUILD_MODE" ) || die "flutter build har --$BUILD_MODE 失败"

# ── 资产落位 (i) 的第二半：把 har 三件套落进仓内 libs/flutter/（稳定文件名）────
# 为什么要在仓内：仓根 oh-package.json5 的 overrides 是**静态**的（指向 libs/flutter/*.har），
# 这样没有 node_modules/flutter-hvigor-plugin 的调用方（例如 reachability-probe 的派生副本）
# 也能让 ohpm 解析出 @ohos/flutter_ohos；插件在场时仍由它覆盖同一批键（值等价）。
HAR_SRC="$MODULE_DIR/build/ohos/har/$BUILD_MODE"
HAR_DST="$REPO_ROOT/libs/flutter"
mkdir -p "$HAR_DST" || die "libs/flutter 不可创建"
cp -f "$HAR_SRC/flutter_embedding_$BUILD_MODE.har" "$HAR_DST/flutter_embedding.har" || die "flutter_embedding har 缺失（$HAR_SRC）"
cp -f "$HAR_SRC/arm64_v8a_$BUILD_MODE.har" "$HAR_DST/flutter_native_arm64_v8a.har" || die "arm64_v8a har 缺失"
cp -f "$HAR_SRC/flutter_module.har" "$HAR_DST/flutter_module.har" || die "flutter_module har 缺失"

HAR_OUT="$MODULE_DIR/build/ohos/har/$BUILD_MODE"
ASSETS="$MODULE_DIR/.ohos/flutter_module/src/main/resources/rawfile/flutter_assets"
echo "[prepare-flutter-har] har=$HAR_OUT assets_entries=$(find "$ASSETS" -type f 2>/dev/null | wc -l) kernel_blob=$(find "$ASSETS" -name kernel_blob.bin 2>/dev/null | wc -l)"
echo "[prepare-flutter-har] libs/flutter: $(ls -1 "$HAR_DST" 2>/dev/null | tr '\n' ' ')"
echo "[prepare-flutter-har] OK（mode=$BUILD_MODE）"
