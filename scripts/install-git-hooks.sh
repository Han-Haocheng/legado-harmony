#!/usr/bin/env bash
# 安装仓内 git hooks（阻止在集成基线上直接提交；合并提交放行）。
# 独立仓（2026-11-29 起）：脚本在 <repo>/scripts 下，仓根 = HERE/..
set -euo pipefail
repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
src="$repo/scripts/git-hooks"
dst="$(git -C "$repo" rev-parse --git-common-dir)/hooks"
[ -d "$dst" ] || dst="$(git -C "$repo" rev-parse --absolute-git-dir)/hooks"
mkdir -p "$dst"
for f in "$src"/*; do
  b="$(basename "$f")"
  [ "$b" = "README.md" ] && continue
  cp "$f" "$dst/$b"
  chmod +x "$dst/$b"
  echo "installed: $dst/$b"
done
