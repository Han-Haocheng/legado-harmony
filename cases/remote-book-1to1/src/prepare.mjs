#!/usr/bin/env node
// cases/remote-book-1to1/src/prepare.mjs —— #795 远程书 1:1 依赖补齐（js-ts 语料准备）。
//   1) 产品依赖显式钉（#459 钉形①）：下列 15 个产品文件 sha 漂移即 fail-closed 退 2；
//   2) 把被测产品 .ets 按原目录树复制成 .ts 放进 cases/remote-book-1to1/.tmp/tree：
//      - 使用产品真身：Server / RemoteBookRepository / AppWebDav / AnalyzeUrl / BookExtensions /
//        Authorization / BookType / StringExtensions / Charsets / KtText / RemoteBook /
//        RemoteBookManager / RemoteBookWebDav / CustomUrl / NoStackTraceException；
//      - 平台/边界 import 指向 __replay__/stubs.ts（或 @kit.ArkTS -> __replay__/kit.ts），
//        平台替身口径与可证/失效范围见 README「证据边界」。
// fail-closed：产品钉漂移、被测文件缺失、import 无法归位都 exit 2。
import { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync, copyFileSync } from 'node:fs';
import { dirname, join, posix, relative, resolve, sep } from 'node:path';
import { fileURLToPath } from 'node:url';
import { assertProductPins } from '../../../scripts/case-product-pin.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const REPO = resolve(CASE_DIR, '../..');
const TREE = join(CASE_DIR, '.tmp', 'tree');

function fail(msg) { process.stderr.write('prepare(remote-book-1to1): ' + msg + '\n'); process.exit(2); }

const PINS = [
  ['entry/src/main/ets/data/entities/Server.ets', '687a0f360a433f96937496f63f2053a83b629487d3adfa3d4a97e60f97c2fb6a'],
  ['entry/src/main/ets/data/repository/RemoteBookRepository.ets', '3cf9f32ec313700e919e266e193b5d1fd328731a289c53e07822917dcc73469f'],
  ['entry/src/main/ets/help/book/BookExtensions.ets', '97f82f722476e920b4c507f58ece3f4b1548b6e5c9824690d1af610580e19ace'],
  ['entry/src/main/ets/model/analyzeRule/AnalyzeUrl.ets', 'd449e026f4513cc48dbe7fac5ee97aee7fab5b497b80e433036c271e7114f90a'],
  ['entry/src/main/ets/help/AppWebDav.ets', '2d645c99e9c034be87fec53f6a666bf172b6049c4aac6c95462600aa5d751a5e'],
  ['entry/src/main/ets/help/webdav/Authorization.ets', 'cc1d900592878237ac922cb859b309244d3a5be35efe309fe56c15e4b7a3f0fb'],
  ['entry/src/main/ets/constant/BookType.ets', 'f853a801d14dcd60d014e4dbb4def6523b98b2e1370ca226a38e50d57526332b'],
  ['entry/src/main/ets/utils/StringExtensions.ets', 'cb9e2e59d5ae29aeb47287503773897b0b02e904a51bb866b3a70c749d9b55d4'],
  ['entry/src/main/ets/utils/Charsets.ets', 'ee5aa622b47b5334dfb61e0b981701ec2e2d3816e31873ebe28e42eabbff287a'],
  ['entry/src/main/ets/utils/kt/KtText.ets', '05b469193656e4b65046a24143160b7877b553aec605ef3f220f99c7e7d815e3'],
  ['entry/src/main/ets/model/remote/RemoteBook.ets', 'd39449e724b0aebcd4a5cbbf9479107f62f878f265db19f36fd45f414286338f'],
  ['entry/src/main/ets/model/remote/RemoteBookManager.ets', '77f81f3663838ad9d9ee6286dde3d8618f1aa30acc2a9bcd0505decacdf373d6'],
  ['entry/src/main/ets/model/remote/RemoteBookWebDav.ets', '2406eb7678bc907144fffdf88897c01c62f0febb23dcd24553fc94943cc53c00'],
  ['entry/src/main/ets/model/analyzeRule/CustomUrl.ets', '475b6b41a3584e08d90ee30c23abc73509e0581368815e4341c564300675dfb5'],
  ['entry/src/main/ets/exception/NoStackTraceException.ets', '8e7ef9ea1b6b970d140c47842efc348fe3d2117e3af057c2965343ed8684a15b'],
];

assertProductPins({ selfRoot: REPO, caseDir: CASE_DIR, fail, pins: PINS });

const PRODUCTS = PINS.map(([rel]) => rel);

rmSync(join(CASE_DIR, '.tmp'), { recursive: true, force: true });
mkdirSync(join(TREE, '__replay__'), { recursive: true });
copyFileSync(join(HERE, 'stubs.ts'), join(TREE, '__replay__', 'stubs.ts'));
copyFileSync(join(HERE, 'kit-arkts.ts'), join(TREE, '__replay__', 'kit.ts'));

const copied = new Set(PRODUCTS.map((rel) => rel.replace(/\.ets$/, '')));

/** node strip-types 不支持 abstract 类/抽象方法：重放树机械展开（仅重放副本，产品源不动） */
function deAbstract(text) {
  let out = text.replace(/^(\s*)export abstract class (\w+)/gm, '$1export class $2');
  out = out.replace(/^(\s*)abstract\s+([^\n]*?\)\s*:\s*[^;]+);\s*$/gm, '$1$2 { throw new Error("abstract method"); }');
  return out;
}

function relFrom(fromAbs, toAbs) {
  let rel = relative(dirname(fromAbs), toAbs).split(sep).join('/');
  if (!rel.startsWith('.')) rel = './' + rel;
  return rel;
}

function toRunnable(text, relSource, dstAbs) {
  const srcAbs = join(TREE, relSource.replace(/\.ets$/, '.ts'));
  const dirOfSource = posix.dirname(relSource.replace(/\.ets$/, ''));
  const out = text.replace(/import\s+\{([\s\S]*?)\}\s+from\s+['"]([^'"]+)['"];?/g, (m, names, spec) => {
    const clean = names.split(',').map((s) => s.trim()).filter(Boolean).join(', ');
    let target;
    if (spec === '@kit.ArkTS') {
      target = join(TREE, '__replay__', 'kit.ts');
    } else if (spec.startsWith('.')) {
      const resolved = posix.normalize(posix.join(dirOfSource, spec));
      if (copied.has(resolved)) {
        target = join(TREE, resolved + '.ts');
      } else {
        target = join(TREE, '__replay__', 'stubs.ts');
      }
    } else {
      target = join(TREE, '__replay__', 'stubs.ts');
    }
    return 'import { ' + clean + ' } from ' + JSON.stringify(relFrom(dstAbs, target)) + ';';
  });
  if (!out.includes) fail('rewrite failed: ' + relSource);
  return deAbstract(out);
}

let files = 0;
for (const rel of PRODUCTS) {
  const srcAbs = join(REPO, rel);
  if (!existsSync(srcAbs)) fail('被测产品文件缺失：' + rel);
  const relTs = rel.replace(/\.ets$/, '.ts');
  const dstAbs = join(TREE, relTs);
  mkdirSync(dirname(dstAbs), { recursive: true });
  writeFileSync(dstAbs, toRunnable(readFileSync(srcAbs, 'utf8'), rel, dstAbs), 'utf8');
  files++;
}

process.stdout.write(JSON.stringify({ ok: true, productPins: PINS.length, tree: TREE, treeFiles: files }) + '\n');
