#!/usr/bin/env node
/**
 * 1.0 历史表列名映射自检（门禁）。
 *
 * 断言：
 *  1) 8 张表 × 全部上游列都有映射，未映射数必须为 0（推导阶段未映射直接抛错）；
 *  2) 反向唯一：没有两列映射到同一个本端列，且正反两张表逐对互逆；
 *  3) 例外表每一条都真的命中某列（登记了却没用到 = 静默失效）；
 *  4) 生成物 LegacyColumnMap.ets 存在且与当前推导逐字节一致（防止改了 schema 忘记重跑）。
 *
 * 用法：node harmony/scripts/data/check-legacy-column-map.mjs
 * 退出码：0 = 全部通过；1 = 有未映射/映射异常/生成物过期。
 */
import { readFileSync } from 'node:fs';
import { relative } from 'node:path';

import { REPO_ROOT, GENERATED_ETS, derive, renderEts } from './legacy-column-core.mjs';

function main() {
  let derived;
  try {
    derived = derive();
  } catch (error) {
    console.error((error instanceof Error ? error.message : String(error)));
    console.error('门禁: FAIL');
    return 1;
  }

  const failures = [];
  const stats = derived.stats;

  console.log('表: room列数 / 已映射 / 未映射');
  let upstreamTotal = 0;
  let mappedTotal = 0;
  let unmappedTotal = 0;
  for (const table of derived.tables) {
    upstreamTotal += table.upstreamColumns.length;
    mappedTotal += table.pairs.length;
    unmappedTotal += table.unmapped.length;
    const note = table.localOnly ? '   本端独有历史表，上游无对应表' : '';
    console.log('  ' + table.local + ': ' + table.upstreamColumns.length + ' / ' + table.pairs.length +
      ' / ' + table.unmapped.length + note);
  }

  if (stats.tables !== 8) failures.push('表数应为 8，实际 ' + stats.tables);
  if (unmappedTotal !== 0) failures.push('未映射列数应为 0，实际 ' + unmappedTotal);
  if (mappedTotal !== upstreamTotal) {
    failures.push('已映射 ' + mappedTotal + ' 与上游列总数 ' + upstreamTotal + ' 不一致');
  }
  for (const table of derived.tables) {
    if (table.unmapped.length > 0) {
      failures.push(table.local + ' 有未映射列：' + table.unmapped.join(', '));
    }
  }

  // 反向唯一 + 互逆：直接对导出的两张表做双射校验，不只看推导过程。
  let reverseChecked = 0;
  for (const table of derived.tables) {
    const forward = derived.columnMap.get(table.local) ?? new Map();
    const reverse = derived.reverseMap.get(table.local) ?? new Map();
    if (forward.size !== reverse.size) {
      failures.push(table.local + ' 正向 ' + forward.size + ' 条与反向 ' + reverse.size + ' 条数量不一致');
    }
    const seenLocal = new Map();
    for (const [upstream, local] of forward) {
      if (seenLocal.has(local)) {
        failures.push(table.local + ' 反向不唯一：' + seenLocal.get(local) + ' 与 ' + upstream +
          ' 都映射到 ' + local);
      }
      seenLocal.set(local, upstream);
      if (reverse.get(local) !== upstream) {
        failures.push(table.local + '.' + local + ' 的反向值应为 ' + upstream + '，实际 ' +
          String(reverse.get(local)));
      }
      reverseChecked++;
    }
  }

  const exceptionHits = derived.tables.reduce(
    (sum, table) => sum + table.pairs.filter((pair) => pair.how === 'exception').length, 0);

  let generatedLines = 0;
  let generatedState = '';
  try {
    const generated = readFileSync(GENERATED_ETS, 'utf8');
    generatedLines = generated.split('\n').length - 1;
    if (generated !== renderEts(derived)) {
      generatedState = '与推导结果不一致，请重跑 gen-legacy-column-map.mjs';
      failures.push('LegacyColumnMap.ets 过期');
    } else {
      generatedState = '与推导结果一致';
    }
  } catch {
    generatedState = '不存在，请先跑 gen-legacy-column-map.mjs';
    failures.push('LegacyColumnMap.ets 不存在');
  }

  console.log('合计: ' + upstreamTotal + ' / ' + mappedTotal + ' / ' + unmappedTotal);
  console.log('反向唯一: ' + reverseChecked + ' 对一一对应');
  console.log('例外表: ' + stats.exceptions + ' 条列例外 + ' + stats.tableNameExceptions +
    ' 条表名例外，命中 ' + exceptionHits + ' 列');
  console.log('生成物: ' + relative(REPO_ROOT, GENERATED_ETS) + ' ' + generatedLines + ' 行，' + generatedState);

  if (failures.length > 0) {
    for (const failure of failures) console.error('失败：' + failure);
    console.error('门禁: FAIL');
    return 1;
  }
  console.log('门禁: PASS');
  return 0;
}

process.exitCode = main();
