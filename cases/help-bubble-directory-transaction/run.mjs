#!/usr/bin/env node
// cases/help-bubble-directory-transaction —— 把产品 .ets 复制成 .ts（只换平台 import / 扩展名），跑同一批场景给 verify-fidelity。
// 注意：接口 FileExchange 只作类型使用，重放副本里去掉它的值导入（Node 类型擦除后不存在该导出）。
import { cpSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const CASE_DIR = dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = resolve(CASE_DIR, '../..');
const OUT = join(REPO_ROOT, 'out/help-bubble-directory-transaction');
const FILES = [
  'entry/src/main/ets/help/config/BubbleDirectoryTransaction.ets',
  'entry/src/main/ets/help/config/AtomicTextFileStore.ets',
];

rmSync(OUT, { recursive: true, force: true });
mkdirSync(OUT, { recursive: true });
for (const relative of FILES) {
  const source = join(REPO_ROOT, relative);
  if (!existsSync(source)) {
    process.stderr.write('产品文件缺失: ' + source + '\n');
    process.exit(1);
  }
  const text = readFileSync(source, 'utf8')
    .replace("import { FileExchange, NioFileExchange } from './AtomicTextFileStore';", "import { NioFileExchange } from './AtomicTextFileStore.ts';")
    .replace("from '@kit.CoreFileKit'", "from './fs-shim.ts'")
    .replace("from '@kit.ArkTS'", "from './ark-util-shim.ts'")
    .replace("from './AtomicTextFileStore'", "from './AtomicTextFileStore.ts'");
  writeFileSync(join(OUT, relative.split('/').pop().replace(/\.ets$/, '.ts')), text);
}
cpSync(join(REPO_ROOT, 'cases/help-atomic-text-file-store/fs-shim.ts'), join(OUT, 'fs-shim.ts'));
cpSync(join(CASE_DIR, 'ark-util-shim.ts'), join(OUT, 'ark-util-shim.ts'));
cpSync(join(CASE_DIR, 'replay.ts'), join(OUT, 'replay.ts'));
const child = spawnSync(process.execPath, ['--no-warnings', join(OUT, 'replay.ts')], { cwd: REPO_ROOT, encoding: 'utf8' });
if (child.status !== 0) {
  process.stderr.write('replay 失败: ' + String(child.stderr || '').slice(0, 900) + '\n');
  process.exit(1);
}
process.stdout.write(String(child.stdout || '').trim() + '\n');
