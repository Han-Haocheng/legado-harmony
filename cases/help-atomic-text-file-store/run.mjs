#!/usr/bin/env node
// cases/help-atomic-text-file-store —— 产品 .ets 复制成 .ts，只把 @kit.CoreFileKit 换成 Node 垫片，跑同一批场景给 verify-fidelity。
import { cpSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const CASE_DIR = dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = resolve(CASE_DIR, '../..');
const SRC = join(REPO_ROOT, 'entry/src/main/ets/help/config/AtomicTextFileStore.ets');
const OUT = join(REPO_ROOT, 'out/help-atomic-text-file-store');

if (!existsSync(SRC)) {
  process.stderr.write('产品文件缺失: ' + SRC + '\n');
  process.exit(1);
}
const source = readFileSync(SRC, 'utf8').replace("from '@kit.CoreFileKit'", "from './fs-shim.ts'");
rmSync(OUT, { recursive: true, force: true });
mkdirSync(OUT, { recursive: true });
writeFileSync(join(OUT, 'AtomicTextFileStore.ts'), source);
cpSync(join(CASE_DIR, 'fs-shim.ts'), join(OUT, 'fs-shim.ts'));
cpSync(join(CASE_DIR, 'replay.ts'), join(OUT, 'replay.ts'));
const child = spawnSync(process.execPath, ['--no-warnings', join(OUT, 'replay.ts')], { cwd: REPO_ROOT, encoding: 'utf8' });
if (child.status !== 0) {
  process.stderr.write('replay 失败: ' + String(child.stderr || '').slice(0, 800) + '\n');
  process.exit(1);
}
process.stdout.write(String(child.stdout || '').trim() + '\n');
