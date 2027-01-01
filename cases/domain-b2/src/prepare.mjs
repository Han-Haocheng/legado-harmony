#!/usr/bin/env node
// cases/domain-b2/src/prepare.mjs —— domain 批 2 的准备阶段：
//   1) 产品依赖显式钉（#459 钉形①：成对 ['<产品路径>', '<64 位 sha256>']，判据 scripts/check-case-pin-drift.mjs）；
//   2) 上游闭包 = 6 目标 + 8 个 Manga/BookContentProcess 直接依赖（真身来自 pin commit 的 git blob），
//      就位到 ${refs}/domain-b2/closure；外部库与边界类型经 manual-extractions.json 内联 stub 注入；
//   3) 把产品 .ets 按原目录树转成 .ts 放进 cases/domain-b2/.tmp/tree（补 import .ts 后缀 + 枚举展开），
//      供 src/scenarios.ts 直接跑产品真身（ETS 语义等价，不是 ArkTS 运行时等价）。
// fail-closed：产品钉漂移、pin commit 读不到、任一被测文件缺失都 exit 2。
import { copyFileSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { assertProductPins } from '../../../scripts/case-product-pin.mjs';
import { assertUpstreamPin } from '../../../scripts/upstream-pin.mjs';
import { caseRefs } from '../../../scripts/case-refs.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const SELF_ROOT = resolve(CASE_DIR, '../..');
const args = process.argv.slice(2);
const refsIdx = args.indexOf('--refs');
const refs = caseRefs(refsIdx >= 0 ? args[refsIdx + 1] : undefined);
const UPSTREAM = process.env.APK2HAP_UPSTREAM_ROOT ?? '/mnt/d/Project/legado-with-MD3';
const UPSTREAM_PIN = '2e2c63c3a7d2786719919fd0b11a197af9cf29bd';

function fail(message) {
  process.stderr.write('prepare(domain-b2): ' + message + '\n');
  process.exit(2);
}

// 0) 产品依赖显式钉（先于任何写操作）。
assertProductPins({
  selfRoot: SELF_ROOT,
  caseDir: CASE_DIR,
  fail,
  pins: [
  ['entry/src/main/ets/domain/model/MatchMode.ets', '45d5ebdfb3f56b31e6e2d8e558851dd5b2b1057dc835958f2e1be662b63a223c'],
  ['entry/src/main/ets/domain/model/BookshelfConflict.ets', 'c87a472034487ddd640c492ca19783823a218654f061f46b9afe0a19b8f1d2a3'],
  ['entry/src/main/ets/domain/model/manga/MangaSettingsRelevance.ets', 'b0fed6ade3da2f0c71f45daedf8ab59faf03904abece0ed723a76f425766a98a'],
  ['entry/src/main/ets/domain/model/readaloud/HttpTtsCatalogDraft.ets', '084d5f57c07e46a56cb16eb8eb78bf52f37ca5b20b24fbc20f23d7adf9a165a4'],
  ['entry/src/main/ets/domain/model/readaloud/ReadAloudSpeechModels.ets', '12f130890ff17dd660e335137a0e25355fda1c24e9ab75957a82aa3d1d7f4c2e'],
  ['entry/src/main/ets/domain/model/BookContentProcessEngine.ets', 'd896fc60a5959eb4c61407fd28baf47919901efb9d1c50ce0d3e11270201c381'],
  ['entry/src/main/ets/domain/model/manga/MangaTranslation.ets', 'cd059b557ff488f89b0940b97343ec8169a8c4dd13d04621ecb6b1f4b378ec6d'],
  ['entry/src/main/ets/domain/model/manga/MangaTranslationPipeline.ets', 'b986c40a6ceb4299f68a8f7d0662c7bfc624458f4a1b73da20567051a044a140'],
  ['entry/src/main/ets/domain/model/manga/MangaInpaintEngine.ets', 'afd5babc4f041ff93b93d7438cc5a9773d51c4e83cc0d3394d8aa3ccadd626d6'],
  ['entry/src/main/ets/domain/model/manga/MangaOcrEngine.ets', '5ca76145c8dd057dec7ba7ee679beb652f433feb0630beeae4a5fe02a064e0de'],
  ['entry/src/main/ets/domain/model/manga/MangaCloudOcr.ets', 'ecb3b5e2a67f3f0ec788e445e52aaf526c33007ef9e2e7d0793c31e1f5cde5ad'],
  ['entry/src/main/ets/domain/model/manga/MangaOcrOptions.ets', '4b92f4dbfa4ca3eb37e8a8fd5045a82d82c4c308561eea1aebead722d9c5d6ad'],
  ['entry/src/main/ets/domain/model/manga/MangaAiGeometry.ets', '445a199deb47eaa40a09052cdb4b3c906b421e8d12a9907a8f5af0afd8effe16'],
  ['entry/src/main/ets/domain/model/manga/MangaAiTypesetting.ets', '8ea4f3a885064577b7e84d9915ca218911e0e05c8d07c6bc577bb0458d497fb6'],
  ['entry/src/main/ets/domain/model/manga/MangaTranslationDeps.ets', '9d9bb9e1c545055e27edbd1b4001dd174fe8c3e63598e839c3d54c88f1faa088'],
  ['entry/src/main/ets/domain/model/TranslationConstants.ets', 'c99a9675d91b67a77ecb269d108bda8cb0c508fd4de4efd44679666ae644cdb1'],
  ['entry/src/main/ets/domain/model/TranslationTargetLanguage.ets', '19af356c9eed73221465b3a0f7c2ea997cad23921934b026d8b53cc1d55e3b51'],
  ['entry/src/main/ets/domain/model/BookContentProcessModels.ets', 'f2da6015b50201a3f31c1c98165cb35714d08abe305309a1390125a992bbb2ee'],
  ['entry/src/main/ets/domain/model/TextProjection.ets', '8a3603c88a0b53837160c1486e5b7ff8db10dffa4e2c8a065a8a1a6185ceab51'],
  ['entry/src/main/ets/data/entities/BookContentProcess.ets', '58166c2aa4646b11df27d9d05a98bf31f54553f96da391dc55265325ee47ec14'],
  ],
});

// 1) 上游 pin 校验（静态读 UPSTREAM.lock files: 清单），先于第一个写操作。
assertUpstreamPin(UPSTREAM);

// 2) 上游闭包：6 目标 + 8 个直接依赖（真身）。
const ENTRIES = [
  'app/src/main/java/io/legado/app/domain/model/MatchMode.kt',
  'app/src/main/java/io/legado/app/domain/model/BookshelfConflict.kt',
  'app/src/main/java/io/legado/app/domain/model/BookContentProcessEngine.kt',
  'app/src/main/java/io/legado/app/domain/model/BookContentProcessModels.kt',
  'app/src/main/java/io/legado/app/domain/model/manga/MangaSettingsRelevance.kt',
  'app/src/main/java/io/legado/app/domain/model/manga/MangaTranslation.kt',
  'app/src/main/java/io/legado/app/domain/model/manga/MangaTranslationPipeline.kt',
  'app/src/main/java/io/legado/app/domain/model/manga/MangaInpaintEngine.kt',
  'app/src/main/java/io/legado/app/domain/model/manga/MangaOcrEngine.kt',
  'app/src/main/java/io/legado/app/domain/model/manga/MangaCloudOcr.kt',
  'app/src/main/java/io/legado/app/domain/model/manga/MangaOcrOptions.kt',
  'app/src/main/java/io/legado/app/domain/model/manga/MangaAiGeometry.kt',
  'app/src/main/java/io/legado/app/domain/model/readaloud/HttpTtsCatalogDraft.kt',
  'app/src/main/java/io/legado/app/domain/model/readaloud/ReadAloudSpeechModels.kt',
];
const refsRoot = resolve(refs);
const closure = resolve(refsRoot, 'domain-b2/closure');
if (!closure.startsWith(refsRoot + '/') || !closure.endsWith('/domain-b2/closure')) {
  fail('闭包路径不在 refs 下或不含 domain-b2/closure: ' + closure);
}
rmSync(closure, { recursive: true, force: true });
const copied = [];
for (const entry of ENTRIES) {
  const blob = spawnSync('git', ['-C', UPSTREAM, 'show', UPSTREAM_PIN + ':' + entry], { encoding: 'utf8', maxBuffer: 16 * 1024 * 1024 });
  if (blob.status !== 0) {
    fail('无法从 pin commit 读取上游文件：' + entry + '（' + String(blob.stderr || '').split('\n')[0] + '）');
  }
  const target = resolve(closure, entry);
  mkdirSync(dirname(target), { recursive: true });
  writeFileSync(target, blob.stdout, 'utf8');
  copied.push({ entry, bytes: Buffer.byteLength(blob.stdout, 'utf8') });
}
copyFileSync(resolve(CASE_DIR, 'harness/Main.kt'), resolve(closure, 'Main.kt'));

// 3) 产品 .ets -> .ts 语料树（cases/domain-b2/.tmp/tree，gitignored）。
const tree = resolve(CASE_DIR, '.tmp/tree');
rmSync(resolve(CASE_DIR, '.tmp'), { recursive: true, force: true });
const PRODUCT_FILES = [
  'entry/src/main/ets/domain/model/MatchMode.ets',
  'entry/src/main/ets/domain/model/BookshelfConflict.ets',
  'entry/src/main/ets/domain/model/manga/MangaSettingsRelevance.ets',
  'entry/src/main/ets/domain/model/readaloud/HttpTtsCatalogDraft.ets',
  'entry/src/main/ets/domain/model/readaloud/ReadAloudSpeechModels.ets',
  'entry/src/main/ets/domain/model/BookContentProcessEngine.ets',
  'entry/src/main/ets/domain/model/manga/MangaTranslation.ets',
  'entry/src/main/ets/domain/model/manga/MangaTranslationPipeline.ets',
  'entry/src/main/ets/domain/model/manga/MangaInpaintEngine.ets',
  'entry/src/main/ets/domain/model/manga/MangaOcrEngine.ets',
  'entry/src/main/ets/domain/model/manga/MangaCloudOcr.ets',
  'entry/src/main/ets/domain/model/manga/MangaOcrOptions.ets',
  'entry/src/main/ets/domain/model/manga/MangaAiGeometry.ets',
  'entry/src/main/ets/domain/model/manga/MangaAiTypesetting.ets',
  'entry/src/main/ets/domain/model/manga/MangaTranslationDeps.ets',
  'entry/src/main/ets/domain/model/TranslationConstants.ets',
  'entry/src/main/ets/domain/model/TranslationTargetLanguage.ets',
  'entry/src/main/ets/domain/model/BookContentProcessModels.ets',
  'entry/src/main/ets/domain/model/TextProjection.ets',
  'entry/src/main/ets/data/entities/BookContentProcess.ets',
];
function deEnum(text) {
  return text.replace(/export enum (\w+)\s*\{([\s\S]*?)\}/g, (match, name, body) => {
    const cleaned = body.replace(/\/\*[\s\S]*?\*\//g, '').replace(/\/\/[^\n]*/g, '');
    const parts = cleaned.split(',').map((s) => s.trim()).filter(Boolean);
    const entries = [];
    let next = 0;
    for (const part of parts) {
      const eq = part.indexOf('=');
      if (eq < 0) {
        entries.push({ key: part.trim(), value: next, numeric: true });
        next += 1;
      } else {
        const key = part.slice(0, eq).trim();
        const raw = part.slice(eq + 1).trim();
        let value;
        let numeric = false;
        if (/^'.*'$/.test(raw) || /^".*"$/.test(raw)) {
          value = raw.slice(1, -1);
        } else if (/^-?\d+$/.test(raw)) {
          value = Number(raw);
          numeric = true;
        } else {
          value = raw;
        }
        entries.push({ key, value, numeric });
        if (numeric) next = value + 1;
      }
    }
    const allNumeric = entries.every((e) => typeof e.value === 'number');
    const out = entries.map((e) => '  ' + e.key + ': ' + JSON.stringify(e.value) + ',');
    if (allNumeric) {
      for (const e of entries) out.push('  ' + JSON.stringify(e.value) + ': ' + JSON.stringify(e.key) + ',');
    }
    return 'export const ' + name + ' = {\n' + out.join('\n') + '\n};\nexport type ' + name + ' = typeof ' + name + '[keyof typeof ' + name + '];';
  });
}
function toRunnable(text) {
  const withTs = text.replace(/from\s+(['"])(\.\.?\/[^'"]+?)\1/g, (m, q, spec) => {
    let next = spec;
    if (next.endsWith('.ets')) next = next.slice(0, -4) + '.ts';
    else if (!next.endsWith('.ts')) next += '.ts';
    return 'from ' + q + next + q;
  });
  return deEnum(withTs);
}
const written = [];
for (const rel of PRODUCT_FILES) {
  const from = resolve(SELF_ROOT, rel);
  if (!existsSync(from)) fail('被测产品文件缺失：' + rel);
  const to = resolve(tree, rel.replace(/\.ets$/, '.ts'));
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, toRunnable(readFileSync(from, 'utf8')), 'utf8');
  written.push(to);
}

process.stdout.write(JSON.stringify({
  ok: true,
  closure,
  closureFiles: copied.length,
  closureBytes: copied.reduce((n, c) => n + c.bytes, 0),
  productPins: 20,
  tree,
  treeFiles: written.length,
}) + '\n');
