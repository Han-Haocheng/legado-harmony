#!/usr/bin/env bash
# Golden 生成器（jvm 版）：编译 Kotlin oracle -> 跑两次 -> 逐字节比较 -> 写 golden.json。
#
# 为什么不用 tools/arkts-port/cli/gen-golden.ts：它固定 kotlinc <src> -d <classes> / kotlin -cp ...，
# 没有 --classpath；本用例的 Kotlin 参考实现必须带 jsoup 1.16.2 / gson / commons-text / json-path，
# 默认 XML 解析器还要 kxml2（org.xmlpull.v1 实现）。本脚本复刻该工具的四条保证：
# 参数校验、编译、两次运行逐字节一致、一致才写 golden.json。
#
# 退出码：0 = 成功且两次一致；1 = 编译/运行失败；2 = 缺输入；3 = 输出不稳定
set -u -o pipefail

CASE="$(cd "$(dirname "$0")/.." && pwd)"
REPO="$(cd "$CASE/../.." && pwd)"
REF="$REPO/.refs/source-l1a/src/io/legado/app"
LIB="$REPO/.refs/source-l1a/lib"
# kxml2 2.3.0：Gradle 缓存里的 jar；也可用 KXML2_JAR 显式指定
KXML2_JAR="${KXML2_JAR:-$(ls /home/hanhaocheng/.gradle/caches/modules-2/files-2.1/net.sf.kxml/kxml2/2.3.0/*/kxml2-2.3.0.jar 2>/dev/null | head -1)}"
OUT="$CASE"
MAIN="MainKt"
CP="$LIB/jsoup-1.16.2.jar:$LIB/gson-2.14.0.jar:$LIB/commons-text-1.15.0.jar:$LIB/commons-lang3-3.18.0.jar:$LIB/json-path-3.0.0.jar:$LIB/json-smart-2.6.0.jar:$LIB/accessors-smart-2.6.0.jar:$LIB/asm-9.7.1.jar:$LIB/slf4j-api-2.0.17.jar:$KXML2_JAR"

if [ ! -f "$CASE/src/Main.kt" ]; then echo "gen-golden: 缺 harness $CASE/src/Main.kt" >&2; exit 2; fi
if [ ! -f "$CASE/fixtures/scenarios.json" ]; then echo "gen-golden: 缺 fixtures/scenarios.json" >&2; exit 2; fi
if [ ! -f "$KXML2_JAR" ]; then echo "gen-golden: 缺 kxml2 jar（设 KXML2_JAR 或确认 Gradle 缓存）" >&2; exit 2; fi
if [ ! -d "$REF/model/analyzeRule" ]; then echo "gen-golden: 缺参考实现 $REF（.refs/source-l1a 未入库）" >&2; exit 2; fi

rm -rf "$CASE/work/classes" "$OUT/golden.json"
mkdir -p "$CASE/work/classes" "$CASE/logs"

echo "[1/3] 编译 kotlinc"
kotlinc "$CASE/src" "$REF/model/analyzeRule" "$REF/utils/Utils.kt" "$REF/constant/AppPattern.kt" \
  -cp "$CP" -d "$CASE/work/classes" > "$CASE/logs/gen-golden-compile.log" 2>&1
if [ $? -ne 0 ]; then
  grep -E "error:" "$CASE/logs/gen-golden-compile.log" | head -20 >&2
  echo "gen-golden: 编译失败（日志 logs/gen-golden-compile.log）" >&2
  exit 1
fi

echo "[2/3] 运行两次"
kotlin -cp "$CASE/work/classes:$CP" "$MAIN" "$CASE/fixtures" > "$CASE/work/run1.json" 2> "$CASE/logs/run1.log"
R1=$?
kotlin -cp "$CASE/work/classes:$CP" "$MAIN" "$CASE/fixtures" > "$CASE/work/run2.json" 2> "$CASE/logs/run2.log"
R2=$?
if [ $R1 -ne 0 ] || [ $R2 -ne 0 ]; then
  echo "gen-golden: 运行失败 run1=$R1 run2=$R2（日志 logs/run1.log / logs/run2.log）" >&2
  exit 1
fi

echo "[3/3] 逐字节比较"
if ! cmp -s "$CASE/work/run1.json" "$CASE/work/run2.json"; then
  echo "gen-golden: 输出不稳定（两次运行不一致）" >&2
  exit 3
fi

cp "$CASE/work/run1.json" "$OUT/golden.json"
SIZE=$(wc -c < "$OUT/golden.json")
SHA=$(sha256sum "$OUT/golden.json" | cut -d' ' -f1)
PAGES=$(node -e "const a=require('$OUT/golden.json');console.log(a.reduce((n,s)=>n+s.pages.length,0))")
echo "golden: $SIZE B  sha256=$SHA  scenarios=$(node -e "console.log(require('$OUT/golden.json').length)")  pages=$PAGES"
