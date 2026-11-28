#!/usr/bin/env bash
# 安装仓内 git hooks（阻止在 harmony/ohos7 上直接提交；合并提交放行）。
set -euo pipefail
repo="$(git rev-parse --show-toplevel)"
src="$repo/harmony/scripts/git-hooks"
dst="$(git rev-parse --git-common-dir)/hooks"
mkdir -p "$dst"
for f in "$src"/*; do
  b="$(basename "$f")"
  [ "$b" = "README.md" ] && continue
  cp "$f" "$dst/$b"
  chmod +x "$dst/$b"
  echo "installed: $dst/$b"
done
