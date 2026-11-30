#!/usr/bin/env bash
# 重建本仓的本地兼容链接（新克隆 / 新 git worktree 后执行一次）
#
# 真身位置（入库，都在仓根下的一级目录）：
#   cases/                切片证据语料
#   agents/gates/*.json   门禁注册（project-flow 读取）
#   agents/skills/<name>/ 移植技能（DSH 技能目录读取）
#   scripts/              门禁脚本
# 本地副本（不入库，.gitignore 已忽略 .agents/）：
#
# 链接：
#   .agents/gates/<gate>.json        -> ../../agents/gates/<gate>.json
#   .agents/skills/<name>/<file>     -> ../../../agents/skills/<name>/<file>
set -uo pipefail

# 独立仓（2026-11-29 起）：脚本在 <repo>/scripts 下，仓根 = HERE/..
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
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

# 1) 工具：全局 CLI（apk2hap），仓内没有工具副本，也没有 tools/arkts-port，
#    这里不造任何工具链接（2026-11-28 换代）。

# 2) 门禁注册
shopt -s nullglob
for f in agents/gates/*.json; do
  link ".agents/gates/$(basename "$f")" "../../agents/gates/$(basename "$f")"
done

# 3) 技能（目录保持实体，文件逐个链接，DSH 技能发现走文件链接）
for d in agents/skills/*/; do
  name="$(basename "$d")"
  mkdir -p ".agents/skills/$name"
  for f in "$d"*; do
    link ".agents/skills/$name/$(basename "$f")" "../../../agents/skills/$name/$(basename "$f")"
  done
done

# 4) 本地产物（gitignored）：新 worktree 里一件都没有，但 L0/L2 缺任一件就会红
#    （README「本地产物」表）。从主工作树硬链接克隆：cp -al 零拷贝、秒级；
#    已存在则跳过，因此可反复执行；缺源只 WARN，不阻断（全新克隆没有主工作树可借）。
MAIN_WT="$(git worktree list --porcelain 2>/dev/null | awk '/^worktree /{print substr($0,10); exit}')"
LOCAL_ARTIFACTS=(
  "oh_modules"
  "entry/oh_modules"
  "entry/libs"
  "cmp/ohpm"
  "entry/src/main/cpp/include"
)
if [ -n "$MAIN_WT" ] && [ "$MAIN_WT" != "$ROOT" ]; then
  for rel in "${LOCAL_ARTIFACTS[@]}"; do
    src="$MAIN_WT/$rel"
    dst="$ROOT/$rel"
    if [ -e "$dst" ]; then echo "SKIP  $rel（已存在）"; continue; fi
    if [ ! -e "$src" ]; then echo "WARN  $rel 主工作树也没有：$src（L0/L2 可能报缺件：compose::skikobridge / libkn_api.h）"; continue; fi
    mkdir -p "$(dirname "$dst")"
    if cp -al "$src" "$dst" 2>/dev/null || cp -a "$src" "$dst" 2>/dev/null; then
      echo "CLONE $rel <- $MAIN_WT/$rel"
    else
      echo "WARN  $rel 克隆失败：$src -> $dst（可手工 cp -a 重试）"
    fi
  done
else
  echo "SKIP  本地产物（当前即主工作树，或取不到 worktree 列表）"
fi

# 5) git hooks：拒绝在集成基线上直接提交（用户死命令 2026-11-28，见 AGENTS.md §9）
if [ -f scripts/install-git-hooks.sh ]; then
  bash scripts/install-git-hooks.sh || { echo "HOOK-INSTALL-FAIL"; fail=1; }
fi

echo "链接完成：$made 条；失败项：$fail"
exit $(( fail > 0 ? 1 : 0 ))
