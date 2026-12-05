#!/usr/bin/env node
// cases/help-bubble-package-archive —— 产品 .ets 复制成 .ts（只换平台 import 与扩展名）
import { cpSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const CASE_DIR = dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = resolve(CASE_DIR, '../..');
const OUT = join(REPO_ROOT, 'out/help-bubble-package-archive');

const archive = join(REPO_ROOT, 'entry/src/main/ets/help/config/BubblePackageArchive.ets');
const zlib = join(REPO_ROOT, 'entry/src/main/ets/help/http/Zlib.ets');
for (const file of [archive, zlib]) {
  if (!existsSync(file)) {
    process.stderr.write('产品文件缺失: ' + file + '\n');
    process.exit(1);
  }
}
rmSync(OUT, { recursive: true, force: true });
mkdirSync(OUT, { recursive: true });
writeFileSync(join(OUT, 'BubblePackageArchive.ts'), readFileSync(archive, 'utf8')
  .replace("from '@kit.CoreFileKit'", "from './fs-shim.ts'")
  .replace("from '../http/Zlib'", "from './Zlib.ts'"));
writeFileSync(join(OUT, 'Zlib.ts'), readFileSync(zlib, 'utf8'));
cpSync(join(REPO_ROOT, 'cases/help-atomic-text-file-store/fs-shim.ts'), join(OUT, 'fs-shim.ts'));
cpSync(join(CASE_DIR, 'replay.ts'), join(OUT, 'replay.ts'));
const child = spawnSync(process.execPath, ['--no-warnings', join(OUT, 'replay.ts')], { cwd: REPO_ROOT, encoding: 'utf8' });
if (child.status !== 0) {
  process.stderr.write('replay 失败: ' + String(child.stderr || '').slice(0, 900) + '\n');
  process.exit(1);
}
process.stdout.write(String(child.stdout || '').trim() + '\n');
