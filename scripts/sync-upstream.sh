#!/usr/bin/env bash
# sync-upstream.sh —— 上游 Android 仓的 pin / 同步入口（独立仓口径，2026-11-29）
#
# 2026-11-29 起本仓（legado-harmony）是鸿蒙**独立仓**：上游 Android 源码是外部依赖，
# 不再 merge 进本仓，也不再假设「鸿蒙代码在 harmony/ 子树里」。
#   - pin 落在 UPSTREAM.lock（repo / commit / localPath）
#   - 上游改了哪些文件用 scripts/upstream-changed.sh 看（可直接喂给 gate-harmony-slice --files）
#   - 上游根：APK2HAP_UPSTREAM_ROOT > UPSTREAM.lock localPath > /mnt/d/Project/legado-with-MD3
#
# 用法：
#   bash scripts/sync-upstream.sh                 # 报告：上游根、pin 的 commit、落后多少提交、改了多少文件
#   bash scripts/sync-upstream.sh --fetch         # 先在上游工作副本里 git fetch --all（不动本仓）
#   bash scripts/sync-upstream.sh --commits       # 额外列出上游 commit 摘要（最多 40 条）
#   bash scripts/sync-upstream.sh --changed       # 额外打印上游改动文件清单
#   bash scripts/sync-upstream.sh --pin <sha>     # 校验 <sha> 在上游仓里存在，并打印新的 commit 行
#   bash scripts/sync-upstream.sh --pin <sha> --write   # 真的把 UPSTREAM.lock 的 commit 改成 <sha>
#
# 本脚本不碰本仓 git 历史：不做 merge / rebase / checkout / commit；只有 --write 会改 UPSTREAM.lock 一行。
# 退出码：0 正常；2 前置不满足（lock 缺字段 / 上游根不存在 / pin 的 commit 不在上游仓）。
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_ROOT="$(cd "$HERE/.." && pwd)"
LOCK="$REPO_ROOT/UPSTREAM.lock"
DEFAULT_UPSTREAM_ROOT="/mnt/d/Project/legado-with-MD3"
DO_FETCH=0
SHOW_COMMITS=0
SHOW_CHANGED=0
PIN=""
WRITE=0

while [ "$#" -gt 0 ]; do
  case "$1" in
    --fetch) DO_FETCH=1; shift ;;
    --commits) SHOW_COMMITS=1; shift ;;
    --changed) SHOW_CHANGED=1; shift ;;
    --pin) PIN="${2:-}"; shift 2 || shift ;;
    --write) WRITE=1; shift ;;
    -h|--help) sed -n '2,20p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "sync-upstream: 未知参数 $1" >&2; exit 2 ;;
  esac
done

die() { echo "sync-upstream: $*" >&2; exit 2; }

[ -f "$LOCK" ] || die "UPSTREAM.lock 不存在：$LOCK"
lock_value() { sed -n "s/^[[:space:]]*$1[[:space:]]*:[[:space:]]*//p" "$LOCK" | head -1 | sed 's/[[:space:]]*$//'; }

REPO_URL="$(lock_value repo)"
COMMIT="$(lock_value commit)"
LOCK_LOCAL="$(lock_value localPath)"
[ -n "$REPO_URL" ] || die "UPSTREAM.lock 缺 repo 字段：$LOCK"
[ -n "$COMMIT" ] || die "UPSTREAM.lock 缺 commit 字段：$LOCK"

UPSTREAM_ROOT=""
if [ -n "${APK2HAP_UPSTREAM_ROOT:-}" ]; then
  UPSTREAM_ROOT="$APK2HAP_UPSTREAM_ROOT"
elif [ -n "$LOCK_LOCAL" ] && [ -d "$LOCK_LOCAL" ]; then
  UPSTREAM_ROOT="$LOCK_LOCAL"
else
  UPSTREAM_ROOT="$DEFAULT_UPSTREAM_ROOT"
fi
[ -d "$UPSTREAM_ROOT/.git" ] || die "上游工作副本不存在或不是 git 仓：$UPSTREAM_ROOT（设 APK2HAP_UPSTREAM_ROOT=<上游仓路径>）"

echo "== 上游仓 =="
echo "  repo        : $REPO_URL"
echo "  工作副本    : $UPSTREAM_ROOT"
echo "  pin commit  : $COMMIT"

if [ -n "$PIN" ]; then
  git -C "$UPSTREAM_ROOT" rev-parse --verify --quiet "$PIN^{commit}" >/dev/null \
    || die "上游仓里找不到 $PIN（先在该仓 git fetch）"
  echo
  echo "== 重新 pin =="
  echo "  new commit  : $(git -C "$UPSTREAM_ROOT" rev-parse "$PIN")"
  if [ "$WRITE" = "1" ]; then
    sed -i "s|^commit:.*|commit: $(git -C "$UPSTREAM_ROOT" rev-parse "$PIN")|" "$LOCK"
    sed -i "s|^syncedAt:.*|syncedAt: $(date +%Y-%m-%d)|" "$LOCK"
    echo "  已写回 $LOCK（commit + syncedAt）"
  else
    echo "  未写回（加 --write 才落盘）；要手改的行："
    echo "    commit: $(git -C "$UPSTREAM_ROOT" rev-parse "$PIN")"
  fi
fi

if [ "$DO_FETCH" = "1" ]; then
  echo
  echo "== 在上游工作副本里 fetch --all =="
  git -C "$UPSTREAM_ROOT" fetch --all --prune || die "上游 fetch 失败（不影响本仓）"
fi

git -C "$UPSTREAM_ROOT" rev-parse --verify --quiet "$COMMIT^{commit}" >/dev/null \
  || die "上游仓里找不到 pin 的 commit：$COMMIT（先 --fetch，或 --pin <新 sha> --write）"

BEHIND="$(git -C "$UPSTREAM_ROOT" rev-list --count "$COMMIT..HEAD" 2>/dev/null || echo 0)"
FILES="$(git -C "$UPSTREAM_ROOT" diff --name-only "$COMMIT" -- . 2>/dev/null | grep -v '^harmony/' | grep -v '^$' || true)"
FILE_COUNT="$(printf '%s\n' "$FILES" | grep -c . || true)"
DIRTY="$(git -C "$UPSTREAM_ROOT" status --porcelain 2>/dev/null | wc -l | tr -d ' ')"

echo
echo "== 相对 pin 的漂移 =="
echo "  上游提交   : $BEHIND 个（$COMMIT..HEAD）"
echo "  改动文件   : $FILE_COUNT 个（已排除上游的 harmony/ 子树——它已抽成本仓）"
echo "  工作区条目 : $DIRTY 个（上游未提交改动）"

if [ "$SHOW_COMMITS" = "1" ] && [ "$BEHIND" -gt 0 ]; then
  echo
  echo "== 上游新增提交（最多 40 条）=="
  git -C "$UPSTREAM_ROOT" log --oneline "$COMMIT..HEAD" | head -40
fi

if [ "$SHOW_CHANGED" = "1" ] && [ "$FILE_COUNT" -gt 0 ]; then
  echo
  echo "== 上游改动文件清单（可直接喂 gate-harmony-slice --files）=="
  printf '%s\n' "$FILES"
fi

echo
echo "下一步：上游改动影响哪些切片 → bash scripts/upstream-changed.sh --json"
echo "        产物喂门禁        → node scripts/gate-harmony-slice.mjs --changed --files \"<逗号分隔清单>\""
echo "        重新 pin          → bash scripts/sync-upstream.sh --pin <sha> --write（然后由 Lead 提交 UPSTREAM.lock）"
exit 0
