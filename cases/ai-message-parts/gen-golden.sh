#!/usr/bin/env bash
# ai-message-parts 的 golden 生成入口。
#
# 上游 AiMessageParts.kt 依赖真实 kotlinx.serialization（@Serializable / @SerialName / Json）。
# gen-golden 没有 --classpath（PIPELINE.md「已知工具限制」），因此按该条改用 PATH shim：
# prepare 阶段把 kotlinc / kotlin 两个 shim 与 deps.cp 生成到 out/case/<id>/bin，把本机 gradle
# 缓存里与上游同版本的 jar（kotlinx-serialization-json 1.11.0 + core 1.11.0 + androidx.annotation）
# 注入编译与运行期。golden 因此反映**真实库语义**，不是替身。
#
# 用法：cases/ai-message-parts/gen-golden.sh <refs>
set -euo pipefail

CASE_ID="ai-message-parts"
if [ "$#" -eq 0 ]; then
  echo "用法: gen-golden.sh <refs>" >&2
  exit 2
fi
REFS="$1"
# pwd -P：取物理路径再上溯仓根（独立仓后 cases/ 已是实体目录，保留 pwd -P 以兼容旧工作副本）
HERE="$(cd "$(dirname "$0")" && pwd -P)"
# 独立仓布局：case 目录是 <repo>/cases/<id>，仓根是 $HERE/../..；不再有 <parent>/harmony 那一层。
REPO_ROOT="$(cd "$HERE/../.." && pwd)"
OUT_ROOT="$REPO_ROOT"
CLOSURE="$REFS/b2/$CASE_ID/closure-min"
BIN="$OUT_ROOT/out/case/$CASE_ID/bin"

if [ ! -x "$BIN/kotlinc" ] || [ ! -f "$BIN/deps.cp" ]; then
  echo "$CASE_ID: 缺 PATH shim（$BIN）——先跑 prepare 阶段" >&2
  exit 2
fi
if [ ! -f "$CLOSURE/Main.kt" ]; then
  echo "$CASE_ID: 闭包缺 Main.kt（$CLOSURE）——先跑 prepare 阶段" >&2
  exit 2
fi

export PATH="$BIN:$PATH"
cd "$OUT_ROOT"
exec "${APK2HAP_BIN:-$HOME/.local/bin/apk2hap}" gen-golden --lang jvm \
  --src "$CLOSURE" \
  --main "$CLOSURE/Main.kt" \
  --out "out/case/$CASE_ID/golden" \
  --logs "out/case/$CASE_ID/logs" \
  --json
