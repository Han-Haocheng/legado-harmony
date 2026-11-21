#!/usr/bin/env node
/** 从生产代码生成 ts/ 镜像（门禁跑的是 harmony/ 里的实现，不是手工副本）。 */
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { CORE, MANIFEST, mirrorPathFor, rewriteImports } from './mirror.mjs';

const OUT = join(import.meta.dirname, 'ts');
let n = 0;
for (const rel of MANIFEST) {
  const outPath = join(OUT, mirrorPathFor(rel));
  mkdirSync(dirname(outPath), { recursive: true });
  writeFileSync(outPath, rewriteImports(readFileSync(join(CORE, rel), 'utf8')));
  n++;
}
console.log('mirror files=' + n);
