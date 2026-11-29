#!/usr/bin/env bash
# link-cases.sh —— 历史遗留（2026-11-28 后已无事可做）
#
# 过去：证据真身入库在 harmony/cases/，而工具目录 tools/arkts-port 不 vendor，所以需要造
#       tools/arkts-port/cases -> ../../harmony/cases 的相对符号链接。
# 现在：工具改为全局 CLI（apk2hap），仓内不再有 tools/arkts-port；case 语料真身就是本仓 cases/，
#       无需任何兼容链接。2026-11-29 抽出独立仓后，cases/ 直接就是仓根下的一级目录。
#
# 保留本脚本只为「重复执行不报错」与文档引用不断链：永远 exit 0。
set -euo pipefail
echo "link-cases: 无需操作（工具已是全局 CLI apk2hap；cases 真身 = 本仓 cases/）"
exit 0
