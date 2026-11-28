#!/usr/bin/env bash
# harmony/scripts/link-cases.sh —— 幂等重建证据语料的符号链接。
#
# 背景：切片证据语料（case.json / README.md / golden.json / actual.json / src / harness / stubs）
# 的真身入库在 harmony/cases/，随 harmony 子树受版本控制；tools/arkts-port 被 .gitignore:40
# 整目录排除、不 vendor，因此 tools/arkts-port/cases 只是指向真身的相对符号链接，
# 让工具内既有命令继续可用：
#   cd tools/arkts-port && node cli/case.ts --case <id>
#   node cases/<id>/prepare.mjs
# 新克隆 / 新 git 工作树里链接不存在，先跑本脚本再跑门禁。
#
# 用法：
#   bash harmony/scripts/link-cases.sh                  # 按真身重建并自检
#   HARMONY_CASES_DIR=<dir> bash harmony/scripts/link-cases.sh   # 用别的真身根（相对仓库根或绝对路径）
#
# 退出码：0 = 链接存在且解析到真身；2 = 环境错误（真身或工具目录缺失、自检失败）；
#         3 = 冲突（目标位置是实体目录 / 非符号链接，拒绝删除）。
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(cd "$SCRIPT_DIR/../.." && pwd)
TOOL_DIR="$REPO_ROOT/tools/arkts-port"
LINK_PATH="$TOOL_DIR/cases"

CASES_REL=${HARMONY_CASES_DIR:-harmony/cases}
case "$CASES_REL" in
  /*) REAL_DIR_CANDIDATE="$CASES_REL" ;;
  *) REAL_DIR_CANDIDATE="$REPO_ROOT/$CASES_REL" ;;
esac
if [ ! -d "$REAL_DIR_CANDIDATE" ]; then
  echo "link-cases: 证据真身目录不存在: $CASES_REL" >&2
  exit 2
fi
REAL_DIR=$(cd "$REAL_DIR_CANDIDATE" && pwd)
if [ ! -f "$REAL_DIR/README.md" ]; then
  echo "link-cases: $CASES_REL 下没有 README.md，看起来不是 cases 根" >&2
  exit 2
fi
if [ ! -d "$TOOL_DIR" ]; then
  echo "link-cases: 工具目录不存在（tools/arkts-port 不 vendor，先铺设工具本地副本）: $TOOL_DIR" >&2
  exit 2
fi

LINK_TARGET=$(realpath -m --relative-to="$TOOL_DIR" "$REAL_DIR")

if [ -L "$LINK_PATH" ]; then
  CURRENT=$(readlink "$LINK_PATH")
  if [ "$CURRENT" = "$LINK_TARGET" ]; then
    echo "link-cases: 已存在且指向正确，无需改动: tools/arkts-port/cases -> $CURRENT"
  else
    rm "$LINK_PATH"
    ln -s "$LINK_TARGET" "$LINK_PATH"
    echo "link-cases: 已改指向: tools/arkts-port/cases -> $LINK_TARGET（原 $CURRENT）"
  fi
elif [ -e "$LINK_PATH" ]; then
  echo "link-cases: 冲突，tools/arkts-port/cases 是实体目录而不是符号链接；拒绝删除。" >&2
  echo "            人工确认语料已完整在 $CASES_REL 后移除该目录，再重跑本脚本。" >&2
  exit 3
else
  ln -s "$LINK_TARGET" "$LINK_PATH"
  echo "link-cases: 已创建: tools/arkts-port/cases -> $LINK_TARGET"
fi

RESOLVED=$(readlink -f "$LINK_PATH")
if [ "$RESOLVED" != "$REAL_DIR" ]; then
  echo "link-cases: 自检失败：$LINK_PATH 解析到 $RESOLVED，期望 $REAL_DIR" >&2
  exit 2
fi
CASES=$(find -L "$LINK_PATH" -mindepth 2 -maxdepth 2 -name case.json | wc -l)
echo "link-cases: 自检通过（$LINK_TARGET；case.json $CASES 个）"
exit 0
