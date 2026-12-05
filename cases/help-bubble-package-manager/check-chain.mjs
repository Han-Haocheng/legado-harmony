#!/usr/bin/env node
// 收口判据（静态可复算）：BubbleConfigScreen → BubblePackageManager → 五件依赖的 import 链，
// 且屏幕文件里不再出现「未移植」占位。任一不满足 exit 1。
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';

const ROOT = resolve(import.meta.dirname, '../..');
const read = (p) => readFileSync(resolve(ROOT, p), 'utf8');

const CHAIN = [
  ['entry/src/main/ets/ui/config/bubbleConfig/BubbleConfigScreen.ets', 'help/config/BubblePackageManager'],
  ['entry/src/main/ets/help/config/BubblePackageManager.ets', './AtomicTextFileStore'],
  ['entry/src/main/ets/help/config/BubblePackageManager.ets', './BubbleDirectoryTransaction'],
  ['entry/src/main/ets/help/config/BubblePackageManager.ets', './PackageResource'],
  ['entry/src/main/ets/help/config/BubblePackageManager.ets', './BubbleSvgPolicy'],
  ['entry/src/main/ets/help/config/BubblePackageManager.ets', './BubblePackageArchive'],
  ['entry/src/main/ets/help/config/BubblePackageManager.ets', './BubbleSettings'],
  ['entry/src/main/ets/help/config/BubbleSvgPolicy.ets', './PackageResource'],
  ['entry/src/main/ets/help/config/BubbleDirectoryTransaction.ets', './AtomicTextFileStore'],
];

const failures = [];
for (const [file, specifier] of CHAIN) {
  const content = read(file);
  if (!content.includes(specifier)) {
    failures.push(file + ' 缺少 import ' + specifier);
  }
}

const screen = read('entry/src/main/ets/ui/config/bubbleConfig/BubbleConfigScreen.ets');
if (screen.includes('未移植')) failures.push('BubbleConfigScreen 仍有「未移植」占位');

const placeholders = ['AtomicTextFileStore', 'BubbleDirectoryTransaction', 'PackageResource', 'BubbleSvgPolicy']
  .filter((name) => !read('entry/src/main/ets/help/config/BubblePackageManager.ets').includes('./' + name));

if (failures.length > 0) {
  process.stderr.write(failures.join('\n') + '\n');
  process.exit(1);
}
process.stdout.write(JSON.stringify({
  chainHops: CHAIN.length,
  placeholderGone: true,
  reachable: placeholders.length === 0,
}) + '\n');
