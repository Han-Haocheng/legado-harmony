#!/usr/bin/env node
// 前置检查：fixture 齐备（真实结构脱敏包 / 合成包 / zip 与条目清单 / 四个错误包）。
// 不做任何网络与上游访问；缺件显式退 2。
import { existsSync } from 'node:fs';
import { join, resolve } from 'node:path';

const CASE = resolve(import.meta.dirname);
const FIX = join(CASE, 'fixtures');
const need = [
  'real-structure/engines.yaml', 'real-structure/config.yaml', 'real-structure/voice_pool.yaml', 'real-structure/roles.yaml',
  'synthetic/engines.yaml', 'synthetic/config.yaml', 'synthetic/voice_pool.yaml', 'synthetic/roles.yaml',
  'zip/nested.zip', 'zip/nested.entries.txt', 'zip/missing-roles.zip', 'zip/missing-roles.entries.txt',
  'bad-missing-engines/config.yaml',
  'bad-unknown-tag/engines.yaml',
  'bad-unknown-engine/engines.yaml', 'bad-unknown-engine/config.yaml',
  'bad-empty-engines/engines.yaml',
];
const missing = need.filter((rel) => !existsSync(join(FIX, rel)));
if (missing.length > 0) {
  console.error('fixture 缺件：' + missing.join(', '));
  process.exit(2);
}
process.stdout.write(JSON.stringify({ ok: true, fixtures: need.length }) + '\n');
