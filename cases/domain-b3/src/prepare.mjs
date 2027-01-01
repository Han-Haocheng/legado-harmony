#!/usr/bin/env node
// cases/domain-b3/src/prepare.mjs —— domain 批 3（gateway 声明面 8 件）的准备阶段：
//   1) 产品依赖显式钉（#459 钉形①：成对 '<产品路径>' + '<64 位 sha256>'，判据 scripts/check-case-pin-drift.mjs）；
//   2) 上游闭包 = 显式 11 文件（8 目标 gateway + BookDictionary/DictPair 所在 TranslationModels + ReadAloudSpeechModels + WebDavBackup），
//      从 UPSTREAM.lock 的 pin commit 用 git show 读 blob，就位到 ${refs}/domain-b3/closure（不跑 extract-closure）；
//   3) 产品 .ets 按原目录树转成 .ts 放进 cases/domain-b3/.tmp/tree（8 个网关源码供声明面解析 + TranslationModels 供运行时对照）；
//   4) 结构守卫（§5.1 替换即删除）：7 个 usecase 不再内联同名网关接口，改 import canonical 路径；BookDictionary 只在 TranslationModels 定义。
// fail-closed：产品钉漂移、pin commit 读不到、被测文件缺失、内联副本复活都 exit 2。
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
  process.stderr.write('prepare(domain-b3): ' + message + '\n');
  process.exit(2);
}

// 0) 产品依赖显式钉（先于任何写操作）。
assertProductPins({
  selfRoot: SELF_ROOT,
  caseDir: CASE_DIR,
  fail,
  pins: [
    ['entry/src/main/ets/domain/gateway/BookSearchGateway.ets', '5223e8247f0fea8745b2ecc1457f8b71b801d24023f4e3928eea9f27c43b1bf3'],
    ['entry/src/main/ets/domain/gateway/ChapterSpeechGateway.ets', 'ed500dc6265d7f67a351c9e44603ebd667120d52cb24746fb0a25fcc8d800172'],
    ['entry/src/main/ets/domain/gateway/DictionaryGateway.ets', '010f044eca97953288f86f4bae6916e779bebb17086c1d685eedce5df82e5d29'],
    ['entry/src/main/ets/domain/gateway/ExploreBooksGateway.ets', '4b8c021abf9933ffe3d4603feb6d2d1082b6f7085f0e7ad9e890e19b192c6a0c'],
    ['entry/src/main/ets/domain/gateway/MangaReaderSessionFactory.ets', 'c962c9c2f3c75d6476f1998e8a0705e2155bdcaa5d17a5467db7606c0bb58a74'],
    ['entry/src/main/ets/domain/gateway/ReadAloudVoiceGateway.ets', 'e35ee1b1f8666def96e69e50c5d2d1995eedc639a09d2aaa3b20286ea025d016'],
    ['entry/src/main/ets/domain/gateway/TranslationCacheGateway.ets', '99b92afebe8c7dbac969d705e3f3b81db98177fce8752963c08839eaa6dd1c22'],
    ['entry/src/main/ets/domain/gateway/WebDavBackupGateway.ets', 'faef394385d2ac0de9ecc77624186d9299f4b7146fd56e48e5c245e66bfcaaea'],
    ['entry/src/main/ets/domain/model/TranslationModels.ets', 'afe21af0496e110d5022b8f4f6d19e3f6f510c19c278eecf53225dd66f9fd63c'],
    ['entry/src/main/ets/domain/usecase/SearchBooksUseCase.ets', '5fce861b78a5fd95bdd60530e293dc20e48c6bffb5734fd8d8b8485148bf009d'],
    ['entry/src/main/ets/domain/usecase/AnalyzeChapterSpeechUseCase.ets', 'e97d98aa6040536efd3236679ffa220680d301b054ed93f3eb145b65623eecc9'],
    ['entry/src/main/ets/domain/usecase/RefineSpeechWithAiUseCase.ets', 'bf1465b42e842b308a10a6c08d382708fb31cb1925718d1c778db8573fd8dd8e'],
    ['entry/src/main/ets/domain/usecase/ExploreBooksUseCase.ets', '980b47df5f295f0f768a10b7a7315824f924eff76ab256186c56c161cbd052ca'],
    ['entry/src/main/ets/domain/usecase/TranslateChapterUseCase.ets', '670e3fae53397155c2d815973706abb7605e707eb5f578d4b1460772f3bebf0a'],
    ['entry/src/main/ets/domain/usecase/SyncReadAloudVoicesUseCase.ets', '7f9680ca0603aec1c30d4a6cf345ab2af258df2622ce7640ae1943e66e2d4f1a'],
    ['entry/src/main/ets/domain/usecase/SyncHttpTtsCatalogUseCase.ets', '721fde669eac53529fd91b19451aab9f5473db297dec68d0254b356ea32abdf6'],
    ['entry/src/main/ets/domain/usecase/WebDavBackupUseCase.ets', '50bd220d83698f166f6ad744085cfc58f8a73864166a219ef82fff0289cf6c33'],
    ['entry/src/main/ets/data/repository/DictionaryRepositoryImpl.ets', '324441007f3193f5cb972478cfd9da708beea809530d5ac7f7eb6aa8578b5a49'],
    ['entry/src/main/ets/data/repository/WebDavBackupRepository.ets', '66facee2f6324a9f5981d2b45c04a993f4192b0f8b8cdf1b729a54902215c2d1'],
    ['entry/src/main/ets/data/repository/ExploreRepository.ets', '24f371e1fbe4882737a7991656eaeb05291112ac69430c36d7eb0ce2f24de7df'],
    ['entry/src/main/ets/data/repository/ReadAloudVoiceRepositoryImpl.ets', '0b90de3fbaf2b0dad18535d828f0ead53e868446f15a6cdd14ab0ce3f384a2c3'],
  ],
});

