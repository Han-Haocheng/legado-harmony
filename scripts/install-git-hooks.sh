#!/usr/bin/env bash
# 安装仓内 git hooks（阻止在集成基线上直接提交；合并提交放行）。
# 独立仓（2026-11-29 起）：脚本在 <repo>/scripts 下，仓根 = HERE/..
#
# 钩子装在 git-common-dir/hooks（所有工作树共用），所以任何 cwd 调用都装到同一处；
# 路径先归一成绝对路径，避免在不同 cwd 下 mkdir 出仓库外的 .git/hooks。
set -euo pipefail
repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
src="$repo/scripts/git-hooks"
common="$(git -C "$repo" rev-parse --git-common-dir)"
case "$common" in
  /*) ;;
  *) common="$repo/$common" ;;
esac
dst="$common/hooks"
[ -d "$dst" ] || mkdir -p "$dst"
for f in "$src"/*; do
  b="$(basename "$f")"
  [ "$b" = "README.md" ] && continue
  cp "$f" "$dst/$b"
  chmod +x "$dst/$b"
  echo "installed: $dst/$b"
done
