#!/usr/bin/env bash
# batch1 扩展 golden 生成（106 场景）：kotlinc + commons-text classpath。
# 不能直接用 cli/gen-golden.ts --lang jvm：它不接收 -cp，而 unescapeHtml4Mapped 需要 commons-text。
# 这里复刻 gen-golden 的门禁：编译 → 跑两次 → 逐字节比较 → 一致才写 golden。
set -euo pipefail
CASE="$(cd "$(dirname "$0")/.." && pwd)"
cd "$CASE"
CP="$(bash tools/commons-classpath.sh)"

python3 tools/prepare-src-batch1.py
rm -rf out-batch1/classes
mkdir -p out-batch1/classes
kotlinc src-batch1 -cp "$CP" -d out-batch1/classes
RCP="out-batch1/classes:$CP"
kotlin -cp "$RCP" io.legado.app.utils.MainBatch1 > out-batch1/run1.json
kotlin -cp "$RCP" io.legado.app.utils.MainBatch1 > out-batch1/run2.json
if ! cmp -s out-batch1/run1.json out-batch1/run2.json; then
  echo "gen-golden-batch1: 两次 stdout 不一致（不稳定）" >&2
  exit 3
fi
cp out-batch1/run1.json out-batch1/golden.json
sha256sum out-batch1/run1.json out-batch1/run2.json out-batch1/golden.json
python3 -c "import json; d=json.load(open('out-batch1/golden.json')); print('scenarios:', len(d))"
