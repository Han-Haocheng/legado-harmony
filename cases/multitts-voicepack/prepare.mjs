#!/usr/bin/env node
// 前置检查 + fixture 物化：源头是 `fixtures/**/*.yaml.fixture`（带 .fixture 后缀是有意的，见 fixtures.mjs 注释）。
// 不做任何网络与上游访问；缺件显式退 2。
import { existsSync } from 'node:fs';
import { join } from 'node:path';
import { materializeFixtures, SRC_ROOT } from './fixtures.mjs';

const need = [
  'real-structure/engines.yaml.fixture', 'real-structure/config.yaml.fixture', 'real-structure/voice_pool.yaml.fixture', 'real-structure/roles.yaml.fixture',
  'synthetic/engines.yaml.fixture', 'synthetic/config.yaml.fixture', 'synthetic/voice_pool.yaml.fixture', 'synthetic/roles.yaml.fixture',
  'zip/nested.zip', 'zip/nested.entries.txt', 'zip/missing-roles.zip', 'zip/missing-roles.entries.txt',
  'bad-missing-engines/config.yaml.fixture',
  'bad-unknown-tag/engines.yaml.fixture',
  'bad-unknown-engine/engines.yaml.fixture', 'bad-unknown-engine/config.yaml.fixture',
  'bad-empty-engines/engines.yaml.fixture',
];
const missing = need.filter((rel) => !existsSync(join(SRC_ROOT, rel)));
if (missing.length > 0) {
  console.error('fixture 缺件：' + missing.join(', '));
  process.exit(2);
}
const materialized = materializeFixtures();
process.stdout.write(JSON.stringify({ ok: true, fixtures: need.length, materialized: materialized.copied, root: materialized.root }) + '\n');
