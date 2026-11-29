#!/usr/bin/env bash
# upstream-changed.sh —— 产出「上游 Android 仓相对 UPSTREAM.lock 的改动文件清单」
#
# 为什么需要它：本仓是鸿蒙独立仓，上游 Android 源码是外部依赖。上游改了哪些文件，
# 本仓的 git 历史里看不到，必须去上游工作副本里 diff。产出的清单可直接喂给：
#   node scripts/gate-harmony-slice.mjs --files <逗号分隔清单>
#   node scripts/select-tests.mjs --files <逗号分隔清单>
#
# 用法：
#   bash scripts/upstream-changed.sh                 # 纯文本清单（一行一个上游相对路径）
#   bash scripts/upstream-changed.sh --json          # {"repo","commit","root","files":[...],"counts":{...}}
#   bash scripts/upstream-changed.sh --commits       # 额外列出 commit 摘要（stderr）
#   bash scripts/upstream-changed.sh --include-harmony  # 不排除上游里的 harmony/ 子树
#   bash scripts/upstream-changed.sh --root <dir>    # 覆盖 APK2HAP_UPSTREAM_ROOT
#   bash scripts/upstream-changed.sh --lock <file>   # 覆盖 UPSTREAM.lock
#
# 上游根：--root > APK2HAP_UPSTREAM_ROOT > UPSTREAM.lock 的 localPath > /mnt/d/Project/legado-with-MD3。
#   未设置且该目录不存在 → 显式报错退 2（绝不静默产出空清单）。
# 排除 harmony/：2026-11-29 起上游里的 harmony/ 子树已抽成独立仓（本仓），它不再是「上游改动」；
#   --include-harmony 可关掉该排除（排查用）。
#
# 只读：不写任何文件、不做 git 写操作。退出码：0 正常；2 前置不满足（lock/根/commit）。
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_ROOT="$(cd "$HERE/.." && pwd)"
LOCK="${REPO_ROOT}/UPSTREAM.lock"
DEFAULT_UPSTREAM_ROOT="/mnt/d/Project/legado-with-MD3"
ROOT_OVERRIDE=""
INCLUDE_HARMONY=0
AS_JSON=0
SHOW_COMMITS=0

while [ "$#" -gt 0 ]; do
  case "$1" in
    --root) ROOT_OVERRIDE="${2:-}"; shift 2 || shift ;;
    --lock) LOCK="${2:-}"; shift 2 || shift ;;
    --include-harmony) INCLUDE_HARMONY=1; shift ;;
    --json) AS_JSON=1; shift ;;
    --commits) SHOW_COMMITS=1; shift ;;
    -h|--help) sed -n '2,26p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "upstream-changed: 未知参数 $1" >&2; exit 2 ;;
  esac
done

die() { echo "upstream-changed: $*" >&2; exit 2; }

[ -f "$LOCK" ] || die "UPSTREAM.lock 不存在：$LOCK"

# 取 lock 里某个 key 的值（首次出现，去掉首尾空白）
lock_value() {
  sed -n "s/^[[:space:]]*$1[[:space:]]*:[[:space:]]*//p" "$LOCK" | head -1 | sed 's/[[:space:]]*$//'
}

REPO_URL="$(lock_value repo)"
COMMIT="$(lock_value commit)"
LOCK_LOCAL="$(lock_value localPath)"

[ -n "$REPO_URL" ] || die "UPSTREAM.lock 缺 repo 字段：$LOCK"
[ -n "$COMMIT" ] || die "UPSTREAM.lock 缺 commit 字段：$LOCK"

UPSTREAM_ROOT=""
ROOT_SOURCE=""
if [ -n "$ROOT_OVERRIDE" ]; then
  UPSTREAM_ROOT="$ROOT_OVERRIDE"; ROOT_SOURCE="--root"
elif [ -n "${APK2HAP_UPSTREAM_ROOT:-}" ]; then
  UPSTREAM_ROOT="$APK2HAP_UPSTREAM_ROOT"; ROOT_SOURCE="APK2HAP_UPSTREAM_ROOT"
