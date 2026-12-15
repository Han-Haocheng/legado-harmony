#!/usr/bin/env node
// 阳性对照：篡改 actual 第一个向量 → verify-fidelity 必须 FAIL（exit 1）。
import { readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
const repoRoot = fileURLToPath(new URL('../../', import.meta.url));
const OUT = join(repoRoot, 'out', 'http-tts-request');
try {
  const actual = JSON.parse(readFileSync(join(OUT, 'actual.json'), 'utf8'));
  actual[0].pages[0].text = 'POISONED';
  writeFileSync(join(OUT, 'poisoned.json'), JSON.stringify(actual, null, 2));
  const home = process.env.HOME ?? '';
  const bin = process.env.APK2HAP_BIN ?? (home ? home + '/.local/bin/apk2hap' : 'apk2hap');
  const res = spawnSync(bin, ['verify-fidelity', '--golden', join(repoRoot, 'cases/http-tts-request/golden.json'), '--actual', join(OUT, 'poisoned.json'), '--key', 'scenario', '--items', 'pages', '--field', 'text', '--json'], { cwd: repoRoot, encoding: 'utf8', maxBuffer: 64 * 1024 * 1024 });
  const rep = JSON.parse(res.stdout);
  process.exit(rep.pass === false ? 1 : 0);
} catch (e) {
  console.error('poison check failed: ' + String(e));
  process.exit(1);
}
