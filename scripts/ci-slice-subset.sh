#!/usr/bin/env bash
# ci-slice-subset.sh —— 在 PR 上跑「3 条代表切片」的门禁子集（fail-closed）。
#
# 为什么只跑 3 条：GitHub 托管 runner 没有 DevEco SDK / hvigor，l0/l2/l3 上不了云；
# 但 apk2hap case 的 jvm 链路（prepare → golden → replay → fidelity → adapt）只要
# JDK + kotlinc + Node，能在 ubuntu-latest 上跑。抽 3 条代表切片，把「等价性」便宜地放到 PR 上。
#
# 判据（任一条不成立 → 非零退出；SKIP 与 FAIL 同罪）：
#   1) gate 退出码 0
#   2) 报告 pass === true
#   3) counts.fail === 0 且 counts.skip === 0
#   4) counts.ran >= 1（缓存命中会 ran=0 却 pass:true，所以每次都 --no-cache 真跑）
#   5) case 记录里每个 step/stage 状态都是 PASS
#
# 用法：
#   bash scripts/ci-slice-subset.sh [--case <id>]... [--refs <dir>] [--report-dir <dir>]
# 退出码：0 = 全绿；1 = 有红或判据不成立；2 = 用法/环境错误

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_ROOT="$(cd "$HERE/.." && pwd)"
DEFAULT_CASES=(ai-chat-repository cache-download-repository book-source-repository)
CASES=()
REFS="$REPO_ROOT/refs"
REPORT_DIR="$REPO_ROOT/.tmp-work/reports/ci-slice"

while [ "$#" -gt 0 ]; do
  case "$1" in
    --case)       CASES+=("${2:?--case 需要 <id>}"); shift 2 ;;
    --refs)       REFS="${2:?--refs 需要 <dir>}"; shift 2 ;;
    --report-dir) REPORT_DIR="${2:?--report-dir 需要 <dir>}"; shift 2 ;;
    -h|--help)    sed -n '2,18p' "${BASH_SOURCE[0]}"; exit 0 ;;
    *)            echo "ci-slice-subset: 未知参数：$1" >&2; exit 2 ;;
  esac
done
[ "${#CASES[@]}" -eq 0 ] && CASES=("${DEFAULT_CASES[@]}")

# ---- apk2hap 解析：APK2HAP_BIN → $HOME/.local/bin → PATH ----
BIN=''
if [ -n "${APK2HAP_BIN:-}" ] && [ -x "${APK2HAP_BIN:-}" ]; then
  BIN="$APK2HAP_BIN"
elif [ -x "${HOME:-/nonexistent}/.local/bin/apk2hap" ]; then
  BIN="$HOME/.local/bin/apk2hap"
elif command -v apk2hap >/dev/null 2>&1; then
  BIN="$(command -v apk2hap)"
fi
[ -z "$BIN" ] && { echo "ci-slice-subset: 找不到 apk2hap（APK2HAP_BIN / HOME/.local/bin / PATH 都没有）" >&2; exit 2; }
# case.json 的 stage 用裸命令 apk2hap 起子进程（上游现象 #38），所以把它的目录塞进 PATH
export PATH="$(cd "$(dirname "$BIN")" && pwd):$PATH"

[ -d "$REFS" ] || { echo "ci-slice-subset: --refs 目录不存在：$REFS（refs 应随仓入库）" >&2; exit 2; }
mkdir -p "$REPORT_DIR" || exit 2

echo "apk2hap: $BIN ($("$BIN" --version 2>/dev/null | tail -1))"
echo "refs:    $REFS"
echo "cases:   ${CASES[*]}"

fails=0
for id in "${CASES[@]}"; do
  if [ ! -f "$REPO_ROOT/cases/$id/case.json" ]; then
    echo "::error::缺少 cases/$id/case.json"
    fails=$((fails+1))
    continue
  fi
  rep="$REPORT_DIR/$id.json"
  rm -f "$rep"
  node "$REPO_ROOT/scripts/gate-harmony-slice.mjs" --case "$id" --refs "$REFS" --no-cache --json \
    --report "$rep" >"$REPORT_DIR/$id.stdout.log" 2>"$REPORT_DIR/$id.stderr.log"
  rc=$?
  verdict=$(node "$REPO_ROOT/scripts/ci-slice-verdict.mjs" "$rep" 2>/dev/null || echo "NO_REPORT")
  if [ "$rc" -ne 0 ] || [ "${verdict#OK }" = "$verdict" ]; then
    fails=$((fails+1))
    echo "::error::SLICE $id rc=$rc $verdict"
    tail -3 "$REPORT_DIR/$id.stderr.log" 2>/dev/null | sed 's/^/    stderr: /'
  else
    echo "SLICE $id rc=$rc $verdict"
  fi
done

if [ "$fails" -ne 0 ]; then
  echo "ci-slice-subset: FAIL —— $fails/${#CASES[@]} 条不达标（报告：$REPORT_DIR）" >&2
  exit 1
fi
echo "ci-slice-subset: PASS —— ${#CASES[@]} 条全绿（等价口径，仅覆盖这几条，不代表全量）"
