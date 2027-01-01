#!/usr/bin/env node
// cases/pdf-pixel-chain/prepare.mjs —— 产品真身 sha 断言 + golden 冻结。
import { createHash } from 'node:crypto';
import { copyFileSync, existsSync, mkdirSync, readFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
const caseDir = dirname(fileURLToPath(import.meta.url));
const repoRoot = resolve(caseDir, '../..');
/** 岗位产品代码真身与期望 sha256（2026-12-15 #388 后基线，见 README §固定产物）。 */
const PRODUCTS = [
  ['entry/src/main/ets/service/PdfBookParser.ets',
   'f25fcd5f55008bd22d089aee4e4aba3b52bb416c3e9a13a90f436289d0d77528'],
  ['entry/src/main/ets/model/localBook/PdfFile.ets',
   '7bc0befb1d0cd2c70ae381babcd2bc9df9ac931c7b997d380afa94b7784ad3c1'],
];
function fail(msg) { process.stderr.write('prepare: ' + msg + '\n'); process.exit(2); }
const sha256 = (buf) => createHash('sha256').update(buf).digest('hex');
for (const [rel, want] of PRODUCTS) {
  const abs = join(repoRoot, rel);
  if (!existsSync(abs)) fail('产品文件缺失: ' + rel);
  const got = sha256(readFileSync(abs));
  if (got !== want) fail('产品文件已变: ' + rel + ' 实际 ' + got + ' 期望 ' + want);
}
const frozen = join(caseDir, 'golden.json');
const generated = join(repoRoot, 'out/case/pdf-pixel-chain/golden/golden.json');
if (!existsSync(generated)) fail('缺 gen-golden 产物 ' + generated + '（先跑 golden stage）');
const genText = readFileSync(generated, 'utf8');
JSON.parse(genText);
mkdirSync(caseDir, { recursive: true });
copyFileSync(generated, frozen);
process.stdout.write('prepare: 产品 sha 1/1 一致；golden 冻结 ' + sha256(Buffer.from(genText)) + '\n');
