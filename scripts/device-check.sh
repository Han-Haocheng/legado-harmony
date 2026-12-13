#!/usr/bin/env bash
# device-check.sh —— L3 真点检（issue #2：tier_l3 曾经 rc=0 假绿）
#
# 用法：bash scripts/device-check.sh <serial>
#   例：bash scripts/device-check.sh 127.0.0.1:5555
#   无参数时依次回退 HARMONY_DEVICE、127.0.0.1:5555。
#
# 环境变量（只用于换设备/变异测试，生产不需要设）：
#   BUNDLE   被测包名（默认 io.legato.kazusa）
#   ABILITY  入口 ability（默认 EntryAbility）
#   HAP      被测 HAP（默认 entry/build/default/outputs/default/entry-default-unsigned.hap）
#
# 双包命名（issue #194）：scripts/build.sh --source=main 保留旧名 entry-default-unsigned.hap
#   （本脚本与 l3-install.sh 的默认值不变），另在 out/ 复制一份
#   legado-<versionName>-main-<短sha>.hap 副本；要测带来源名的副本时用 HAP=out/legado-*.hap 覆盖。
#
# 五条断言（每条打印原始输出行；归并成 issue #2 要的三档结论）：
#   1 全新安装：uninstall（忽略失败）→ install -r；判据 rc=0 **且** 输出含
#     "install bundle successfully"。只看 rc 会漏掉现场实测过的坑：
#     code:9568332 install sign info inconsistent 时 hdc 仍然 exit 0。
#   2 能力启动：aa start 成功且 ps -ef | grep <bundle> 非空。   （1+2 = ① 安装启动）
#   3 首屏渲染：uitest dumpLayout 拿到布局，节点数 ≥40 且底栏命中 ≥3/5。 （② 首屏）
#   4 跑的是这次构建：HAP 的 module.json 版本 == 设备 bm dump 报的版本。
#   5 移植代码真被调用：hilog -r → 冷启动 → hilog -x 抓到移植代码打的标记行。（4+5 = ③ 关键路径）
#
# 末尾必打三档结论（① 安装启动 / ② 首屏渲染 / ③ 关键路径）与 NOT-VERIFIED 清单。
#
# 失败语义（fail-closed）：任一条 FAIL → rc=1；前置缺失（无 hdc/无 HAP/连不上）→ rc=2。
#   没有「|| true 式放行」：唯一的 || true 只用在取证文件拉取（file recv / 截图）失败不得中断判据的地方，
#   取证缺失会被对应断言判红，不构成放行；第 1 条里的 uninstall 失败是规范允许的（全新安装要先清旧包）。
set -o pipefail

HERE="$(cd "$(dirname "$0")" && pwd -P)"
REPO="$(cd "$HERE/.." && pwd -P)"
WORK="$REPO/.tmp-work/device-check"

