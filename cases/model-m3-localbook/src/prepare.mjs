#!/usr/bin/env node
// cases/model-m3-localbook/src/prepare.mjs —— model 批 M-3（#664）准备：
//   1) 产品依赖显式钉（#459 钉形①）；
//   2) 上游闭包 = 5 个上游文件（pin commit git blob 读取）就位到 ${refs}/model-m3-localbook/closure，
//      边界替身（android.* / jsoup / me.ag2s.umdlib / lib/mobi / org.koin / kotlinx.coroutines 等）
//      以 stub 源码写入闭包（manual-extractions 为空，不存在闭包内预置 stub 冲突）；
//   3) 产品 5 个 .ets 按原目录树转成 .ts 放进 cases/model-m3-localbook/.tmp/tree（import 改写），
//      配合 src/replay-stubs.ts 的 __replay__/stubs.ts 供 replay 跑产品真身。
// fail-closed：产品钉漂移、pin commit 读不到、任一被测文件缺失都 exit 2。
import { copyFileSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { dirname, relative, resolve, sep } from 'node:path';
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
  process.stderr.write('prepare(model-m3-localbook): ' + message + '\n');
  process.exit(2);
}

assertProductPins({
  selfRoot: SELF_ROOT,
  caseDir: CASE_DIR,
  fail,
  pins: [
    ['entry/src/main/ets/model/localBook/BaseLocalBookParse.ets', '1c32c41b997e99040acceed1ba986daa94436edc9e1cd391f0b3273f2f2b5247'],
    ['entry/src/main/ets/model/localBook/UmdFile.ets', 'c6c6690418ba6371de831dbbee9fdfec2468c09cbd499859694771e0886d27e0'],
    ['entry/src/main/ets/model/localBook/PdfFile.ets', '7bc0befb1d0cd2c70ae381babcd2bc9df9ac931c7b997d380afa94b7784ad3c1'],
    ['entry/src/main/ets/model/localBook/MobiFile.ets', '8811e7fa26f79be186f7b04669dcd1b4b981b9acccdf582786e2054febfa2e32'],
    ['entry/src/main/ets/model/ImageProvider.ets', 'b46e8e2703ca4e39a2883ec73df3e16a29e7b07012f7d566b7891607d617e5dc'],
    ['entry/src/main/ets/model/localBook/LocalBook.ets', 'd32a68450b3a190c5897144cad790d3a72b335c5448448d5a5f6b5bb6a869b79'],
    ['entry/src/main/ets/model/localBook/LocalBookSemanticHtml.ets', '9751e17fd8f975e326bbf9d6ec8d6ba1c19491f998d5c986e79eee880511f118'],
    ['entry/src/main/ets/lib/umd/UmdBookParser.ets', '04505ae5c9df9778f99e915790f24c3360551205b48206c31efb2f33d985847c'],
    ['entry/src/main/ets/service/PdfBookParser.ets', '04dae5d676b50a06d194086491e73de0dc82082ba12872a7478766950e7fa86d'],
  ],
});

assertUpstreamPin(UPSTREAM);

