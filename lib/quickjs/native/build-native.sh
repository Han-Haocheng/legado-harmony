#!/usr/bin/env bash
# Build libquickjsbridge.so for HarmonyOS arm64 (pure C, no libc++ dependency).
#
# Inputs:
#   QJS_SRC  QuickJS source tree (default: the 2025-09-13 snapshot used by the J0/J1 probes)
#   SDK      OpenHarmony native SDK
# Output:
#   libs/arm64-v8a/libquickjsbridge.so   (packed into the HAP from the HAR libs dir)
#   libs/arm64-v8a/libquickjs.a          (static lib, kept for provenance / future CMake links)
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MODULE="$(cd "$HERE/.." && pwd)"
REPO="$(cd "$MODULE/../../.." && pwd)"

SDK="${SDK:-$REPO/.ohos-sdk/linux/26.0.0/native}"
QJS_SRC="${QJS_SRC:-$REPO/.refs/jsengine-case/work/quickjs-2025-09-13}"
CC="$SDK/llvm/bin/clang"
TARGET=aarch64-linux-ohos
# BRIDGE_HOST_PROBE=1 compiles the L3 host-callback probe (JS -> C -> napi_call_function
# -> ArkTS). Set BRIDGE_HOST_PROBE=0 for a production build without the probe exports.
BRIDGE_HOST_PROBE="${BRIDGE_HOST_PROBE:-1}"
CFLAGS="-target $TARGET --sysroot=$SDK/sysroot -D_GNU_SOURCE -DCONFIG_VERSION=\"2025-09-13\" -DBRIDGE_HOST_PROBE=$BRIDGE_HOST_PROBE -fPIC -O2"
OUT="$MODULE"
OBJ="$OUT/native/obj"

if [ ! -f "$QJS_SRC/quickjs.c" ]; then
  echo "QuickJS source not found at $QJS_SRC (set QJS_SRC=...)" >&2
  exit 1
fi
mkdir -p "$OBJ" "$OUT/libs/arm64-v8a"

echo "== compile quickjs =="
for f in quickjs libregexp libunicode cutils dtoa; do
  $CC $CFLAGS -I"$QJS_SRC" -c "$QJS_SRC/$f.c" -o "$OBJ/$f.o"
done
# Static lib stays in the object dir: only the .so belongs in libs/<abi> (that is what
# hvigor packs into the HAP). libquickjs.a is kept for provenance / future CMake links.
$SDK/llvm/bin/llvm-ar rcs "$OBJ/libquickjs.a" \
  "$OBJ/quickjs.o" "$OBJ/libregexp.o" "$OBJ/libunicode.o" "$OBJ/cutils.o" "$OBJ/dtoa.o"

echo "== compile bridge =="
$CC $CFLAGS -I"$QJS_SRC" -c "$HERE/bridge.c" -o "$OBJ/bridge.o"

echo "== link =="
$CC -target $TARGET --sysroot=$SDK/sysroot -shared -fPIC -O2 \
  -Wl,--no-undefined -Wl,-z,defs -Wl,-soname,libquickjsbridge.so \
  -o "$OUT/libs/arm64-v8a/libquickjsbridge.so" "$OBJ/bridge.o" "$OBJ/libquickjs.a" \
  -L"$SDK/sysroot/usr/lib/aarch64-linux-ohos" -lace_napi.z -lhilog_ndk.z

ls -l "$OUT/libs/arm64-v8a/libquickjsbridge.so" "$OBJ/libquickjs.a"
echo "== NEEDED =="
$SDK/llvm/bin/llvm-readelf -d "$OUT/libs/arm64-v8a/libquickjsbridge.so" | grep -E 'NEEDED|SONAME'
echo "== exports =="
$SDK/llvm/bin/llvm-nm -D --defined-only "$OUT/libs/arm64-v8a/libquickjsbridge.so" | grep -E 'RegisterModule' || true
