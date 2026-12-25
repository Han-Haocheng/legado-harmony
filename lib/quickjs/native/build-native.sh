#!/usr/bin/env bash
# Build libquickjsbridge.so for HarmonyOS (pure C, no libc++ dependency).
#
# ABIS: space-separated list, default "arm64-v8a x86_64" (issue #542: the emulator is
# x86_64 and a single-ABI HAP left every @js: source unevaluable there).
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
ABIS="${ABIS:-arm64-v8a x86_64}"
CC="$SDK/llvm/bin/clang"
# BRIDGE_HOST_PROBE=1 compiles the L3 host-callback probe (JS -> C -> napi_call_function
# -> ArkTS). Set BRIDGE_HOST_PROBE=0 for a production build without the probe exports.
BRIDGE_HOST_PROBE="${BRIDGE_HOST_PROBE:-1}"
CFLAGS="--sysroot=$SDK/sysroot -D_GNU_SOURCE -DCONFIG_VERSION=\"2025-09-13\" -DBRIDGE_HOST_PROBE=$BRIDGE_HOST_PROBE -fPIC -O2"
OUT="$MODULE"

if [ ! -f "$QJS_SRC/quickjs.c" ]; then
  echo "QuickJS source not found at $QJS_SRC (set QJS_SRC=...)" >&2
  exit 1
fi
set -e
for ABI in $ABIS; do
  case "$ABI" in
    arm64-v8a) TARGET=aarch64-linux-ohos ;;
    x86_64)    TARGET=x86_64-linux-ohos ;;
    *) echo "unknown ABI: $ABI (supported: arm64-v8a x86_64)" >&2; exit 2 ;;
  esac
  SYS_LIB="$SDK/sysroot/usr/lib/$TARGET"
  if [ ! -f "$SYS_LIB/libace_napi.z.so" ]; then
    echo "sysroot misses $TARGET runtime libs: $SYS_LIB" >&2
    exit 2
  fi
  OBJ="$OUT/native/obj/$ABI"
  mkdir -p "$OBJ" "$OUT/libs/$ABI"

  echo "== compile quickjs [$ABI] =="
  for f in quickjs libregexp libunicode cutils dtoa; do
    $CC -target $TARGET $CFLAGS -I"$QJS_SRC" -c "$QJS_SRC/$f.c" -o "$OBJ/$f.o"
  done
  # Static lib stays in the object dir: only the .so belongs in libs/<abi> (that is what
  # hvigor packs into the HAP). libquickjs.a is kept for provenance / future CMake links.
  $SDK/llvm/bin/llvm-ar rcs "$OBJ/libquickjs.a" \
    "$OBJ/quickjs.o" "$OBJ/libregexp.o" "$OBJ/libunicode.o" "$OBJ/cutils.o" "$OBJ/dtoa.o"

  echo "== compile bridge [$ABI] =="
  $CC -target $TARGET $CFLAGS -I"$QJS_SRC" -c "$HERE/bridge.c" -o "$OBJ/bridge.o"

  echo "== link [$ABI] =="
  $CC -target $TARGET --sysroot=$SDK/sysroot -shared -fPIC -O2 \
    -Wl,--no-undefined -Wl,-z,defs -Wl,-soname,libquickjsbridge.so \
    -o "$OUT/libs/$ABI/libquickjsbridge.so" "$OBJ/bridge.o" "$OBJ/libquickjs.a" \
    -L"$SYS_LIB" -lace_napi.z -lhilog_ndk.z

  ls -l "$OUT/libs/$ABI/libquickjsbridge.so" "$OBJ/libquickjs.a"
  echo "== NEEDED [$ABI] =="
  $SDK/llvm/bin/llvm-readelf -d "$OUT/libs/$ABI/libquickjsbridge.so" | grep -E 'NEEDED|SONAME'
  echo "== exports [$ABI] =="
  $SDK/llvm/bin/llvm-nm -D --defined-only "$OUT/libs/$ABI/libquickjsbridge.so" | grep -E 'RegisterModule' || true
done
