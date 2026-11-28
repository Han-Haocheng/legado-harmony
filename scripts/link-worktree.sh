#!/usr/bin/env bash
# 重建 harmony 工作根的本地兼容链接（新克隆 / 新 git worktree 后执行一次）
#
# 真身位置（入库）：
#   harmony/cases/                   切片证据语料
#   harmony/agents/gates/*.json      门禁注册（project-flow 读取）
#   harmony/agents/skills/<name>/    移植技能（DSH 技能目录读取）
#   harmony/scripts/                 门禁脚本
# 本地副本（不入库）：
#   harmony/tools/apk2hap            apk2hap 工具本体
#
# 链接（本地，已由 .git/info/exclude 排除）：
#   tools/arkts-port                 -> ../harmony/tools/apk2hap
#   .agents/gates/<gate>.json        -> ../../harmony/agents/gates/<gate>.json
#   .agents/skills/<name>/<file>     -> ../../../harmony/agents/skills/<name>/<file>
#   harmony/tools/apk2hap/cases      -> ../../cases
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT" || exit 2

fail=0
made=0

link() { # $1=链接路径 $2=相对目标
  mkdir -p "$(dirname "$1")"
  if [ -e "$1" ] && [ ! -L "$1" ]; then
    echo "SKIP  $1 已存在且不是链接（不覆盖）"; fail=1; return
  fi
  ln -sfn "$2" "$1"
  if [ -e "$1" ]; then made=$((made+1)); else echo "BROKEN $1 -> $2"; fail=1; fi
}

# 1) 工具本体
if [ -d harmony/tools/apk2hap ]; then
  link tools/arkts-port ../harmony/tools/apk2hap
  link harmony/tools/apk2hap/cases ../../cases
else
  echo "MISS  harmony/tools/apk2hap 不存在（本地副本不入库，需手动放置 apk2hap 源码）"; fail=1
fi

# 2) 门禁注册
shopt -s nullglob
for f in harmony/agents/gates/*.json; do
  link ".agents/gates/$(basename "$f")" "../../harmony/agents/gates/$(basename "$f")"
done

# 3) 技能（目录保持实体，文件逐个链接，DSH 技能发现走文件链接）
for d in harmony/agents/skills/*/; do
  name="$(basename "$d")"
  mkdir -p ".agents/skills/$name"
  for f in "$d"*; do
    link ".agents/skills/$name/$(basename "$f")" "../../../harmony/agents/skills/$name/$(basename "$f")"
  done
done

echo "链接完成：$made 条；失败项：$fail"
exit $(( fail > 0 ? 1 : 0 ))
