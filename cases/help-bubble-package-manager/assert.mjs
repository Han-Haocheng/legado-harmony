#!/usr/bin/env node
// help-bubble-package-manager：无 golden，判据是「状态转移 / 文件树 / 失败回滚」可断言。
// 把产品 .ets 复制成 .ts，只换平台 import（kit → 垫片、DI → app-shim、BubbleSettings → settings-stub），再跑 scenarios.ts。
import { cpSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const CASE_DIR = dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = resolve(CASE_DIR, '../..');
const OUT = join(REPO_ROOT, 'out/help-bubble-package-manager');
const ETS = join(REPO_ROOT, 'entry/src/main/ets/help');

const PRODUCTS = [
  ['config/BubblePackageManager.ets', 'BubblePackageManager.ts', [
    ["'@kit.CoreFileKit'", "'./fs-shim.ts'"],
    ["'@kit.ArkTS'", "'./ark-util-shim.ts'"],
    ["'../../di/AppModule'", "'./app-shim.ts'"],
    ["'../webdav/WebDavUtils'", "'./WebDavUtils.ts'"],
    ["'../../utils/StringExtensions'", "'./StringExtensions.ts'"],
    ["'../http/Zlib'", "'./Zlib.ts'"],
    ["'./AtomicTextFileStore'", "'./AtomicTextFileStore.ts'"],
    ["'./BubbleDirectoryTransaction'", "'./BubbleDirectoryTransaction.ts'"],
    ["'./BubblePackageArchive'", "'./BubblePackageArchive.ts'"],
    ["'./BubbleSettings'", "'./settings-stub.ts'"],
    ["'./PackageResource'", "'./PackageResource.ts'"],
    ["'./BubbleSvgPolicy'", "'./BubbleSvgPolicy.ts'"],
  ]],
  ['config/AtomicTextFileStore.ets', 'AtomicTextFileStore.ts', [["'@kit.CoreFileKit'", "'./fs-shim.ts'"]]],
  ['config/BubbleDirectoryTransaction.ets', 'BubbleDirectoryTransaction.ts', [
    ["'@kit.CoreFileKit'", "'./fs-shim.ts'"],
    ["'@kit.ArkTS'", "'./ark-util-shim.ts'"],
    ["'./AtomicTextFileStore'", "'./AtomicTextFileStore.ts'"],
    ["import { FileExchange, NioFileExchange } from './AtomicTextFileStore.ts';",
      "import { NioFileExchange } from './AtomicTextFileStore.ts';"],
  ]],
  ['config/BubblePackageArchive.ets', 'BubblePackageArchive.ts', [
    ["'@kit.CoreFileKit'", "'./fs-shim.ts'"],
    ["'../http/Zlib'", "'./Zlib.ts'"],
  ]],
  ['config/PackageResource.ets', 'PackageResource.ts', [["'@kit.CoreFileKit'", "'./fs-shim.ts'"]]],
  ['config/BubbleSvgPolicy.ets', 'BubbleSvgPolicy.ts', [["'./PackageResource'", "'./PackageResource.ts'"]]],
  ['http/Zlib.ets', 'Zlib.ts', []],
  ['webdav/WebDavUtils.ets', 'WebDavUtils.ts', []],
  ['../utils/StringExtensions.ets', 'StringExtensions.ts', [["from './Charsets'", "from './Charsets.ts'"], ["from './kt/KtText'", "from './KtText.ts'"]]],
  ['../utils/Charsets.ets', 'Charsets.ts', [["'@kit.ArkTS'", "'./ark-util-shim.ts'"]]],
  ['../utils/kt/KtText.ets', 'KtText.ts', []],
];

for (const [source] of PRODUCTS) {
  if (!existsSync(join(ETS, source))) {
    process.stderr.write('产品文件缺失: ' + join(ETS, source) + '\n');
    process.exit(1);
  }
}
rmSync(OUT, { recursive: true, force: true });
mkdirSync(OUT, { recursive: true });
for (const [source, target, rewrites] of PRODUCTS) {
  let content = readFileSync(join(ETS, source), 'utf8');
  for (const [from, to] of rewrites) content = content.split(from).join(to);
  // Node 的 strip-only 不支持 enum：换成等价的 const + 同名 type（两侧值不变）
  content = content.replace(/export enum BubblePackageSource \{[\s\S]*?\n\}/,
    "export const BubblePackageSource = Object.freeze({ BUILTIN: 0, LOCAL: 1 } as const);\n"
    + "export type BubblePackageSource = typeof BubblePackageSource[keyof typeof BubblePackageSource];");
  writeFileSync(join(OUT, target), content);
}
cpSync(join(REPO_ROOT, 'cases/help-atomic-text-file-store/fs-shim.ts'), join(OUT, 'fs-shim.ts'));
for (const name of ['app-shim.ts', 'settings-stub.ts', 'ark-util-shim.ts', 'scenarios.ts']) {
  cpSync(join(CASE_DIR, name), join(OUT, name));
}
const child = spawnSync(process.execPath, ['--no-warnings', join(OUT, 'scenarios.ts')], { cwd: REPO_ROOT, encoding: 'utf8' });
process.stderr.write(String(child.stderr || ''));
process.stdout.write(String(child.stdout || ''));
process.exit(child.status === null ? 1 : child.status);
