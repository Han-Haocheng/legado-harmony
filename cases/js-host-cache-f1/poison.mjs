#!/usr/bin/env node
// 阳性对照：把 actual 的第一个向量篡改后送 verify-fidelity，必须 FAIL（exit 1）。
// 防 fail-open 假绿（AGENTS §4.2）。共享 runner 产出 actual.json 后运行。
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { join } from 'node:path';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { dirname } from 'node:path';
const repoRoot = fileURLToPath(new URL('../../', import.meta.url));
const OUT = join(repoRoot, 'out', 'js-host-cache-f1');
const actualPath = join(OUT, 'actual.json');
try {
  const actual = JSON.parse(readFileSync(actualPath, 'utf8'));
  actual[0].pages[0].text = 'POISONED';
  mkdirSync(OUT, { recursive: true });
  writeFileSync(join(OUT, 'poisoned.json'), JSON.stringify(actual, null, 2));
  const home = process.env.HOME ?? '';
  const bin = process.env.APK2HAP_BIN ?? (home ? home + '/.local/bin/apk2hap' : 'apk2hap');
  const res = spawnSync(bin, ['verify-fidelity', '--golden', join(repoRoot, 'cases/js-host-cache-f1/golden.json'), '--actual', join(OUT, 'poisoned.json'), '--key', 'scenario', '--items', 'pages', '--field', 'text', '--json'], { cwd: repoRoot, encoding: 'utf8' });
  try {
    const rep = JSON.parse(res.stdout);
    process.exit(rep.pass === false ? 1 : 0);
  } catch {
    console.error('poison check: verify-fidelity did not return JSON: ' + String(res.stderr ?? '').slice(0, 300));
    process.exit(1);
  }
} catch (e) {
  console.error('poison check failed: ' + String(e));
  process.exit(1);
}