elif [ -n "$LOCK_LOCAL" ] && [ -d "$LOCK_LOCAL" ]; then
  UPSTREAM_ROOT="$LOCK_LOCAL"; ROOT_SOURCE="UPSTREAM.lock localPath"
else
  UPSTREAM_ROOT="$DEFAULT_UPSTREAM_ROOT"; ROOT_SOURCE="缺省值"
fi

if [ ! -d "$UPSTREAM_ROOT" ]; then
  die "上游工作副本不存在：$UPSTREAM_ROOT（来源：$ROOT_SOURCE）。设置 APK2HAP_UPSTREAM_ROOT=<上游仓路径> 或用 --root 指定"
fi
[ -e "$UPSTREAM_ROOT/.git" ] || die "不是 git 工作副本（缺 .git）：$UPSTREAM_ROOT"
git -C "$UPSTREAM_ROOT" rev-parse --verify --quiet "$COMMIT^{commit}" >/dev/null \
  || die "上游仓里找不到 UPSTREAM.lock 的 commit：$COMMIT（先在上游仓 git fetch $REPO_URL）"

# 上游相对基线 + 工作区（diff 默认比工作树，含未提交修改）
FILES="$(git -C "$UPSTREAM_ROOT" diff --name-only "$COMMIT" -- . 2>/dev/null)"
if [ "$INCLUDE_HARMONY" = "0" ]; then
  FILES="$(printf '%s\n' "$FILES" | grep -v '^harmony/' || true)"
fi
FILES="$(printf '%s\n' "$FILES" | grep -v '^$' | sort -u || true)"

FILE_COUNT="$(printf '%s\n' "$FILES" | grep -c . || true)"
COMMIT_COUNT="$(git -C "$UPSTREAM_ROOT" rev-list --count "$COMMIT..HEAD" 2>/dev/null || echo 0)"
DIRTY_COUNT="$(git -C "$UPSTREAM_ROOT" status --porcelain 2>/dev/null | wc -l | tr -d ' ')"

if [ "$SHOW_COMMITS" = "1" ] && [ "$COMMIT_COUNT" != "0" ]; then
  {
    echo "== 上游 $COMMIT..HEAD 共 $COMMIT_COUNT 个提交 =="
    git -C "$UPSTREAM_ROOT" log --oneline "$COMMIT..HEAD" | head -40
  } >&2
fi

if [ "$AS_JSON" = "1" ]; then
  {
    printf '{"repo":%s,"commit":"%s","root":"%s","rootSource":"%s","excludeHarmony":%s,\n' \
      "$(printf '%s' "$REPO_URL" | sed 's/\\/\\\\/g; s/"/\\"/g; s/^/"/; s/$/"/')" \
      "$COMMIT" "$UPSTREAM_ROOT" "$ROOT_SOURCE" "$([ "$INCLUDE_HARMONY" = "1" ] && echo false || echo true)"
    printf ' "counts":{"files":%s,"commits":%s,"dirtyEntries":%s},"files":[' "$FILE_COUNT" "$COMMIT_COUNT" "$DIRTY_COUNT"
    first=1
    while IFS= read -r f; do
      [ -z "$f" ] && continue
      [ "$first" = "1" ] || printf ','
      printf '"%s"' "$(printf '%s' "$f" | sed 's/\\/\\\\/g; s/"/\\"/g')"
      first=0
    done <<< "$FILES"
    printf ']}\n'
  }
else
  printf '%s\n' "$FILES" | grep -v '^$' || true
  {
    echo "upstream-changed: repo=$REPO_URL commit=${COMMIT:0:9} root=$UPSTREAM_ROOT（来源 $ROOT_SOURCE）" >&2
    echo "upstream-changed: files=$FILE_COUNT（已排除 harmony/：$([ "$INCLUDE_HARMONY" = "1" ] && echo no || echo yes)），commits=$COMMIT_COUNT，工作区条目=$DIRTY_COUNT" >&2
  }
fi
exit 0
