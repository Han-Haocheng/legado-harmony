#!/usr/bin/env node
/**
 * 生成 1.0 历史表 ↔ 上游列名双向映射：
 *   harmony/entry/src/main/ets/data/LegacyColumnMap.ets
 *
 * 用法：
 *   node harmony/scripts/data/gen-legacy-column-map.mjs           # 生成/覆盖
 *   node harmony/scripts/data/gen-legacy-column-map.mjs --check   # 只比对，不写文件
 *
 * 推导口径见 legacy-column-core.mjs；未映射数不为 0 时直接失败，不写出半成品。
 */
import { readFileSync, writeFileSync } from 'node:fs';
import { relative } from 'node:path';

import { REPO_ROOT, GENERATED_ETS, derive, renderEts } from './legacy-column-core.mjs';

const USAGE = '用法：node harmony/scripts/data/gen-legacy-column-map.mjs [--check]';

function padEnd(text, width) {
  return text.length >= width ? text : text + ' '.repeat(width - text.length);
}

function main(argv) {
  const unknown = argv.filter((arg) => arg !== '--check');
  if (unknown.length > 0) {
    console.error('未知参数：' + unknown.join(' ') + '\n' + USAGE);
    return 2;
  }
  const checkOnly = argv.includes('--check');

  let derived;
  try {
    derived = derive();
  } catch (error) {
    console.error((error instanceof Error ? error.message : String(error)));
    console.error('未映射/映射异常时不允许生成。');
    return 1;
  }

  const content = renderEts(derived);
  const stats = derived.stats;
  const howCount = { identity: 0, snake: 0, exception: 0 };
  for (const table of derived.tables) {
    for (const pair of table.pairs) howCount[pair.how]++;
  }

  console.log('表 / 上游列数 / 已映射 / 例外');
  for (const table of derived.tables) {
    const exceptions = table.pairs.filter((pair) => pair.how === 'exception').length;
    const source = table.localOnly ? '(本端独有，无上游表)' : table.upstream;
    console.log('  ' + padEnd(table.local, 15) + padEnd(String(table.upstreamColumns.length), 5) +
      padEnd(String(table.pairs.length), 5) + exceptions + '  ← ' + source);
  }
  console.log('合计：' + stats.tables + ' 张表 / ' + stats.upstreamColumns + ' 个上游列 / ' +
    stats.mapped + ' 已映射 / ' + stats.unmapped + ' 未映射');
  console.log('命中方式：同名 ' + howCount.identity + ' / snake ' + howCount.snake +
    ' / 显式例外 ' + howCount.exception);
  console.log('例外表：' + stats.exceptions + ' 条列例外 + ' + stats.tableNameExceptions + ' 条表名例外');

  let previous = null;
  try {
    previous = readFileSync(GENERATED_ETS, 'utf8');
  } catch {
    previous = null;
  }

  if (checkOnly) {
    if (previous === null) {
      console.error('生成物不存在：' + relative(REPO_ROOT, GENERATED_ETS));
      return 1;
    }
    if (previous !== content) {
      console.error('生成物与推导结果不一致，需要重跑生成器：' + relative(REPO_ROOT, GENERATED_ETS));
      return 1;
    }
    console.log('生成物已是最新：' + relative(REPO_ROOT, GENERATED_ETS));
    return 0;
  }

  if (previous === content) {
    console.log('无变化：' + relative(REPO_ROOT, GENERATED_ETS) + '（' + content.split('\n').length + ' 行）');
    return 0;
  }
  writeFileSync(GENERATED_ETS, content, 'utf8');
  console.log('写出：' + relative(REPO_ROOT, GENERATED_ETS) + '（' + content.split('\n').length + ' 行，' +
    Buffer.byteLength(content, 'utf8') + ' 字节）');
  return 0;
}

process.exitCode = main(process.argv.slice(2));
