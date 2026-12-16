#!/usr/bin/env node
// cases/manga-page-source-extract/prepare.mjs
//
// 作用：
//   1) 断言本 case 的岗位产品代码真身没变（sha256 逐文件比对，变了即 fail-closed 退 2）；
//   2) 把 oracle golden 冻结到 cases/manga-page-source-extract/golden.json（先经 gen-golden 两次稳定性校验）。
//
// 只读产品树 + 写 cases/ 与 out/ 下本 case 路径，不碰任何别人的文件。

import { createHash } from 'node:crypto';
import { copyFileSync, existsSync, mkdirSync, readFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const caseDir = dirname(fileURLToPath(import.meta.url));
const repoRoot = resolve(caseDir, '../..');

/** 岗位产品代码真身（转写面）与期望 sha256（2026-12-15 #375 后基线，见 README §固定产物）。 */
const PRODUCTS = [
  ['entry/src/main/ets/data/repository/manga/MangaChapterPageLoader.ets',
   'f868bb79b0b9b9d74edefe87916406496b7be15634a0d8d08c50492c683edf7f'],
  ['entry/src/main/ets/service/source/engine/Utils.ets',
   'c4ecd9e22f6365c5389d3d9c1d3d9ffc572aa89043638d3331a2f44c2ed40137'],
];

function fail(msg) {
  process.stderr.write('prepare: ' + msg + '\n');
  process.exit(2);
}

const sha256 = (buf) => createHash('sha256').update(buf).digest('hex');

for (const [rel, want] of PRODUCTS) {
  const abs = join(repoRoot, rel);
  if (!existsSync(abs)) fail('产品文件缺失: ' + rel);
  const got = sha256(readFileSync(abs));
  if (got !== want) fail('产品文件已变: ' + rel + ' 实际 ' + got + ' 期望 ' + want);
}

const frozen = join(caseDir, 'golden.json');
const generated = join(repoRoot, 'out/case/manga-page-source-extract/golden/golden.json');
if (!existsSync(generated)) fail('缺 gen-golden 产物 ' + generated + '（先跑 golden stage）');
const genText = readFileSync(generated, 'utf8');
JSON.parse(genText);
if (existsSync(frozen)) {
  const old = readFileSync(frozen, 'utf8');
  if (old !== genText) {
    process.stdout.write('prepare: golden.json 与 oracle 产物不一致，已重新冻结\n');
  }
}
mkdirSync(caseDir, { recursive: true });
copyFileSync(generated, frozen);
process.stdout.write('prepare: 产品 sha 2/2 一致；golden 冻结 ' + sha256(Buffer.from(genText)) + '\n');
