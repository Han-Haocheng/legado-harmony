#!/usr/bin/env node
'use strict';
/**
 * scripts/_cli.mjs —— 门禁脚本共享骨架（唯一实现，只许从这里 import，不再各写一份）
 *
 * 存在理由：JSON 信封、退出码、参数解析、apk2hap 解析、帮助文本此前每个脚本各写一份
 * （reuse-index 的 gateExitCodes / gateApk2hapResolve / gateArgParse / gateHelpText / gateJsonEnvelope /
 * gateBaselineRatchet 六族合计 44 处）。按 AGENTS.md §5.1「替换即删除」，这些能力统一到这里，
 * 新增脚本一律 import，禁止复制。
 */

// 退出码只此一份：0 = 通过；1 = 判据不满足（失败/违规）；2 = 用法或前置错误；3 = 特定业务状态（如未 pin）。
export const EXIT_OK = 0;
export const EXIT_FAIL = 1;
export const EXIT_VIOLATION = 1;
export const EXIT_USAGE = 2;
export const EXIT_NOT_PINNED = 3;

// 说明：parseArgs / helpText / jsonEnvelope / resolveApk2hap 的共享实现在下一批从「每脚本各一份」迁入；
// 本文件当前只承载退出码（gateExitCodes 6→1），避免出现「新实现已写、旧副本未删」的并行两套（§5.1）。
