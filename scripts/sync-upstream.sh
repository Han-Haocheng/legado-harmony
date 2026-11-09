#!/usr/bin/env bash
# 把上游 Android 仓库的更新同步到鸿蒙分支。
#
# 设计前提：鸿蒙代码全部放在 harmony/ 子树里，不改任何 Android 文件，
# 因此 `git merge origin/main` 不会与上游冲突。
#
# 用法：
#   scripts/sync-upstream.sh            # 只报告：上游有哪些新提交、是否碰过 harmony/
#   scripts/sync-upstream.sh --merge    # 实际执行 fetch + merge
set -euo pipefail

HARMONY_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_ROOT="$(cd "$HARMONY_DIR/.." && pwd)"
UPSTREAM_REMOTE="${UPSTREAM_REMOTE:-origin}"
UPSTREAM_BRANCH="${UPSTREAM_BRANCH:-main}"
DO_MERGE=0
[ "${1:-}" = "--merge" ] && DO_MERGE=1

cd "$REPO_ROOT"

echo "== 拉取 $UPSTREAM_REMOTE/$UPSTREAM_BRANCH =="
git fetch "$UPSTREAM_REMOTE" "$UPSTREAM_BRANCH"

MERGE_BASE="$(git merge-base HEAD "$UPSTREAM_REMOTE/$UPSTREAM_BRANCH")"
BEHIND="$(git rev-list --count "HEAD..$UPSTREAM_REMOTE/$UPSTREAM_BRANCH")"
echo "落后上游 $BEHIND 个提交（merge-base ${MERGE_BASE:0:9}）"

if [ "$BEHIND" -gt 0 ]; then
  echo
  echo "== 上游新增提交 =="
  git log --oneline "HEAD..$UPSTREAM_REMOTE/$UPSTREAM_BRANCH" | head -40

  echo
  echo "== 上游是否改动了鸿蒙子树 =="
  TOUCHED="$(git diff --name-only "$MERGE_BASE..$UPSTREAM_REMOTE/$UPSTREAM_BRANCH" -- harmony/ | head -20)"
  if [ -n "$TOUCHED" ]; then
    echo "警告：上游改到了 harmony/，合并会冲突，需要人工处理："
    echo "$TOUCHED"
  else
    echo "无（harmony/ 是纯附加子树，合并不冲突）"
  fi

  echo
  echo "== 需要人工跟进的上游改动（Kotlin/资源 → ArkTS）=="
  echo "按 docs/PORTING.md 的映射表逐项核对；纯数据资产可脚本同步。"
fi

if [ "$DO_MERGE" -eq 1 ] && [ "$BEHIND" -gt 0 ]; then
  echo
  echo "== 执行合并 =="
  git merge --no-edit "$UPSTREAM_REMOTE/$UPSTREAM_BRANCH"
  echo "合并完成，建议立即跑 scripts/build.sh 验证鸿蒙端仍可构建。"
fi