const ENTRIES = [
  'app/src/main/java/io/legado/app/model/localBook/BaseLocalBookParse.kt',
  'app/src/main/java/io/legado/app/model/localBook/UmdFile.kt',
  'app/src/main/java/io/legado/app/model/localBook/PdfFile.kt',
  'app/src/main/java/io/legado/app/model/localBook/MobiFile.kt',
  'app/src/main/java/io/legado/app/model/ImageProvider.kt',
];
const refsRoot = resolve(refs);
const closure = resolve(refsRoot, 'model-m3-localbook/closure');
if (!closure.startsWith(refsRoot + '/') || !closure.endsWith('/model-m3-localbook/closure')) {
  fail('闭包路径不在 refs 下或不含 model-m3-localbook/closure: ' + closure);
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

// 边界 stub：case 自带的 Kotlin stub 写到闭包 src 下（非 upstream 路径，无覆盖冲突）
const STUB_MAP = {
  'Entities.kt': 'io/legado/app/data/entities/Entities.kt',
  'BookSource.kt': 'io/legado/app/data/entities/BookSource.kt',
  'BookExtensions.kt': 'io/legado/app/help/book/BookExtensions.kt',
  'Utils.kt': 'io/legado/app/utils/Utils.kt',
  'AppLog.kt': 'io/legado/app/constant/AppLog.kt',
  'R.kt': 'io/legado/app/R.kt',
  'Exception.kt': 'io/legado/app/exception/NoStackTraceException.kt',
  'AndroidGraphics.kt': 'android/graphics/Bitmap.kt',
  'AndroidPdf.kt': 'android/graphics/pdf/PdfRenderer.kt',
  'AndroidOs.kt': 'android/os/ParcelFileDescriptor.kt',
  'AndroidUri.kt': 'android/net/Uri.kt',
  'AndroidUtil.kt': 'android/util/Size.kt',
  'AndroidContent.kt': 'android/content/Context.kt',
  'AndroidResources.kt': 'android/content/res/Resources.kt',
  'AppCtx.kt': 'splitties/init/AppCtx.kt',
  'AndroidxCore.kt': 'androidx/core/graphics/Bitmap.kt',
  'LruCache.kt': 'androidx/collection/LruCache.kt',
  'UmdDomain.kt': 'me/ag2s/umdlib/domain/UmdBook.kt',
  'UmdReader.kt': 'me/ag2s/umdlib/umd/UmdReader.kt',
  'Jsoup.kt': 'org/jsoup/Jsoup.kt',
  'Nodes.kt': 'org/jsoup/nodes/Element.kt',
  'Select.kt': 'org/jsoup/select/Elements.kt',
  'MobiEntities.kt': 'io/legado/app/lib/mobi/entities/TOC.kt',
  'Mobi.kt': 'io/legado/app/lib/mobi/MobiBook.kt',
  'LocalBookStub.kt': 'io/legado/app/model/localBook/LocalBookStub.kt',
  'ReaderPlatform.kt': 'io/legado/app/feature/reader/core/source/ReaderLocalPresentation.kt',
  'ReaderPlatformResolver.kt': 'io/legado/app/feature/reader/platform/ReaderLocalPresentationResolver.kt',
  'Settings.kt': 'io/legado/app/help/config/Settings.kt',
  'Gateways.kt': 'io/legado/app/domain/gateway/Gateways.kt',
  'Koin.kt': 'org/koin/core/context/Koin.kt',
  'Coroutines.kt': 'kotlinx/coroutines/Coroutines.kt',
  'ParagraphBubbleRenderer.kt': 'io/legado/app/model/ParagraphBubbleRenderer.kt',
};
for (const [name, rel] of Object.entries(STUB_MAP)) {
  const src = resolve(CASE_DIR, 'stubs', name);
  if (!existsSync(src)) fail('stub 缺失：' + name);
  const dst = resolve(closure, 'src/main/java', rel);
  mkdirSync(dirname(dst), { recursive: true });
  copyFileSync(src, dst);
}
copyFileSync(resolve(CASE_DIR, 'harness/Main.kt'), resolve(closure, 'Main.kt'));

// 产品 .ets -> .ts 重放树
const tree = resolve(CASE_DIR, '.tmp/tree');
rmSync(resolve(CASE_DIR, '.tmp'), { recursive: true, force: true });
mkdirSync(resolve(tree, '__replay__'), { recursive: true });
copyFileSync(resolve(CASE_DIR, 'src/replay-stubs.ts'), resolve(tree, '__replay__/stubs.ts'));
const STUB_SPECS = new Set([
  '@kit.CoreFileKit', '@kit.ImageKit',
  '../../data/entities/Book', '../../data/entities/BookChapter',
  '../data/entities/Book', '../data/entities/BookSource',
  '../../utils/AppLog', '../../utils/FileUtils', '../../utils/HtmlFormatter',
  '../../lib/umd/UmdStore', '../../lib/umd/UmdZlib',
  './LocalBook', './LocalBookSemanticHtml',
  '../../service/localBook/import/ImportFiles', '../../service/PdfPageCount',
  '../../lib/mobi/KF6Book', '../../lib/mobi/KF8Book', '../../lib/mobi/MobiBook', '../../lib/mobi/MobiReader',
  '../../lib/mobi/entities/TOC', '../../lib/mobi/entities/KF6Section', '../../lib/mobi/entities/KF8Section',
  '../../lib/mobi/entities/KF8Pos', '../../lib/mobi/entities/MobiMetadata',
  '../../lib/jsoup/Dom',
  './localBook/PdfFile', './localBook/MobiFile', './localBook/LocalBookSemanticHtml',
]);
function relFrom(fromAbs, toAbs) {
  let rel = relative(dirname(fromAbs), toAbs).split(sep).join('/');
  if (!rel.startsWith('.')) rel = './' + rel;
  return rel;
}
function toRunnable(text, srcAbs, dstAbs) {
  return text.replace(/^import \{([^}]+)\} from '([^']+)';$/gm, (line, names, spec) => {
    let target;
    if (spec === './BaseLocalBookParse') {
      target = resolve(tree, 'entry/src/main/ets/model/localBook/BaseLocalBookParse.ts');
      return 'import type {' + names + '} from ' + JSON.stringify(relFrom(dstAbs, target)) + ';';
    }
    if (STUB_SPECS.has(spec)) {
      target = resolve(tree, '__replay__/stubs.ts');
      return 'import {' + names + '} from ' + JSON.stringify(relFrom(dstAbs, target)) + ';';
    }
    if (spec.startsWith('.')) {
      target = resolve(dirname(srcAbs), spec.replace(/\.ets$/, '') + '.ets').replace(/\.ets$/, '.ts');
      return 'import {' + names + '} from ' + JSON.stringify(relFrom(dstAbs, target)) + ';';
    }
    return line;
  });
}
const PRODUCTS = [
  'entry/src/main/ets/model/localBook/BaseLocalBookParse.ets',
  'entry/src/main/ets/model/localBook/UmdFile.ets',
  'entry/src/main/ets/model/localBook/PdfFile.ets',
  'entry/src/main/ets/model/localBook/MobiFile.ets',
  'entry/src/main/ets/model/ImageProvider.ets',
];
for (const rel of PRODUCTS) {
  const srcAbs = resolve(SELF_ROOT, rel);
  if (!existsSync(srcAbs)) fail('被测产品文件缺失：' + rel);
  const dstAbs = resolve(tree, rel.replace(/\.ets$/, '.ts'));
  mkdirSync(dirname(dstAbs), { recursive: true });
  writeFileSync(dstAbs, toRunnable(readFileSync(srcAbs, 'utf8'), srcAbs, dstAbs), 'utf8');
}

process.stdout.write(JSON.stringify({
  ok: true,
  closure,
  closureFiles: copied.length,
  closureBytes: copied.reduce((n, c) => n + c.bytes, 0),
  stubs: Object.keys(STUB_MAP).length,
  productPins: 9,
  tree,
  treeFiles: PRODUCTS.length + 1,
}) + '\n');