// 1) 上游 pin 校验（静态读 UPSTREAM.lock files: 清单），先于第一个写操作。
assertUpstreamPin(UPSTREAM);

// 2) 上游闭包：11 文件，全部按 pin commit 的 git blob 读取（与上游工作副本 HEAD 解耦）。
const ENTRIES = [
  'app/src/main/java/io/legado/app/domain/gateway/BookSearchGateway.kt',
  'app/src/main/java/io/legado/app/domain/gateway/ChapterSpeechGateway.kt',
  'app/src/main/java/io/legado/app/domain/gateway/DictionaryGateway.kt',
  'app/src/main/java/io/legado/app/domain/gateway/ExploreBooksGateway.kt',
  'app/src/main/java/io/legado/app/domain/gateway/MangaReaderSessionFactory.kt',
  'app/src/main/java/io/legado/app/domain/gateway/ReadAloudVoiceGateway.kt',
  'app/src/main/java/io/legado/app/domain/gateway/WebDavBackupGateway.kt',
  'app/src/main/java/io/legado/app/domain/gateway/TranslationCacheGateway.kt',
  'app/src/main/java/io/legado/app/domain/model/TranslationModels.kt',
  'app/src/main/java/io/legado/app/domain/model/readaloud/ReadAloudSpeechModels.kt',
  'app/src/main/java/io/legado/app/domain/model/WebDavBackup.kt',
];
const refsRoot = resolve(refs);
const closure = resolve(refsRoot, 'domain-b3/closure');
if (!closure.startsWith(refsRoot + '/') || !closure.endsWith('/domain-b3/closure')) {
  fail('闭包路径不在 refs 下或不含 domain-b3/closure: ' + closure);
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

// 3) 产品 .ets -> .ts 语料树（cases/domain-b3/.tmp/tree，gitignored）。
const tree = resolve(CASE_DIR, '.tmp/tree');
rmSync(resolve(CASE_DIR, '.tmp'), { recursive: true, force: true });
const PRODUCT_FILES = [
  'entry/src/main/ets/domain/gateway/BookSearchGateway.ets',
  'entry/src/main/ets/domain/gateway/ChapterSpeechGateway.ets',
  'entry/src/main/ets/domain/gateway/DictionaryGateway.ets',
  'entry/src/main/ets/domain/gateway/ExploreBooksGateway.ets',
  'entry/src/main/ets/domain/gateway/MangaReaderSessionFactory.ets',
  'entry/src/main/ets/domain/gateway/ReadAloudVoiceGateway.ets',
  'entry/src/main/ets/domain/gateway/TranslationCacheGateway.ets',
  'entry/src/main/ets/domain/gateway/WebDavBackupGateway.ets',
  'entry/src/main/ets/domain/model/TranslationModels.ets',
];
function toRunnable(text) {
  return text.replace(/^import \{ ([^}]+) \} from '([^']+)';$/gm, (line, names, spec) => {
    const next = spec.endsWith('.ets') ? spec.replace(/\.ets$/, '.ts') : (spec.startsWith('.') ? spec + '.ts' : spec);
    return "import { " + names + " } from '" + next + "';";
  });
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

