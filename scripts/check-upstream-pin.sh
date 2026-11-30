#!/usr/bin/env bash
# 上游 pin 校验入口（issue #8）：薄包装，真正的判定在 scripts/upstream-pin.mjs（单一真源）。
#
# 校验两件事：
#   1) UPSTREAM.lock 的 files: 块（被读上游文件清单）逐文件 sha256 与 pin 一致；
#   2) 清单条目确实来自 pin commit（不是拿漂移后的工作副本反推出来的）。
# 退出码：0 一致；3 未 pin（fail-closed）；2 用法错误。HEAD 与 pin 不同只告警——
# 被读文件逐字节一致时 golden 仍可复算，这条口径见 UPSTREAM.lock 的 files: 注释。
#
# 用法：bash scripts/check-upstream-pin.sh [--json] [--require-commit <entry>]
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec node "$here/upstream-pin.mjs" "$@"
