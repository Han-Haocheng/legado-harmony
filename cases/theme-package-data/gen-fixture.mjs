#!/usr/bin/env node
/**
 * 生成旧版夹具：把 LEGACY_MAP 的（混淆键 → 值）写成固定 JSON。
 * 值按类型取确定值（str = "v_<字段>"、int = 100+i、num = 0.5+i、bool 奇偶交替），
 * 目的：让「期望值」由映射表独立推出，而不是抄实现输出。
 */
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { LEGACY_MAP, NEW_FORMAT_SAMPLE } from './table.mjs';

const here = dirname(fileURLToPath(import.meta.url));
export function buildLegacyFixture() {
  const fixture = {};
  LEGACY_MAP.forEach((row, index) => {
    const [obf, field, kind] = row;
    if (kind === 'str') fixture[obf] = 'v_' + field;
    else if (kind === 'nstr') fixture[obf] = 'n_' + field;
    else if (kind === 'int') fixture[obf] = 100 + index;
    else if (kind === 'num') fixture[obf] = 0.5 + index;
    else fixture[obf] = index % 2 === 0;
  });
  fixture.y0 = { 'background.light': '/tmp/legacy-bg-light.jpg' };
  return fixture;
}

export function writeFixtures() {
  const dir = join(here, 'fixtures');
  mkdirSync(dir, { recursive: true });
  writeFileSync(join(dir, 'legacy-obfuscated.json'),
    JSON.stringify(buildLegacyFixture(), null, 2) + '\n');
  writeFileSync(join(dir, 'new-format.json'), JSON.stringify(NEW_FORMAT_SAMPLE, null, 2) + '\n');
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  writeFixtures();
  console.log('fixtures written');
}
