#!/usr/bin/env node
// cases/txt-no-toc-byte-slice/prepare.mjs —— 产品真身 sha 断言 + golden 冻结。
import { createHash } from 'node:crypto';
import { copyFileSync, existsSync, mkdirSync, readFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
const caseDir = dirname(fileURLToPath(import.meta.url));
const repoRoot = resolve(caseDir, '../..');
/** 岗位产品代码真身与期望 sha256（2026-12-15 基线）。 */
const PRODUCTS = [
  ['entry/src/main/ets/model/localBook/TextFile.ets',
   '5c936135698f3d337511742c540f546108a385c7f075a69663b5ea090fc0c38e'],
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
const generated = join(repoRoot, 'out/case/txt-no-toc-byte-slice/golden/golden.json');
if (!existsSync(generated)) fail('缺 gen-golden 产物 ' + generated + '（先跑 golden stage）');
const genText = readFileSync(generated, 'utf8');
JSON.parse(genText);
mkdirSync(caseDir, { recursive: true });
copyFileSync(generated, frozen);
process.stdout.write('prepare: 产品 sha 1/1 一致；golden 冻结 ' + sha256(Buffer.from(genText)) + '\n');
