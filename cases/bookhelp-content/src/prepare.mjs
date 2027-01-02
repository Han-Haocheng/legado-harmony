#!/usr/bin/env node
// cases/bookhelp-content/src/prepare.mjs —— 卡 B（#775）：BookHelp 内容/图片缓存批 + BookContent 落库接线
//   1) 产品依赖显式钉（21 个复制进重放树的产品真身；含本批修改的 BookHelp.ets / HtmlFormatter.ets）；
//   2) 上游闭包 = pin 2e2c63c3 的 BookHelp.kt 逐字抽取片段（内容/图片缓存批行区间）+ HtmlFormatter 片段
//      + UrlUtil 片段 + 真身 BookImageFileStore.kt / ChapterImageCache.kt / AppPattern.kt；
//   3) harness/Main.kt 拷进闭包；边界 stub 不进闭包，只经 manual-extractions.json 内联注入；
//   4) 产品 .ets -> .ts 重放树：产品真身（BookHelp/BookImageFileStore/HtmlFormatter 依赖链/StringUtils/...）
//      ＋ 同形边界替身（实体 / BookExtensions / ContentProcessor / LocalBook / AnalyzeUrl / ImageUtils / @kit 垫片）。
// fail-closed：产品钉漂移 / pin blob 读不到 / 产品文件缺失 / 抽取行区间越界都 exit 2。
import { copyFileSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { assertProductPins } from '../../../scripts/case-product-pin.mjs';
import { assertUpstreamPin } from '../../../scripts/upstream-pin.mjs';
import { caseRefs } from '../../../scripts/case-refs.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const CASE_ID = 'bookhelp-content';
const SELF_ROOT = resolve(CASE_DIR, '../..');
const args = process.argv.slice(2);
const refsIdx = args.indexOf('--refs');
const refs = caseRefs(refsIdx >= 0 ? args[refsIdx + 1] : undefined);
const UPSTREAM = process.env.APK2HAP_UPSTREAM_ROOT ?? '/mnt/d/Project/legado-with-MD3';
const UPSTREAM_PIN = '2e2c63c3a7d2786719919fd0b11a197af9cf29bd';

function fail(message) {
  process.stderr.write('prepare(' + CASE_ID + '): ' + message + '\n');
  process.exit(2);
}

const PINS = [
  ['entry/src/main/ets/help/book/BookHelp.ets', '65474dd06ec1f9ad5d79a5cfee7aa93c8ad93e264a0f041072becd1520123883'],
  ['entry/src/main/ets/help/book/BookImageFileStore.ets', 'fdc4783a3dcb21b704186c57b1ae18c9bcc45109baefe6fa84ac7380e7d8b676'],
  ['entry/src/main/ets/help/book/ChapterImageCache.ets', 'cd69ca5459ddf5aec74d2d24ca43e5c62a2d03908101a230e6b7df6763014d5f'],
  ['entry/src/main/ets/constant/AppPattern.ets', '555fee2b08637be35e9500e5c58a75ec30eefe93333ef5a238009ea3971a53a2'],
  ['entry/src/main/ets/utils/HtmlFormatter.ets', '5dd5709852bc512a6cf760870b629b99d384f400500576f73e294652c8df06da'],
  ['entry/src/main/ets/utils/TextProjectionExtensions.ets', '29ce1f88d61e0cad9df124b07a08a2e9540b4b422ad7493b1021672ae35ca6b3'],
  ['entry/src/main/ets/lib/jsoup/HtmlEntities.ets', '657b3fc3394e0e761828a314dff05fd867a11e1394af28154c8d4d043b5032e5'],
  ['entry/src/main/ets/domain/model/TextProjection.ets', '8a3603c88a0b53837160c1486e5b7ff8db10dffa4e2c8a065a8a1a6185ceab51'],
  ['entry/src/main/ets/service/epub/HtmlFormatterDependencies.ets', '3dd4174ee20ad1a4e280fb14002f852f5606cad6a6254199fa17991d40840fbf'],
  ['entry/src/main/ets/utils/StringExtensions.ets', 'cb9e2e59d5ae29aeb47287503773897b0b02e904a51bb866b3a70c749d9b55d4'],
  ['entry/src/main/ets/utils/kt/KtText.ets', '05b469193656e4b65046a24143160b7877b553aec605ef3f220f99c7e7d815e3'],
  ['entry/src/main/ets/utils/Charsets.ets', 'ee5aa622b47b5334dfb61e0b981701ec2e2d3816e31873ebe28e42eabbff287a'],
  ['entry/src/main/ets/utils/EncoderUtils.ets', 'b48b281ee4d778c311bd069e6bb8c57ea1d19318a3ed452c3698c414d5fbadaf'],
  ['entry/src/main/ets/utils/StringUtils.ets', 'c4032ffb3918d77a0e6449de5e7091c80de506775c4c64a5746fd3e5d5e77973'],
  ['entry/src/main/ets/help/http/Zlib.ets', 'ecf2a978f29e6cb5a8cd4bdce2f4d6463e18035716163b8792841623c7ebaf15'],
  ['entry/src/main/ets/utils/MD5Utils.ets', 'a667366a33d6e0f7f8eb6d8e5b49e2b6fa15dd138f68944bcfead98bf5e6ca54'],
  ['entry/src/main/ets/utils/UrlUtil.ets', 'b40aedd887b927c23f00ebfe126ccf61f6b28288290847e28694ee517ae38b31'],
  ['entry/src/main/ets/model/analyzeRule/CustomUrl.ets', '475b6b41a3584e08d90ee30c23abc73509e0581368815e4341c564300675dfb5'],
  ['entry/src/main/ets/utils/FileUtils.ets', '4b1628256768358017d7e78584c0013a728fb984d126220f119050366e12e6ec'],
  ['entry/src/main/ets/utils/NetworkUtils.ets', '84f28964c618c22aed21c2ba04fca4cd69f11b71f226fbbcd43497c4bce0d5ba'],
  ['entry/src/main/ets/utils/AppLog.ets', '0b6d9853306690e82390bf74da99458f3519d6bf93b9a5a8dfa090e0a174a382'],
];

assertProductPins({ selfRoot: SELF_ROOT, caseDir: CASE_DIR, fail, pins: PINS });
assertUpstreamPin(UPSTREAM);

function pinBlob(entry) {
  const blob = spawnSync('git', ['-C', UPSTREAM, 'show', UPSTREAM_PIN + ':' + entry], { encoding: 'utf8', maxBuffer: 32 * 1024 * 1024 });
  if (blob.status !== 0) {
    fail('无法从 pin commit 读取上游文件：' + entry + '（' + String(blob.stderr || '').split('\n')[0] + '）');
  }
  return blob.stdout;
}

function sliceLines(text, ranges, label) {
  const lines = text.split('\n');
  const out = [];
  for (const [from, to] of ranges) {
    if (from < 1 || to > lines.length || from > to) fail(label + ' 行区间越界：' + from + '-' + to + '（共 ' + lines.length + ' 行）');
    for (let i = from - 1; i < to; i++) out.push(lines[i]);
  }
  return out.join('\n');
}

const refsRoot = resolve(refs);
const closure = resolve(refsRoot, CASE_ID + '/closure');
if (!closure.startsWith(refsRoot + '/') || !closure.endsWith('/' + CASE_ID + '/closure')) {
  fail('闭包路径不在 refs 下或不含 ' + CASE_ID + '/closure: ' + closure);
}
rmSync(closure, { recursive: true, force: true });
mkdirSync(closure, { recursive: true });

const BOOKHELP_RANGES = [[75, 83], [88, 88], [90, 90], [229, 274], [287, 350], [352, 380], [382, 495], [532, 542], [608, 621], [624, 712], [751, 985]];
const bookHelpSrc = pinBlob('app/src/main/java/io/legado/app/help/book/BookHelp.kt');
const bookHelpImports = [
  'import android.graphics.BitmapFactory',
  'import android.os.ParcelFileDescriptor',
  'import android.system.Os',
  'import androidx.collection.LruCache',
  'import com.script.rhino.runScriptWithContext',
  'import io.legado.app.constant.AppLog',
  'import io.legado.app.constant.AppPattern',
  'import io.legado.app.constant.EventBus',
  'import io.legado.app.data.appDb',
  'import io.legado.app.data.entities.Book',
  'import io.legado.app.data.entities.BookChapter',
  'import io.legado.app.data.entities.BookSource',
  'import io.legado.app.domain.gateway.DownloadCacheSettingsGateway',
  'import io.legado.app.domain.gateway.ReadSettingsGateway',
  'import io.legado.app.help.glide.progress.ProgressManager',
  'import io.legado.app.help.glide.progress.ProgressResponseBody',
  'import io.legado.app.model.analyzeRule.AnalyzeUrl',
  'import io.legado.app.model.localBook.LocalBook',
  'import io.legado.app.model.localBook.TextFile',
  'import io.legado.app.utils.FileUtils',
  'import io.legado.app.utils.HtmlFormatter',
  'import io.legado.app.utils.ImageUtils',
  'import io.legado.app.utils.MD5Utils',
  'import io.legado.app.utils.NetworkUtils',
  'import io.legado.app.utils.StringUtils',
  'import io.legado.app.utils.SvgUtils',
  'import io.legado.app.utils.UrlUtil',
  'import io.legado.app.utils.externalFiles',
  'import io.legado.app.utils.getFile',
  'import io.legado.app.utils.isContentScheme',
  'import io.legado.app.utils.isWifiConnect',
  'import io.legado.app.utils.onEachParallel',
  'import io.legado.app.utils.postEvent',
  'import kotlinx.coroutines.Dispatchers.IO',
  'import kotlinx.coroutines.coroutineScope',
  'import kotlinx.coroutines.currentCoroutineContext',
  'import kotlinx.coroutines.ensureActive',
  'import kotlinx.coroutines.flow.Flow',
  'import kotlinx.coroutines.flow.asFlow',
  'import kotlinx.coroutines.flow.collect',
  'import kotlinx.coroutines.flow.flow',
  'import kotlinx.coroutines.flow.toList',
  'import kotlinx.coroutines.sync.Mutex',
  'import kotlinx.coroutines.sync.withLock',
  'import kotlinx.coroutines.withContext',
  'import org.koin.core.context.GlobalContext',
  'import splitties.init.appCtx',
  'import java.io.File',
  'import java.io.IOException',
  'import java.io.InputStream',
  'import kotlin.math.max',
  'import kotlin.math.min',
];
const bookHelpGenerated = [
  '// [case-generated] 由 prepare.mjs 从 pin ' + UPSTREAM_PIN + ' 的 help/book/BookHelp.kt 逐字抽取片段生成；',
  '// 抽取行区间（1-based，含端点）：' + BOOKHELP_RANGES.map((r) => r[0] + '-' + r[1]).join(', '),
  '// 仅补包声明与裁剪后的 import（未抽取的方法/常量不在此文件；行内容不改一个字节）。',
  'package io.legado.app.help.book',
  '',
  ...bookHelpImports,
  '',
  'object BookHelp {',
  sliceLines(bookHelpSrc, BOOKHELP_RANGES, 'BookHelp.kt'),
  '}',
  '',
].join('\n');
const bookHelpOut = resolve(closure, 'src/main/java/io/legado/app/help/book/BookHelp.kt');
mkdirSync(dirname(bookHelpOut), { recursive: true });
writeFileSync(bookHelpOut, bookHelpGenerated, 'utf8');

const htmlFormatterSrc = pinBlob('app/src/main/java/io/legado/app/utils/HtmlFormatter.kt');
const htmlFormatterGenerated = [
  '// [case-generated] 由 prepare.mjs 从 pin ' + UPSTREAM_PIN + ' 的 utils/HtmlFormatter.kt 逐字抽取片段生成；',
  '// 抽取行区间：19-36（countReadableTextLength 的 6 个专用正则 + 注释）, 233-244（countReadableTextLength）。',
  'package io.legado.app.utils',
  '',
  'import org.jsoup.Jsoup',
  '',
  'object HtmlFormatter {',
  sliceLines(htmlFormatterSrc, [[19, 36], [233, 244]], 'HtmlFormatter.kt'),
  '}',
  '',
].join('\n');
const htmlFormatterOut = resolve(closure, 'src/main/java/io/legado/app/utils/HtmlFormatter.kt');
mkdirSync(dirname(htmlFormatterOut), { recursive: true });
writeFileSync(htmlFormatterOut, htmlFormatterGenerated, 'utf8');

const urlUtilSrc = pinBlob('app/src/main/java/io/legado/app/utils/UrlUtil.kt');
const urlUtilGenerated = [
  '// [case-generated] 由 prepare.mjs 从 pin ' + UPSTREAM_PIN + ' 的 utils/UrlUtil.kt 逐字抽取片段生成；',
  '// 抽取行区间：155-173（fileSuffixRegex + getSuffix）。',
  'package io.legado.app.utils',
  '',
  'import io.legado.app.constant.AppLog',
  'import io.legado.app.model.analyzeRule.CustomUrl',
  '',
  'object UrlUtil {',
  sliceLines(urlUtilSrc, [[155, 173]], 'UrlUtil.kt'),
  '}',
  '',
].join('\n');
const urlUtilOut = resolve(closure, 'src/main/java/io/legado/app/utils/UrlUtil.kt');
mkdirSync(dirname(urlUtilOut), { recursive: true });
writeFileSync(urlUtilOut, urlUtilGenerated, 'utf8');

const REAL_UPSTREAM_FILES = [
  'app/src/main/java/io/legado/app/help/book/BookImageFileStore.kt',
  'app/src/main/java/io/legado/app/help/book/ChapterImageCache.kt',
  'app/src/main/java/io/legado/app/constant/AppPattern.kt',
];
for (const entry of REAL_UPSTREAM_FILES) {
  const blob = pinBlob(entry);
  const target = resolve(closure, entry.replace(/^app\//, ''));
  mkdirSync(dirname(target), { recursive: true });
  writeFileSync(target, blob, 'utf8');
}
copyFileSync(resolve(CASE_DIR, 'harness/Main.kt'), resolve(closure, 'Main.kt'));

// ---- 产品 .ets -> .ts 重放树 ----
const tree = resolve(CASE_DIR, '.tmp/tree');
rmSync(resolve(CASE_DIR, '.tmp'), { recursive: true, force: true });
const ETS_PREFIX = 'entry/src/main/ets/';
const KIT_MAP = new Map([
  ['@kit.CoreFileKit', 'kit_CoreFileKit'],
  ['@kit.NetworkKit', 'kit_NetworkKit'],
  ['@kit.ImageKit', 'kit_ImageKit'],
  ['@kit.PerformanceAnalysisKit', 'kit_Hilog'],
  ['@kit.ArkTS', 'kit_ArkTS'],
]);
function stubRel(dst, stubName) {
  const dir = dst.substring(0, dst.lastIndexOf('/'));
  const relDir = dir.startsWith(ETS_PREFIX) ? dir.substring(ETS_PREFIX.length) : '';
  const depth = relDir.length === 0 ? 0 : relDir.split('/').length;
  const up = [];
  for (let i = 0; i < depth; i++) up.push('..');
  return (up.length > 0 ? up.join('/') + '/' : './') + '__stubs/' + stubName + '.ts';
}
function toRunnable(text, dst) {
  let out = text.replace(/(from\s+|import\s*)(['"])([^'"]+)(['"])/g, (whole, pre, quote, spec, endQuote) => {
    if (KIT_MAP.has(spec)) {
      return pre + quote + stubRel(dst, KIT_MAP.get(spec)) + endQuote;
    }
    if (spec.startsWith('.')) {
      let s = spec;
      if (s.endsWith('.ets')) s = s.substring(0, s.length - 4) + '.ts';
      else if (!s.endsWith('.ts') && !s.endsWith('.js')) s = s + '.ts';
      return pre + quote + s + endQuote;
    }
    return whole;
  });
  return out;
}
for (const [rel] of PINS) {
  const from = resolve(SELF_ROOT, rel);
  if (!existsSync(from)) fail('被测产品文件缺失：' + rel);
  const dstRel = rel.replace(/\.ets$/, '.ts');
  const to = resolve(tree, dstRel);
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, toRunnable(readFileSync(from, 'utf8'), dstRel), 'utf8');
}
const REPLAY_STUBS = [
  ['Book.ts', ETS_PREFIX + 'data/entities/Book.ts'],
  ['BookChapter.ts', ETS_PREFIX + 'data/entities/BookChapter.ts'],
  ['BookSource.ts', ETS_PREFIX + 'data/entities/BookSource.ts'],
  ['BookExtensions.ts', ETS_PREFIX + 'help/book/BookExtensions.ts'],
  ['ContentProcessor.ts', ETS_PREFIX + 'help/book/ContentProcessor.ts'],
  ['LocalBook.ts', ETS_PREFIX + 'model/localBook/LocalBook.ts'],
  ['AnalyzeUrl.ts', ETS_PREFIX + 'model/analyzeRule/AnalyzeUrl.ts'],
  ['ImageUtils.ts', ETS_PREFIX + 'utils/ImageUtils.ts'],
  ['StrResponse.ts', ETS_PREFIX + 'help/http/StrResponse.ts'],
  ['kit_CoreFileKit.ts', ETS_PREFIX + '__stubs/kit_CoreFileKit.ts'],
  ['kit_NetworkKit.ts', ETS_PREFIX + '__stubs/kit_NetworkKit.ts'],
  ['kit_ImageKit.ts', ETS_PREFIX + '__stubs/kit_ImageKit.ts'],
  ['kit_Hilog.ts', ETS_PREFIX + '__stubs/kit_Hilog.ts'],
  ['kit_ArkTS.ts', ETS_PREFIX + '__stubs/kit_ArkTS.ts'],
];
for (const [srcName, dstRel] of REPLAY_STUBS) {
  const from = resolve(CASE_DIR, 'replay-stubs', srcName);
  if (!existsSync(from)) fail('replay stub 缺失：' + srcName);
  const to = resolve(tree, dstRel);
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, toRunnable(readFileSync(from, 'utf8'), dstRel), 'utf8');
}

process.stdout.write(JSON.stringify({
  ok: true,
  closure,
  closureFiles: 7,
  bookHelpBytes: Buffer.byteLength(bookHelpGenerated, 'utf8'),
  productPins: PINS.length,
  tree,
  treeFiles: PINS.length + REPLAY_STUBS.length,
}) + '\n');
