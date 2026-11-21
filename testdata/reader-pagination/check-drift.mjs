#!/usr/bin/env node
/**
 * 漂移检查：ts/ 必须与生产 `feature/reader/core/**` 逐字节一致（按生成规则归一后）。
 * 红 = 有人改了生产分页器但没重新生成镜像，或有人手改了镜像。两种都必须修，不许放过。
 */
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { CORE, MANIFEST, mirrorPathFor, rewriteImports } from './mirror.mjs';

const OUT = join(import.meta.dirname, 'ts');
const problems = [];
for (const rel of MANIFEST) {
  const expected = rewriteImports(readFileSync(join(CORE, rel), 'utf8'));
  let actual = null;
  try {
    actual = readFileSync(join(OUT, mirrorPathFor(rel)), 'utf8');
  } catch {
    problems.push(rel + ': 镜像缺失');
    continue;
  }
  if (actual !== expected) problems.push(rel + ': 与生产文件不一致');
}
if (problems.length > 0) {
  console.error('DRIFT FAIL (' + problems.length + '/' + MANIFEST.length + ')');
  for (const p of problems) console.error('  - ' + p);
  console.error('修法：node gen-ts-mirror.mjs 重新生成镜像；若分页行为确实变了，golden 也要一起更新。');
  process.exit(1);
}
console.log('DRIFT OK (' + MANIFEST.length + '/' + MANIFEST.length + ' 文件与生产一致)');
