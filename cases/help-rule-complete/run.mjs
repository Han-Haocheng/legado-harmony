#!/usr/bin/env node
// cases/help-rule-complete —— 把产品 .ets 按「只改 import 后缀」转成 .ts，跑同一批输入给 verify-fidelity 对拍。
// 用法：node cases/help-rule-complete/run.mjs --golden > actual.json
import { cpSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const CASE_DIR = dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = resolve(CASE_DIR, '../..');
const SRC = join(REPO_ROOT, 'entry/src/main/ets/help/RuleComplete.ets');
const OUT = join(REPO_ROOT, 'out/help-rule-complete');

if (!existsSync(SRC)) {
  process.stderr.write('产品文件缺失: ' + SRC + '\n');
  process.exit(1);
}
rmSync(OUT, { recursive: true, force: true });
mkdirSync(OUT, { recursive: true });
writeFileSync(join(OUT, 'RuleComplete.ts'), readFileSync(SRC, 'utf8'));
cpSync(join(CASE_DIR, 'replay.ts'), join(OUT, 'replay.ts'));
const child = spawnSync(process.execPath, ['--experimental-strip-types', '--no-warnings', join(OUT, 'replay.ts')], { cwd: REPO_ROOT, encoding: 'utf8' });
if (child.status !== 0) {
  process.stderr.write('replay 失败: ' + String(child.stderr || '').slice(0, 600) + '\n');
  process.exit(1);
}
process.stdout.write(String(child.stdout || '').trim() + '\n');