// 4) 结构守卫（§5.1 替换即删除）：内联网关接口不得复活，消费者改 import canonical 路径。
const REMOVED_INLINE = [
  ['entry/src/main/ets/domain/usecase/SearchBooksUseCase.ets', 'BookSearchGateway'],
  ['entry/src/main/ets/domain/usecase/AnalyzeChapterSpeechUseCase.ets', 'ChapterSpeechGateway'],
  ['entry/src/main/ets/domain/usecase/TranslateChapterUseCase.ets', 'DictionaryGateway'],
  ['entry/src/main/ets/domain/usecase/TranslateChapterUseCase.ets', 'TranslationCacheGateway'],
  ['entry/src/main/ets/domain/usecase/ExploreBooksUseCase.ets', 'ExploreBooksGateway'],
  ['entry/src/main/ets/domain/usecase/SyncReadAloudVoicesUseCase.ets', 'ReadAloudVoiceGateway'],
  ['entry/src/main/ets/domain/usecase/WebDavBackupUseCase.ets', 'WebDavBackupGateway'],
];
for (const [rel, iface] of REMOVED_INLINE) {
  const from = resolve(SELF_ROOT, rel);
  if (!existsSync(from)) { fail('守卫文件缺失：' + rel); continue; }
  const text = readFileSync(from, 'utf8');
  if (new RegExp('^export\\s+interface\\s+' + iface + '\\b', 'm').test(text)) {
    fail('内联网关接口仍在（§5.1 替换即删除）：' + rel + ' # ' + iface);
  }
}
const REQUIRED_IMPORTS = [
  ['entry/src/main/ets/domain/usecase/SearchBooksUseCase.ets', '../gateway/BookSearchGateway'],
  ['entry/src/main/ets/domain/usecase/AnalyzeChapterSpeechUseCase.ets', '../gateway/ChapterSpeechGateway'],
  ['entry/src/main/ets/domain/usecase/RefineSpeechWithAiUseCase.ets', '../gateway/ChapterSpeechGateway'],
  ['entry/src/main/ets/domain/usecase/TranslateChapterUseCase.ets', '../gateway/DictionaryGateway'],
  ['entry/src/main/ets/domain/usecase/TranslateChapterUseCase.ets', '../gateway/TranslationCacheGateway'],
  ['entry/src/main/ets/domain/usecase/ExploreBooksUseCase.ets', '../gateway/ExploreBooksGateway'],
  ['entry/src/main/ets/domain/usecase/SyncReadAloudVoicesUseCase.ets', '../gateway/ReadAloudVoiceGateway'],
  ['entry/src/main/ets/domain/usecase/WebDavBackupUseCase.ets', '../gateway/WebDavBackupGateway'],
];
for (const [rel, spec] of REQUIRED_IMPORTS) {
  const text = readFileSync(resolve(SELF_ROOT, rel), 'utf8');
  if (!text.includes("from '" + spec + "'")) {
    fail('消费者未 import canonical 网关：' + rel + ' 需要 ' + spec);
  }
}
const translationModels = readFileSync(resolve(SELF_ROOT, 'entry/src/main/ets/domain/model/TranslationModels.ets'), 'utf8');
if (!/^export\s+class\s+BookDictionary\b/m.test(translationModels)) {
  fail('BookDictionary 未归位 domain/model/TranslationModels.ets');
}
const dictRepo = readFileSync(resolve(SELF_ROOT, 'entry/src/main/ets/data/repository/DictionaryRepositoryImpl.ets'), 'utf8');
if (/^export\s+class\s+BookDictionary\b/m.test(dictRepo)) {
  fail('DictionaryRepositoryImpl.ets 仍就地声明 BookDictionary（§5.1 替换即删除）');
}

process.stdout.write(JSON.stringify({
  ok: true,
  closure,
  closureFiles: copied.length,
  closureBytes: copied.reduce((n, c) => n + c.bytes, 0),
  productPins: 21,
  tree,
  treeFiles: written.length,
  guards: { removedInline: REMOVED_INLINE.length, requiredImports: REQUIRED_IMPORTS.length, bookDictionary: true },
}) + '\n');
