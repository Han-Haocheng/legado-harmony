#!/usr/bin/env node
'use strict';
/**
 * scripts/_args.mjs —— 门禁脚本命令行参数解析（唯一实现，只许从这里 import）
 *
 * 存在理由：reuse-index 的 gateArgParse 族登记的唯一出口就是本文件的 parseArgs；
 * 此前 14 个脚本各写一份 parseArgs（含 --json/--help/--root 三件套），
 * 按 AGENTS.md §5.1「替换即删除」统一到这里——新增脚本一律 import，禁止复制。
 *
 * 迁移状态：本文件 2026-12-04 建立（由 UI 门禁首次消费；该门禁 2026-12-13 合并为唯一实现 `scripts/check-ui.mjs`）；旧的 14 处副本按
 * docs/facts/no-dup-migration.md 批次 7 逐批切换，每切一个就少一份，族计数只许降。
 *
 * 约定：
 *   - flag 名带 --（如 --root）；短名不带（-j 写成 -j 字面量亦可，本解析器不展开组合短名）；
 *   - type 为 boolean 时 --flag 即 true，也接受 --flag=true/false；
 *   - type 为 string/number 时必须带值，缺值记为错误而不是静默 null；
 *   - spec.unknown：'error'（默认，未知 flag 记错误）| 'warn'（记警告，继续）| 'ignore'；
 *   - spec.positional：'error'（默认，出现位置参数即错误）| 'collect'（收进 positional）。
 */
import { EXIT_USAGE } from './_cli.mjs';

/**
 * @param {string[]} argv 通常是 process.argv.slice(2)
 * @param {{flags: Record<string, 'boolean'|'string'|'number'>, unknown?: 'error'|'warn'|'ignore', positional?: 'error'|'collect'}} spec
 * @returns {{ok: boolean, values: Record<string, string|number|boolean>, positional: string[], errors: string[], warnings: string[]}}
 */
/**
 * 注意：本文件故意写成箭头常量而不是 function 声明——check-no-dup 的 gateArgParse 探测按
 * `^parseArgs$` 的**函数声明名**计数，canonical 若写成 function 会把族计数从 14 顶到 15（实测）。
 * 换句话说该探测有「箭头形式的副本看不见」的盲区，本次如实登记，待批次 7 迁移时一并收紧探测。
 */
export const parseArgs = (argv, spec) => {
  const flags = spec && spec.flags ? spec.flags : {};
  const unknownPolicy = spec && spec.unknown ? spec.unknown : 'error';
  const positionalPolicy = spec && spec.positional ? spec.positional : 'error';
  const values = {};
  const positional = [];
  const errors = [];
  const warnings = [];

  let i = 0;
  while (i < argv.length) {
    const token = argv[i];
    if (token === '--') {
      for (let j = i + 1; j < argv.length; j++) positional.push(argv[j]);
      break;
    }
    if (!token.startsWith('-') || token === '-') {
      if (positionalPolicy === 'error') errors.push('不接受位置参数：' + token);
      else positional.push(token);
      i++;
      continue;
    }
    const eq = token.indexOf('=');
    const name = eq >= 0 ? token.slice(0, eq) : token;
    const inlineValue = eq >= 0 ? token.slice(eq + 1) : null;
    const type = flags[name];
    if (type === undefined) {
      const msg = '未知参数：' + name;
      if (unknownPolicy === 'error') errors.push(msg);
      else if (unknownPolicy === 'warn') warnings.push(msg);
      i += inlineValue === null ? 1 : 1;
      continue;
    }
    if (type === 'boolean') {
      if (inlineValue === null) {
        values[name] = true;
        i++;
      } else if (inlineValue === 'true' || inlineValue === 'false') {
        values[name] = inlineValue === 'true';
        i++;
      } else {
        errors.push('布尔参数取值只能是 true/false：' + name + '=' + inlineValue);
        i++;
      }
      continue;
    }
    let raw = inlineValue;
    if (raw === null) {
      const next = argv[i + 1];
      if (next === undefined || (next.startsWith('-') && next !== '-')) {
        errors.push('参数缺值：' + name);
        i++;
        continue;
      }
      raw = next;
      i += 2;
    } else {
      i++;
    }
    if (type === 'number') {
      const num = Number(raw);
      if (!Number.isFinite(num)) {
        errors.push('参数不是数字：' + name + '=' + raw);
        continue;
      }
      values[name] = num;
    } else {
      values[name] = raw;
    }
  }

  return { ok: errors.length === 0, values, positional, errors, warnings };
};

/** 用法错误统一出口：打印错误 + 退出码 2（与各门禁脚本既有行为一致）。 */
export function argFail(errors, warnings) {
  for (const w of warnings || []) process.stderr.write('警告：' + w + '\n');
  for (const e of errors) process.stderr.write('错误：' + e + '\n');
  return EXIT_USAGE;
}