SERIAL=""
if [ $# -gt 0 ]; then SERIAL="$1"; fi
if [ -z "$SERIAL" ] && [ -n "$HARMONY_DEVICE" ]; then SERIAL="$HARMONY_DEVICE"; fi
if [ -z "$SERIAL" ]; then SERIAL="127.0.0.1:5555"; fi

BUNDLE_IN="$BUNDLE"
BUNDLE="io.legato.kazusa"
if [ -n "$BUNDLE_IN" ]; then BUNDLE="$BUNDLE_IN"; fi

ABILITY_IN="$ABILITY"
ABILITY="EntryAbility"
if [ -n "$ABILITY_IN" ]; then ABILITY="$ABILITY_IN"; fi

HAP_IN="$HAP"
HAP="$REPO/entry/build/default/outputs/default/entry-default-unsigned.hap"
if [ -n "$HAP_IN" ]; then HAP="$HAP_IN"; fi

HDC="hdc"
# 移植代码在冷启动链路上打的标记行（entry/src/main/ets/data/AppDatabase.ets:123）
MARKER="AppDatabase init success, version="
MARKER_EXTRA="AppModule initialized"

FAILED=0
# 三档结论（issue #2 验收口径）：① 安装启动 = 断言 1+2，② 首屏 = 断言 3，③ 关键路径 = 断言 4+5。
# 每档收口处记一次 FAILED 计数，末段按增量判绿，避免把上一档的红算到下一档头上。
F_INSTALL=-1
F_FIRST=-1
F_KEY=-1
bucket() { [ "$1" = "0" ] && printf 'PASS' || printf 'FAIL'; }
pass() { printf '  PASS  %-10s %s\n' "$1" "$2"; }
# FAILED 是计数（不是 0/1 标志）：收口要看总数判红，三档结论要看每档增量判绿，标志会把增量压成 0。
fail() { printf '  FAIL  %-10s %s\n' "$1" "$2"; FAILED=$((FAILED + 1)); }
raw()  { printf '    | %s\n' "$1"; }

echo "== L3 设备点检（device-check.sh）=="
echo "  serial=$SERIAL bundle=$BUNDLE ability=$ABILITY"
echo "  hap=$HAP"

# ---- 前置 -------------------------------------------------------------------
echo "-- 前置"
if ! command -v "$HDC" >/dev/null 2>&1; then
  echo "[device-check] 失败：找不到 hdc（PATH 里没有，需先 source 工具链环境）" >&2
  echo "NOT-VERIFIED: 全部五级断言（连设备都做不到）"
  exit 2
fi
if [ ! -f "$HAP" ]; then
  echo "[device-check] 失败：HAP 不存在：$HAP" >&2
  echo "[device-check] 先跑 bash scripts/test-tier.sh l0 出包（l0 产出 entry-default-unsigned.hap）" >&2
  echo "[device-check] 或设 HAP=<已有产物路径> 指到别处构建好的 entry-default-unsigned.hap" >&2
  echo "NOT-VERIFIED: 五级断言全部（无被测产物）"
  exit 2
fi
mkdir -p "$WORK"
pass preflight "hdc=$(command -v "$HDC") hap=$(stat -c%s "$HAP") B"

# ---- 连接 -------------------------------------------------------------------
TARGETS="$(timeout 20 "$HDC" tconn "$SERIAL" 2>&1 || true)"
TARGETS="$TARGETS
$(timeout 20 "$HDC" list targets 2>/dev/null || true)"
if ! printf '%s' "$TARGETS" | grep -qF "$SERIAL"; then
  echo "[device-check] 失败：连不上 $SERIAL" >&2
  echo "[device-check] hdc 输出：" >&2
  printf '%s\n' "$TARGETS" | sed 's/^/    | /' | head -6 >&2
  echo "NOT-VERIFIED: 五级断言全部（设备不可达）"
  exit 2
fi
pass connect "targets 含 $SERIAL"

# ---- 断言 1：安装 ------------------------------------------------------------
# KEEP_DATA=1 时走 install -r 覆盖安装，不清库（点检要保留既有书库/章表时必须用它，
# 否则 uninstall 会把 books/chapters 一起清空，后续断言全部变成「缺书目、不可执行」）。
if [ "${KEEP_DATA:-0}" = "1" ]; then
  echo "-- [1/5] 覆盖安装（KEEP_DATA=1，跳过 uninstall）"
  UN_RC=0
  printf '%s\n' "skipped by KEEP_DATA=1" > "$WORK/uninstall.log"
  raw "uninstall 已跳过（KEEP_DATA=1）"
else
  echo "-- [1/5] 全新安装（KEEP_DATA 未设，先 uninstall 清库）"
  UN_OUT="$(timeout 120 "$HDC" -t "$SERIAL" uninstall "$BUNDLE" 2>&1)"
  UN_RC=$?
  UN_OUT="$(printf '%s' "$UN_OUT" | tr -d '\r')"
  printf '%s\n' "$UN_OUT" > "$WORK/uninstall.log"
  raw "uninstall rc=$UN_RC：$(printf '%s\n' "$UN_OUT" | grep -aE 'successfully|error|fail' | tail -1)"
fi

IN_OUT="$(timeout 300 "$HDC" -t "$SERIAL" install -r "$HAP" 2>&1)"
IN_RC=$?
IN_OUT="$(printf '%s' "$IN_OUT" | tr -d '\r')"
printf '%s\n' "$IN_OUT" > "$WORK/install.log"
raw "install rc=$IN_RC：$(printf '%s\n' "$IN_OUT" | grep -aE 'install bundle successfully|error|fail' | tail -1)"
if [ "$IN_RC" = "0" ] && printf '%s' "$IN_OUT" | grep -qF 'install bundle successfully'; then
  pass install "rc=0 且文本含 install bundle successfully"
else
  fail install "rc=$IN_RC 且未见 install bundle successfully（log=$WORK/install.log）"
fi

# ---- 断言 2：能力启动 -------------------------------------------------------
echo "-- [2/5] 能力启动"
timeout 60 "$HDC" -t "$SERIAL" shell aa force-stop "$BUNDLE" >/dev/null 2>&1
AA_OUT="$(timeout 60 "$HDC" -t "$SERIAL" shell aa start -a "$ABILITY" -b "$BUNDLE" 2>&1)"
AA_RC=$?
AA_OUT="$(printf '%s' "$AA_OUT" | tr -d '\r')"
printf '%s\n' "$AA_OUT" > "$WORK/aa-start.log"
raw "aa start rc=$AA_RC：$(printf '%s\n' "$AA_OUT" | tail -1)"
sleep 5
PS_OUT="$(timeout 30 "$HDC" -t "$SERIAL" shell "ps -ef | grep $BUNDLE | grep -v grep" 2>&1)"
PS_RC=$?
PS_OUT="$(printf '%s' "$PS_OUT" | tr -d '\r')"
printf '%s\n' "$PS_OUT" > "$WORK/ps.log"
PS_ONE="$(printf '%s\n' "$PS_OUT" | grep -F "$BUNDLE" | head -1)"
if printf '%s' "$AA_OUT" | grep -qF 'start ability successfully' && [ -n "$PS_ONE" ]; then
  raw "ps -ef：$PS_ONE"
  pass start "aa start 成功且进程在（ps rc=$PS_RC）"
else
  raw "ps -ef 命中数=$(printf '%s\n' "$PS_OUT" | grep -cF "$BUNDLE")"
  fail start "aa start 文本或进程校验失败（log=$WORK/aa-start.log,$WORK/ps.log）"
fi
F_INSTALL="$FAILED"

# ---- 断言 3：首屏渲染 -------------------------------------------------------
# 判据：uitest dumpLayout 拿到布局文件，节点数（"type" 计数）≥40 且底栏命中 ≥3/5。
# 只判「有没有画出界面骨架」，不判具体文案逐字对（那是视图侧 PORTING.md 的点检项）。
echo "-- [3/5] 首屏渲染（uitest dumpLayout）"
# 采集抖动（首帧未出 / 落盘慢 / recv 空文件）只重采，判据不放宽：节点数 ≥40 且底栏命中 ≥3/5，最多采 3 次。
LAYOUT="$WORK/layout.json"
NODES=""
TAB_HITS=""
TAB_N="0"
DUMP_RC=""
DUMP_OUT=""
ATTEMPT=0
while [ "$ATTEMPT" -lt 3 ]; do
  ATTEMPT=$((ATTEMPT + 1))
  DUMP_OUT="$(timeout 120 "$HDC" -t "$SERIAL" shell uitest dumpLayout 2>&1)"
  DUMP_RC=$?
  DUMP_OUT="$(printf '%s' "$DUMP_OUT" | tr -d '\r')"
  printf '%s\n' "$DUMP_OUT" > "$WORK/dump-layout.log"
  DUMP_PATH="$(printf '%s\n' "$DUMP_OUT" | sed -n 's/.*saved to: *//p' | tail -1)"
  rm -f "$LAYOUT"
  if [ -n "$DUMP_PATH" ]; then
    timeout 120 "$HDC" -t "$SERIAL" file recv "$DUMP_PATH" "$LAYOUT" > "$WORK/dump-recv.log" 2>&1 || true
  fi
  NODES=""
  if [ -f "$LAYOUT" ]; then
    NODES="$(python3 -c 'import sys;print(open(sys.argv[1],encoding="utf-8",errors="replace").read().count(chr(34)+"type"+chr(34)))' "$LAYOUT" 2>/dev/null)"
  fi
  TAB_HITS=""
  for kw in 首页 书架 发现 订阅 我的; do
    if [ -f "$LAYOUT" ] && grep -qF "$kw" "$LAYOUT"; then TAB_HITS="$TAB_HITS $kw"; fi
  done
  TAB_N="$(printf '%s' "$TAB_HITS" | wc -w | tr -d ' ')"
  if [ -n "$NODES" ] && [ "$NODES" -ge 40 ] && [ "$TAB_N" -ge 3 ]; then break; fi
  sleep 2
done
raw "dumpLayout rc=$DUMP_RC（采集 $ATTEMPT 次）：$(printf '%s\n' "$DUMP_OUT" | tail -1)"
raw "布局节点数（type 计数）=[$NODES]，底栏命中 $TAB_N/5：${TAB_HITS:-（无）}"
if [ -n "$NODES" ] && [ "$NODES" -ge 40 ] && [ "$TAB_N" -ge 3 ]; then
  pass firstscreen "dumpLayout $NODES 节点，底栏命中 $TAB_N/5（${TAB_HITS# }）"
else
  fail firstscreen "节点数=[$NODES]（判据 ≥40）、底栏命中 $TAB_N/5（判据 ≥3），采 $ATTEMPT 次（log=$WORK/dump-layout.log）"
fi
# 截图只作证据、不作断言：首屏判据以 dumpLayout 为准，取不到截图不影响判定，但必须明说。
SNAP="$(timeout 90 "$HDC" -t "$SERIAL" shell snapshot_display -f /data/local/tmp/l3-screen.jpeg 2>&1 | tr -d '\r' | tail -1)"
timeout 120 "$HDC" -t "$SERIAL" file recv /data/local/tmp/l3-screen.jpeg "$WORK/screen.jpeg" >/dev/null 2>&1 || true
if [ -f "$WORK/screen.jpeg" ]; then
  raw "截图证据：$WORK/screen.jpeg（$(file -b "$WORK/screen.jpeg" 2>/dev/null | cut -c1-60)）"
else
  raw "截图证据：未取到（snapshot_display: $(printf '%s' "$SNAP" | cut -c1-70)）；首屏判据仍以 dumpLayout 为准"
fi
F_FIRST="$FAILED"

# ---- 断言 4：跑的是这次构建 --------------------------------------------------
echo "-- [4/5] 版本一致（HAP vs 设备 bm dump）"
HAP_JSON="$(unzip -p "$HAP" module.json 2>/dev/null)"
HAP_VER="$(printf '%s' "$HAP_JSON" | python3 -c 'import json,sys
try:
    a = json.load(sys.stdin)["app"]
    print(str(a.get("versionName")) + "/" + str(a.get("versionCode")))
except Exception:
    print("")' 2>/dev/null)"
BM_OUT="$(timeout 60 "$HDC" -t "$SERIAL" shell bm dump -n "$BUNDLE" 2>&1)"
printf '%s\n' "$BM_OUT" > "$WORK/bm-dump.json"
DEV_VER="$(printf '%s' "$BM_OUT" | python3 -c 'import json,sys
raw = sys.stdin.read()
i = raw.find("{")
try:
    o = json.loads(raw[i:])
    print(str(o.get("versionName")) + "/" + str(o.get("versionCode")))
except Exception:
    print("")' 2>/dev/null)"
raw "hap 版本：$HAP_VER"
raw "设备版本：$DEV_VER"
if [ -n "$HAP_VER" ] && [ "$HAP_VER" = "$DEV_VER" ]; then
  pass version "HAP 与设备一致：$HAP_VER"
else
  fail version "不一致：hap=[$HAP_VER] device=[$DEV_VER]（设备跑的不是这次产物）"
fi

# ---- 断言 5：移植代码真被调用 ------------------------------------------------
echo "-- [5/5] 移植代码被执行（hilog 标记）"
timeout 30 "$HDC" -t "$SERIAL" shell hilog -r >/dev/null 2>&1
timeout 60 "$HDC" -t "$SERIAL" shell aa force-stop "$BUNDLE" >/dev/null 2>&1
TRIG_OUT="$(timeout 60 "$HDC" -t "$SERIAL" shell aa start -a "$ABILITY" -b "$BUNDLE" 2>&1)"
TRIG_OUT="$(printf '%s' "$TRIG_OUT" | tr -d '\r')"
raw "触发方式：aa force-stop + aa start（冷启动必经 AppDatabase/AppModule/AppConfigBootstrap 移植链路）"
HL_LOG="$WORK/hilog.txt"
HIT=""
TRIES=0
while [ $TRIES -lt 12 ]; do
  TRIES=$((TRIES + 1))
  sleep 2
  timeout 60 "$HDC" -t "$SERIAL" shell hilog -x > "$HL_LOG" 2>&1
  HIT="$(grep -aF "$MARKER" "$HL_LOG" | head -1)"
  if [ -n "$HIT" ]; then break; fi
done
HL_LINES="$(wc -l < "$HL_LOG" | tr -d ' ')"
EXTRA_HIT="$(grep -aF "$MARKER_EXTRA" "$HL_LOG" | head -1)"
if [ -n "$HIT" ]; then
  raw "hilog 命中：$(printf '%s' "$HIT" | tr -s ' ' | cut -c1-150)"
  if [ -n "$EXTRA_HIT" ]; then raw "附带命中：$(printf '%s' "$EXTRA_HIT" | cut -c18-140)"; fi
  pass ported-log "抓到移植代码标记（等 $((TRIES * 2)) s，hilog $HL_LINES 行）"
else
  raw "未抓到标记，Legado 行尾样本：$(grep -aiF 'Legado' "$HL_LOG" | tail -1 | cut -c1-130)"
  fail ported-log "已做 aa start、等 $((TRIES * 2)) s、hilog 覆盖 $HL_LINES 行仍无标记（log=$HL_LOG）"
fi
F_KEY="$FAILED"

# ---- 收口 -------------------------------------------------------------------
# 三档结论（issue #2 验收）：按每档边界上的 FAILED 增量判绿，互不掩盖。
echo "-- 三档结论"
echo "  ① 安装启动（断言 1–2）：$(bucket "$F_INSTALL")"
echo "  ② 首屏渲染（断言 3）  ：$(bucket "$((F_FIRST - F_INSTALL))")"
echo "  ③ 关键路径（断言 4–5）：$(bucket "$((F_KEY - F_FIRST))")"
echo "-- 未验证项"
echo "NOT-VERIFIED: EPUB 导入后的阅读链路（打开书籍/加载正文）"
echo "NOT-VERIFIED: 章节落库（chapters 表行数，已知仍为 0）"
echo "NOT-VERIFIED: 翻页与正文渲染"
echo "NOT-VERIFIED: 真机（本脚本只覆盖 OpenHarmony 模拟器；unsigned 包仅调试设备可装）"

if [ "$FAILED" != "0" ]; then
  echo "[device-check] FAIL（5 条断言至少 1 条红；证据在 $WORK）" >&2
  exit 1
fi
echo "[device-check] PASS 5/5（① 安装启动 ② 首屏渲染 ③ 关键路径 全绿）"
exit 0
