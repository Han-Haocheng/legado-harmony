#!/usr/bin/env bash
# report-pr-evidence.sh —— 把本机门禁的原始数字贴成 PR 证据评论（本仓合并前置之一）
#
# 为什么是「本机跑 + 评论」，而不是远程 CI：
#   GitHub 托管 runner 装不了 DevEco SDK / hvigor，l0/l2 与 apk2hap case（kotlinc + javac）都跑不起来。
#   远程只能跑 .github/workflows/pr-checks.yml 里的便宜检查（JSON/YAML/语法/case 完整性），
#   编译与门禁必须在本机跑，然后把原始行贴回 PR，供 reviewer 复算。
#
# 用法：
#   bash scripts/report-pr-evidence.sh --pr <N> [--tiers l0,l1] [--repo owner/name] [--dry-run] [--max-lines N]
#     --pr <N>        必填，PR 编号（不带 #）
#     --tiers         要跑的档位，逗号分隔，默认 l0；按给定顺序串行跑（l0|l1|l2|l3）
#     --repo          默认 Han-Haocheng/legado-harmony
#     --dry-run       只生成 Markdown 并打印头部，不调用 gh
#     --max-lines N   每个档位附带的原始输出尾巴行数，默认 10
# 退出码：0 = 全部档位绿（且非 dry-run 时评论已贴出）；1 = 有档位红；2 = 用法/前置错误
set -uo pipefail

REPO='Han-Haocheng/legado-harmony'
PR=''
TIERS='l0'
DRY_RUN=0
MAX_LINES=10

usage() {
  echo '用法：bash scripts/report-pr-evidence.sh --pr <N> [--tiers l0,l1] [--repo owner/name] [--dry-run] [--max-lines N]' >&2
}

while [ $# -gt 0 ]; do
  case "$1" in
    --pr) PR="${2:-}"; shift 2 ;;
    --pr=*) PR="${1#--pr=}"; shift ;;
    --tiers) TIERS="${2:-}"; shift 2 ;;
    --tiers=*) TIERS="${1#--tiers=}"; shift ;;
    --repo) REPO="${2:-}"; shift 2 ;;
    --repo=*) REPO="${1#--repo=}"; shift ;;
    --max-lines) MAX_LINES="${2:-}"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "未知参数：$1" >&2; usage; exit 2 ;;
  esac
done

case "$PR" in ''|*[!0-9]*) echo '缺少或非法的 --pr <N>' >&2; usage; exit 2 ;; esac
case "$TIERS" in ''|*[!l0-3,],[,]*|*,) echo "非法的 --tiers：$TIERS" >&2; exit 2 ;; esac
command -v gh >/dev/null 2>&1 || { echo '找不到 gh' >&2; exit 2; }
if [ "$DRY_RUN" = 1 ]; then :; else gh auth status >/dev/null 2>&1 || { echo 'gh 未登录（gh auth status 失败）' >&2; exit 2; }; fi

ROOT=$(git -C "$(dirname "$0")" rev-parse --show-toplevel 2>/dev/null) || { echo '不在 git 仓库内' >&2; exit 2; }
cd "$ROOT" || exit 2

export PATH="$HOME/.local/bin:$PATH"
export OHOS_BASE_SDK_HOME="${OHOS_BASE_SDK_HOME:-/opt/deveco-sdk/openharmony-sdk}"
export HVIGOR_HOME="${HVIGOR_HOME:-$ROOT/.ohos-tools/node_modules}"

REPORT_DIR="$ROOT/.tmp-work/reports"
mkdir -p "$REPORT_DIR"
OUT_MD="$REPORT_DIR/evidence-pr$PR.md"
SHA=$(git rev-parse --short HEAD)
BRANCH=$(git rev-parse --abbrev-ref HEAD)
TS=$(date -Iseconds)
NODE_V=$(node --version 2>/dev/null || echo n/a)
OS_V=$(uname -srm)

TIER_LIST=$(printf '%s' "$TIERS" | tr ',' ' ')

{
  echo "## 门禁证据（本机实测，自动生成 · PR #$PR）"
  echo ''
  echo "- 生成命令：\`bash scripts/report-pr-evidence.sh --pr $PR --tiers $TIERS\`"
  echo "- 提交 \`$SHA\`（分支 \`$BRANCH\`），时间 $TS"
  echo "- 主机：$OS_V / node $NODE_V"
  echo '- 为什么不是远程 CI：GitHub 托管 runner 装不了 DevEco SDK 与 hvigor，编译与门禁只能在本地跑；'
  echo '  远程 `pr-checks` 只覆盖 JSON/YAML/语法/case 完整性这类便宜检查。'
  echo ''
  echo '| 档位 | 命令 | 退出码 | 关键原始行 |'
  echo '|---|---|---|---|'
} > "$OUT_MD"

rc_all=0
for t in $TIER_LIST; do
  log="$REPORT_DIR/evidence-$t-pr$PR.log"
  echo "[evidence] 跑 bash scripts/test-tier.sh $t（日志 $log）" >&2
  bash scripts/test-tier.sh "$t" >"$log" 2>&1
  rc=$?
  [ "$rc" -eq 0 ] || { [ "$rc_all" -ne 0 ] || rc_all=$rc; }
  key=$(grep -aE '^\[(l|L)[0-3]\] (PASS|FAIL)|^\[(l0|l1|l2|l3|all)\] (OK|FAIL)' "$log" | tail -n 2 | paste -sd '/' - )
  [ -n "$key" ] || key=$(tail -n 1 "$log" | tr -d '\r')
  echo "| $t | \`bash scripts/test-tier.sh $t\` | $rc | \`$key\` |" >> "$OUT_MD"
done

if [ "$rc_all" -eq 0 ]; then VERDICT='全部档位 PASS'; else VERDICT="有档位 FAIL（退出码见上表）"; fi
{
  echo ''
  echo "**结果：$VERDICT**"
  echo ''
  echo '### 原始输出（尾部）'
  echo ''
} >> "$OUT_MD"
for t in $TIER_LIST; do
  log="$REPORT_DIR/evidence-$t-pr$PR.log"
  {
    echo "<details><summary>bash scripts/test-tier.sh $t（最后 $MAX_LINES 行，完整日志：$log）</summary>"
    echo ''
    echo '```'
    tail -n "$MAX_LINES" "$log" 2>/dev/null
    echo '```'
    echo '</details>'
    echo ''
  } >> "$OUT_MD"
done
{
  echo '> 合并前置：本评论存在 + reviewer 复算 accept。本仓没有服务端分支保护（见 CONTRIBUTING.md 第 7 节），'
  echo '> 所以 `main` 的只读性靠这条证据评论 + review 约定维持。'
} >> "$OUT_MD"

if [ "$DRY_RUN" = 1 ]; then
  echo "[evidence] --dry-run：Markdown 已写入 $OUT_MD（未调用 gh）" >&2
  sed -n '1,6p' "$OUT_MD"
  [ "$rc_all" -eq 0 ] && exit 0 || exit 1
fi

gh pr comment "$PR" -R "$REPO" --body-file "$OUT_MD" || { echo 'gh pr comment 失败' >&2; exit 2; }
echo "[evidence] 已贴到 PR #$PR（$REPO）；Markdown：$OUT_MD" >&2
curl_ok=$(gh pr view "$PR" -R "$REPO" --json comments --jq '.comments[-1].url' 2>/dev/null || true)
[ -n "$curl_ok" ] && echo "[evidence] 评论：$curl_ok" >&2
[ "$rc_all" -eq 0 ] && exit 0 || exit 1
