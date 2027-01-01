#!/usr/bin/env node
// cases/model-remote-m5/src/prepare.mjs —— model 批 M-5（#678）准备：
//   1) 产品依赖显式钉（#459 钉形①）；
//   2) 上游闭包 = 9 个上游文件（pin commit git blob 读取）就位到 ${refs}/model-remote-m5/closure；
//      Kotlin 边界桩写在 case 自带 stubs/（android.* / Koin / ReadBook / BookHelp / WebDav / coroutine 等），
//      共享 Gson 桩从 cases/_shared-stubs/gson/com 原样拷入闭包；manual-extractions 为空；
//   3) 产品 11 个 .ets 按原目录树转成 .ts 放进 cases/model-remote-m5/.tmp/tree（import 改写、纯值 enum 展开），
//      配合 src/replay-stubs.ts 的 __replay__/stubs.ts 供 replay 跑产品真身。
// fail-closed：产品钉漂移、pin commit 读不到、任一被测文件缺失都 exit 2。
import { copyFileSync, cpSync, existsSync, mkdirSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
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
  process.stderr.write('prepare(model-remote-m5): ' + message + '\n');
  process.exit(2);
}

assertProductPins({
  selfRoot: SELF_ROOT,
  caseDir: CASE_DIR,
  fail,
  pins: [
    ['entry/src/main/ets/model/remote/RemoteBook.ets', 'd39449e724b0aebcd4a5cbbf9479107f62f878f265db19f36fd45f414286338f'],
    ['entry/src/main/ets/model/remote/RemoteBookManager.ets', '77f81f3663838ad9d9ee6286dde3d8618f1aa30acc2a9bcd0505decacdf373d6'],
    ['entry/src/main/ets/model/remote/RemoteBookWebDav.ets', '2406eb7678bc907144fffdf88897c01c62f0febb23dcd24553fc94943cc53c00'],
    ['entry/src/main/ets/model/ParagraphBubbleSource.ets', '3fbf2f6f6e1581d021e93ad5ac21539094812e8f42a8064d9616672269572bdb'],
    ['entry/src/main/ets/model/CacheBookModel.ets', '6207f5c4088a96dea051511bcd31d0f73a11858351be2e773f9521f120b6ee19'],
    ['entry/src/main/ets/model/analyzeRule/CustomUrl.ets', '475b6b41a3584e08d90ee30c23abc73509e0581368815e4341c564300675dfb5'],
    ['entry/src/main/ets/constant/BookType.ets', 'f853a801d14dcd60d014e4dbb4def6523b98b2e1370ca226a38e50d57526332b'],
    ['entry/src/main/ets/service/localBook/import/Models.ets', 'c9defba5dd561d661098f4f9d1dae73c89b906f8654f644b4965b7600a67bd80'],
    ['entry/src/main/ets/exception/NoStackTraceException.ets', '8e7ef9ea1b6b970d140c47842efc348fe3d2117e3af057c2965343ed8684a15b'],
    ['entry/src/main/ets/exception/ConcurrentException.ets', '5d39ed16840b412d65768c42ebc095447babe9c6d1d2c3cc8f6af3c2b5a990f6'],
    ['entry/src/main/ets/model/cache/CacheDownloadModels.ets', '6eeac905d124b3a213b4a13856a1e68dccfbd947544431fb401c33d699aa7a83'],
    ['entry/src/main/ets/model/cache/CacheDownloadQueue.ets', '923ccee52c376f1bffb7aefb9a513c7a535bed8c6d702ba4979ea035fdaa7272'],
    ['entry/src/main/ets/model/cache/CacheDownloadStateStore.ets', 'ee8aa59a976dfb46231d94aaabb385581d265106e99a3309ef13f6d872ef1a16'],
  ],
});

assertUpstreamPin(UPSTREAM);

