#!/usr/bin/env bash
# batch1 重放 + 保真门禁 + ArkTS 机械适配 + ETS 重放。
# 15 场景 golden 是评估阶段产物；106 场景是 batch1 扩展 golden（含 formatKeepImg / unescape / TextProjection）。
set -euo pipefail
CASE="$(cd "$(dirname "$0")/.." && pwd)"
PORT="${ARKTS_PORT:-/mnt/d/Project/arkts-port}"
cd "$CASE"

echo "== 15 场景（原始 golden，逐字节）=="
node replay.ts out-golden/golden.json actual.json
cmp out-golden/golden.json actual.json
node tools/normalize-fidelity.mjs
node "$PORT/cli/verify-fidelity.ts" --golden out-golden/golden-pages.json --actual actual-pages.json | tee fidelity-report.txt

echo "== 106 场景（扩展 golden：text + projection）=="
node replay-batch1.ts out-batch1/golden.json actual-batch1.json
node "$PORT/cli/verify-fidelity.ts" --golden out-batch1/golden.json --actual actual-batch1.json --field text
node "$PORT/cli/verify-fidelity.ts" --golden out-batch1/golden.json --actual actual-batch1.json --field projection

echo "== ArkTS 机械适配 + ETS 重放 =="
rm -rf ets ets-parity
node "$PORT/cli/adapt-arkts.ts" --src ts --out ets --ets --report adapt-report.json --json > adapt-report.stdout
python3 - <<'PY'
import json
d = json.load(open("adapt-report.json", encoding="utf-8"))
assert d["summary"]["residuals"] == 0, d["summary"]
print("adapt-arkts:", d["summary"])
PY
mkdir ets-parity
for f in ets/*.ets; do
  b="$(basename "$f" .ets)"
  sed -E 's/from "\.\/([A-Za-z0-9_]+)"/from ".\/\1.ts"/g' "$f" > "ets-parity/$b.ts"
done
sed 's|"\./ts/|"./ets-parity/|g' replay-batch1.ts > replay-batch1-ets.ts
node replay-batch1-ets.ts out-batch1/golden.json actual-batch1-ets.json
node "$PORT/cli/verify-fidelity.ts" --golden out-batch1/golden.json --actual actual-batch1-ets.json --field text
node "$PORT/cli/verify-fidelity.ts" --golden out-batch1/golden.json --actual actual-batch1-ets.json --field projection
echo "ALL PASS"