const ENTRIES = [
  'app/src/main/java/io/legado/app/model/remote/RemoteBook.kt',
  'app/src/main/java/io/legado/app/model/remote/RemoteBookManager.kt',
  'app/src/main/java/io/legado/app/model/remote/RemoteBookWebDav.kt',
  'app/src/main/java/io/legado/app/model/ParagraphBubbleSource.kt',
  'app/src/main/java/io/legado/app/model/CacheBookModel.kt',
  'app/src/main/java/io/legado/app/model/cache/CacheDownloadModels.kt',
  'app/src/main/java/io/legado/app/model/cache/CacheDownloadQueue.kt',
  'app/src/main/java/io/legado/app/model/cache/CacheDownloadStateStore.kt',
  'app/src/main/java/io/legado/app/model/analyzeRule/CustomUrl.kt',
];
const refsRoot = resolve(refs);
const closure = resolve(refsRoot, 'model-remote-m5/closure');
if (!closure.startsWith(refsRoot + '/') || !closure.endsWith('/model-remote-m5/closure')) {
  fail('闭包路径不在 refs 下或不含 model-remote-m5/closure: ' + closure);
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

const STUB_MAP = {
  'Entities.kt': 'io/legado/app/data/entities/Entities.kt',
  'Constants.kt': 'io/legado/app/constant/Constants.kt',
  'Exceptions.kt': 'io/legado/app/exception/Exceptions.kt',
  'WebDav.kt': 'io/legado/app/lib/webdav/WebDav.kt',
  'LocalBook.kt': 'io/legado/app/model/localBook/LocalBook.kt',
  'Android.kt': 'android/net/Uri.kt',
  'AndroidUtil.kt': 'android/util/Base64.kt',
  'Services.kt': 'io/legado/app/utils/Services.kt',
  'Gateways.kt': 'io/legado/app/domain/gateway/Gateways.kt',
  'Koin.kt': 'org/koin/core/context/Koin.kt',
  'BubbleSettings.kt': 'io/legado/app/help/config/BubbleSettings.kt',
  'AnalyzeUrlParam.kt': 'io/legado/app/model/analyzeRule/AnalyzeUrl.kt',
  'ParagraphBubbleRenderer.kt': 'io/legado/app/model/ParagraphBubbleRenderer.kt',
  'GsonBridge.kt': 'io/legado/app/utils/GsonBridge.kt',
  'Keep.java': 'androidx/annotation/Keep.java',
  'Coroutines.kt': 'kotlinx/coroutines/Coroutines.kt',
  'Sync.kt': 'kotlinx/coroutines/sync/Sync.kt',
  'Flow.kt': 'kotlinx/coroutines/flow/Flow.kt',
  'CoroutineStub.kt': 'io/legado/app/help/coroutine/CoroutineStub.kt',
  'CacheDownloadRepositoryStub.kt': 'io/legado/app/model/cache/CacheDownloadRepositoryStub.kt',
  'ReadBookStub.kt': 'io/legado/app/model/ReadBookStub.kt',
  'BookHelpStub.kt': 'io/legado/app/help/book/BookHelpStub.kt',
};
for (const [name, rel] of Object.entries(STUB_MAP)) {
  const src = resolve(CASE_DIR, 'stubs', name);
  if (!existsSync(src)) fail('stub 缺失：' + name);
  const dst = resolve(closure, 'src/main/java', rel);
  mkdirSync(dirname(dst), { recursive: true });
  copyFileSync(src, dst);
}
// 共享 Gson 桩（只读复用 cases/_shared-stubs/gson/com，闭包内为普通源码）
const gsonSrc = resolve(SELF_ROOT, 'cases/_shared-stubs/gson/com');
if (!existsSync(gsonSrc)) fail('共享 Gson 桩缺失：' + gsonSrc);
cpSync(gsonSrc, resolve(closure, 'src/main/java/com'), { recursive: true });
copyFileSync(resolve(CASE_DIR, 'harness/Main.kt'), resolve(closure, 'Main.kt'));

// 产品 .ets -> .ts 重放树
const tree = resolve(CASE_DIR, '.tmp/tree');
rmSync(resolve(CASE_DIR, '.tmp'), { recursive: true, force: true });
mkdirSync(resolve(tree, '__replay__'), { recursive: true });
copyFileSync(resolve(CASE_DIR, 'src/replay-stubs.ts'), resolve(tree, '__replay__/stubs.ts'));
const STUB_SPECS = new Set([
  '@kit.ArkTS',
  '../../help/webdav/WebDav',
  '../../help/webdav/WebDavFile',
  '../../help/webdav/Authorization',
  '../help/config/BubbleSettings',
  '../data/entities/Book',
  '../data/entities/BookChapter',
  '../data/entities/BookSource',
  '../../data/entities/Book',
  '../../data/entities/BookChapter',
  '../../data/entities/BookSource',
  '../utils/AppLog',
  '../../utils/AppLog',
  './cache/CacheDownloadRepository',
]);
const TYPE_ONLY = new Set(['ChapterSelection', 'CoroutineContextLike', 'CoroutineScopeLike', 'SemaphoreLike', 'ProgressCallback']);
function relFrom(fromAbs, toAbs) {
  let rel = relative(dirname(fromAbs), toAbs).split(sep).join('/');
  if (!rel.startsWith('.')) rel = './' + rel;
  return rel;
}
/** node strip-types 不支持 enum：纯值 enum 机械展开为常量对象 + 同名字面量联合类型 */
function deEnum(text) {
  return text.replace(/export\s+enum\s+(\w+)\s*\{([\s\S]*?)\n\}/g, (match, name, body) => {
    const entries = body.split(',')
      .map((line) => line.trim())
      .filter((line) => line.length > 0 && !line.startsWith('//') && !line.startsWith('*'))
      .map((line) => {
        const eq = line.indexOf('=');
        if (eq < 0) return null;
        const key = line.slice(0, eq).trim();
        let value = line.slice(eq + 1).trim().replace(/,$/, '');
        if (/^'(.*)'$/.test(value)) value = JSON.stringify(value.slice(1, -1));
        if (/^-?\d+$/.test(value)) value = String(Number(value));
        return '  ' + key + ': ' + value + ' as const,';
      })
      .filter(Boolean);
    return 'export const ' + name + ' = {\n' + entries.join('\n') + '\n} as const;\nexport type ' + name
      + ' = typeof ' + name + '[keyof typeof ' + name + '];';
  });
}
/** node strip-types 不支持 abstract 类/抽象方法：重放树机械展开（仅重放副本，产品源不动） */
function deAbstract(text) {
  let out = text.replace(/^(\s*)export abstract class (\w+)/gm, '$1export class $2');
  out = out.replace(/^(\s*)abstract\s+([^\n]*?\)\s*:\s*[^;]+);\s*$/gm, '$1$2 { throw new Error("abstract method"); }');
  return out;
}
function toRunnable(text, srcAbs, dstAbs) {
  const swapped = text.replace(/^import \{([^}]+)\} from '([^']+)';$/gm, (line, names, spec) => {
    let target;
    if (STUB_SPECS.has(spec)) {
      target = resolve(tree, '__replay__/stubs.ts');
    } else if (spec.startsWith('.')) {
      target = resolve(dirname(dstAbs), spec.replace(/\.ets$/, '') + '.ts');
    } else {
      return line;
    }
    const list = names.split(',').map((s) => s.trim()).filter(Boolean);
    const types = list.filter((n) => TYPE_ONLY.has(n));
    const values = list.filter((n) => !TYPE_ONLY.has(n));
    const next = relFrom(dstAbs, target);
    const parts = [];
    if (types.length > 0) parts.push('import type { ' + types.join(', ') + ' } from ' + JSON.stringify(next) + ';');
    if (values.length > 0) parts.push('import { ' + values.join(', ') + ' } from ' + JSON.stringify(next) + ';');
    return parts.join('\n');
  });
  return deAbstract(deEnum(swapped));
}
const PRODUCTS = [
  'entry/src/main/ets/model/remote/RemoteBook.ets',
  'entry/src/main/ets/model/remote/RemoteBookManager.ets',
  'entry/src/main/ets/model/remote/RemoteBookWebDav.ets',
  'entry/src/main/ets/model/ParagraphBubbleSource.ets',
  'entry/src/main/ets/model/CacheBookModel.ets',
  'entry/src/main/ets/model/analyzeRule/CustomUrl.ets',
  'entry/src/main/ets/constant/BookType.ets',
  'entry/src/main/ets/service/localBook/import/Models.ets',
  'entry/src/main/ets/model/cache/CacheDownloadModels.ets',
  'entry/src/main/ets/model/cache/CacheDownloadQueue.ets',
  'entry/src/main/ets/model/cache/CacheDownloadStateStore.ets',
  'entry/src/main/ets/exception/NoStackTraceException.ets',
  'entry/src/main/ets/exception/ConcurrentException.ets',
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
  stubs: Object.keys(STUB_MAP).length + 27,
  productPins: 13,
  tree,
  treeFiles: PRODUCTS.length + 1,
}) + '\n');
