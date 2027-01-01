#!/usr/bin/env node
// cases/utils-u5-json-xml-image-url/src/prepare.mjs —— utils 批 U5（JSON/XML/图片/URL 6 文件）的准备阶段：
//   1) 产品依赖显式钉（#459 钉形①：成对 ['<产品路径>', '<64 位 sha256>']）；
//   2) 上游闭包 = 6 个目标文件 + CustomUrl.kt（UPSTREAM.lock 的 pin commit 用 git show 读 blob，逐文件 sha256 断言），
//      就位到 ${refs}/utils-u5-json-xml-image-url/closure；
//   3) harness/Main.kt 拷进闭包；外部库/平台边界（com.google.gson / com.jayway.jsonpath / org.jsoup / koin /
//      io.legado.app.*）只经 manual-extractions 内联注入（不在闭包内预置 stub）；
//   4) 把 6 个产品 .ets + StringExtensions/Charsets/KtText/Dom/CustomUrl 转成 .ts 放进 cases/<id>/.tmp/tree，
//      平台边界替换为 __stubs 下的同形替身；供 src/scenarios.ts 直接跑产品真身（ETS 语义等价，不是 ArkTS 运行时等价）。
// fail-closed：产品钉漂移 / pin blob 读不到或 sha 不符 / 产品文件缺失都 exit 2。
import { copyFileSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { assertProductPins } from '../../../scripts/case-product-pin.mjs';
import { assertUpstreamPin } from '../../../scripts/upstream-pin.mjs';
import { caseRefs } from '../../../scripts/case-refs.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const CASE_ID = 'utils-u5-json-xml-image-url';
const SELF_ROOT = resolve(CASE_DIR, '../..');
const args = process.argv.slice(2);
const refsIdx = args.indexOf('--refs');
const refs = caseRefs(refsIdx >= 0 ? args[refsIdx + 1] : undefined);
const UPSTREAM = process.env.APK2HAP_UPSTREAM_ROOT ?? '/mnt/d/Project/legado-with-MD3';
const UPSTREAM_PIN = '2e2c63c3a7d2786719919fd0b11a197af9cf29bd';
const sha256 = (text) => createHash('sha256').update(text).digest('hex');

function fail(message) {
  process.stderr.write('prepare(' + CASE_ID + '): ' + message + '\n');
  process.exit(2);
}

// 0) 产品依赖显式钉（先于任何写操作）。
assertProductPins({
  selfRoot: SELF_ROOT,
  caseDir: CASE_DIR,
  fail,
  pins: [
    ['entry/src/main/ets/utils/GsonExtensions.ets', '96a0405aa0539900acd9919b9b3bf833d163a161bea284f2d5315c926ca1caa3'],
    ['entry/src/main/ets/utils/JsonExtensions.ets', 'ce717817f7f83fe3535805453d165733eac040c23ba0eb8dbf99341ea54f8bb7'],
    ['entry/src/main/ets/utils/InfoMap.ets', '3febe3bbb2958d7384fc8ed691c77bc5f9ccf511e58d23fdb243ffd8c9547d8b'],
    ['entry/src/main/ets/utils/JsoupExtensions.ets', 'bff5b17b1c8a479df6a3299fe602319a4f4cec9f119af5d3efafbe69fac6ee51'],
    ['entry/src/main/ets/utils/ImageUtils.ets', 'df6bcf8f8c2466920606cf5f8069396bac4849f51d37a59955465d32234a765d'],
    ['entry/src/main/ets/utils/UrlUtil.ets', 'b40aedd887b927c23f00ebfe126ccf61f6b28288290847e28694ee517ae38b31'],
    ['entry/src/main/ets/utils/StringExtensions.ets', 'cb9e2e59d5ae29aeb47287503773897b0b02e904a51bb866b3a70c749d9b55d4'],
    ['entry/src/main/ets/utils/Charsets.ets', 'ee5aa622b47b5334dfb61e0b981701ec2e2d3816e31873ebe28e42eabbff287a'],
    ['entry/src/main/ets/utils/kt/KtText.ets', '05b469193656e4b65046a24143160b7877b553aec605ef3f220f99c7e7d815e3'],
    ['entry/src/main/ets/lib/jsoup/Dom.ets', 'e4e0a4776a4b0b2d583fd374944bcdc4758632082c4552f62be3fc5c8c56118b'],
    ['entry/src/main/ets/model/analyzeRule/CustomUrl.ets', '475b6b41a3584e08d90ee30c23abc73509e0581368815e4341c564300675dfb5'],
  ],
});

// 1) 上游 pin 校验（静态读 UPSTREAM.lock files: 清单）。
assertUpstreamPin(UPSTREAM);

// 2) 上游闭包：6 个目标文件 + CustomUrl.kt（pin commit 的 git blob + 逐文件 sha256 断言）。
const UPSTREAM_FILES = [
  ['app/src/main/java/io/legado/app/utils/GsonExtensions.kt', 'dac867dad0db57f0830a5f09ea91c97265123f93f85b434eff12a30f018b9993'],
  ['app/src/main/java/io/legado/app/utils/JsonExtensions.kt', '711d0fce50d78040260a7cb78617426d86a24c646c34ff9e510550d9b6e1fd86'],
  ['app/src/main/java/io/legado/app/utils/InfoMap.kt', 'd43f7afd912b1bf9a3a36eec6986268042c921c18bc08c023be0e3d00e690ec0'],
  ['app/src/main/java/io/legado/app/utils/JsoupExtensions.kt', '1d377e2acb75ac14d37684a7af4fbcbe706f9f027595075185fa6fcd38ad9b04'],
  ['app/src/main/java/io/legado/app/utils/ImageUtils.kt', 'cd8850a71d79593fb9f26248e5257f08a1c188d33bf146cb03ab4e48797ab8b7'],
  ['app/src/main/java/io/legado/app/utils/UrlUtil.kt', 'b631d1c59f3466b5b8e6fe5f87befa1432d05f568c739cd610123f0fab92770c'],
  ['app/src/main/java/io/legado/app/model/analyzeRule/CustomUrl.kt', '3a3d4dc93525241178575c68d284938559e70420a17a3e52ab0cc8e6cdf65c18'],
];
const refsRoot = resolve(refs);
const closure = resolve(refsRoot, CASE_ID + '/closure');
if (!closure.startsWith(refsRoot + '/') || !closure.endsWith('/' + CASE_ID + '/closure')) {
  fail('闭包路径不在 refs 下或不含 ' + CASE_ID + '/closure: ' + closure);
}
rmSync(closure, { recursive: true, force: true });
const copied = [];
for (const [entry, want] of UPSTREAM_FILES) {
  const blob = spawnSync('git', ['-C', UPSTREAM, 'show', UPSTREAM_PIN + ':' + entry], { encoding: 'utf8', maxBuffer: 16 * 1024 * 1024 });
  if (blob.status !== 0) {
    fail('无法从 pin commit 读取上游文件：' + entry + '（' + String(blob.stderr || '').split('\n')[0] + '）');
  }
  const got = sha256(blob.stdout);
  if (got !== want) fail('上游文件 sha256 与 pin 期望不符：' + entry + ' 实际 ' + got + ' 期望 ' + want);
  const target = resolve(closure, entry);
  mkdirSync(dirname(target), { recursive: true });
  writeFileSync(target, blob.stdout, 'utf8');
  copied.push({ entry, bytes: Buffer.byteLength(blob.stdout, 'utf8') });
}
copyFileSync(resolve(CASE_DIR, 'harness/Main.kt'), resolve(closure, 'Main.kt'));

// 3) 产品 .ets -> .ts 语料树（cases/<id>/.tmp/tree，gitignored）。
const tree = resolve(CASE_DIR, '.tmp/tree');
rmSync(resolve(CASE_DIR, '.tmp'), { recursive: true, force: true });
const PRODUCT_FILES = [
  'entry/src/main/ets/utils/GsonExtensions.ets',
  'entry/src/main/ets/utils/JsonExtensions.ets',
  'entry/src/main/ets/utils/InfoMap.ets',
  'entry/src/main/ets/utils/JsoupExtensions.ets',
  'entry/src/main/ets/utils/ImageUtils.ets',
  'entry/src/main/ets/utils/UrlUtil.ets',
  'entry/src/main/ets/utils/StringExtensions.ets',
  'entry/src/main/ets/utils/Charsets.ets',
  'entry/src/main/ets/utils/kt/KtText.ets',
  'entry/src/main/ets/lib/jsoup/Dom.ets',
  'entry/src/main/ets/model/analyzeRule/CustomUrl.ets',
];
function toRunnable(text) {
  let out = text.replace(/^import (type )?\{ ([^}]+) \} from (['"])([^'"]+)\3;$/gm, (line, isType, names, quote, spec) => {
    let next = spec;
    if (spec.startsWith('.') && !/\.(ts|js)$/.test(spec)) {
      next = spec + '.ts';
    }
    return 'import ' + (isType ?? '') + '{ ' + names + ' } from ' + quote + next + quote + ';';
  });
  out = out.replace(/(from\s+)(['"])(\.[^'"]+)\2/g, (whole, pre, quote, spec) => {
    if (/\.(ts|js)$/.test(spec)) return whole;
    return pre + quote + spec + '.ts' + quote;
  });
  return out;
}
function repAll(text, from, to) {
  return text.split(from).join(to);
}
function toReplayable(rel, text) {
  let out = text;
  if (rel === 'entry/src/main/ets/utils/Charsets.ets') {
    out = repAll(out, "from '@kit.ArkTS'", "from '../__stubs/__kit_arkts'");
  }
  if (rel === 'entry/src/main/ets/utils/InfoMap.ets') {
    out = repAll(out, "from '../help/CacheManager'", "from '../__stubs/__cachemgr_stub'");
  }
  if (rel === 'entry/src/main/ets/lib/jsoup/Dom.ets') {
    out = repAll(out, "from './lib/DomBridge'", "from '../../__stubs/__dombridge_stub'");
    out = repAll(out, "from '../../service/source/engine/Utils'", "from '../../__stubs/__engine_utils_stub'");
  }
  if (rel === 'entry/src/main/ets/utils/JsoupExtensions.ets') {
    out = repAll(out, "from '../lib/jsoup/lib/DomBridge'", "from '../__stubs/__dombridge_stub'");
  }
  if (rel === 'entry/src/main/ets/utils/ImageUtils.ets') {
    out = repAll(out, "from '../data/entities/BookSource'", "from '../__stubs/__entities_stub'");
    out = repAll(out, "from '../data/entities/RssSource'", "from '../__stubs/__entities_stub'");
    out = repAll(out, "from '../data/entities/Book'", "from '../__stubs/__entities_stub'");
    out = repAll(out, "from '../service/jsengine/SourceScopeEvaluator'", "from '../__stubs/__source_scope_eval'");
    out = repAll(out, "from './AppLog'", "from '../__stubs/__applog_stub'");
  }
  if (rel === 'entry/src/main/ets/utils/UrlUtil.ets') {
    out = repAll(out, "from './AppLog'", "from '../__stubs/__applog_stub'");
  }
  return toRunnable(out);
}
const written = [];
for (const rel of PRODUCT_FILES) {
  const from = resolve(SELF_ROOT, rel);
  if (!existsSync(from)) fail('被测产品文件缺失：' + rel);
  const to = resolve(tree, rel.replace(/\.ets$/, '.ts'));
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, toReplayable(rel, readFileSync(from, 'utf8')), 'utf8');
  written.push(to);
}

const STUB_DIR = resolve(tree, 'entry/src/main/ets/__stubs');
mkdirSync(STUB_DIR, { recursive: true });
const stubs = {};
stubs['__kit_arkts.ts'] = [
  '// Node 重放边界替身：@kit.ArkTS 的 util.TextDecoder（Charsets.ets 运行时只调用 decodeToString）。',
  'export const util = {',
  '  TextDecoder: {',
  '    create(name, options) {',
  '      const decoder = new globalThis.TextDecoder(name, options);',
  '      return {',
  '        decodeToString(bytes) {',
  '          return decoder.decode(bytes);',
  '        },',
  '      };',
  '    },',
  '  },',
  '};',
  '',
].join('\n');
stubs['__cachemgr_stub.ts'] = [
  '// Node 重放边界替身：help/CacheManager（InfoMap 只调 get(key) / put(key, value, saveTime)）。',
  'export const cacheStore = new Map();',
  'export const cacheLog = [];',
  'export class CacheManager {',
  '  static get(key, onlyDisk = false) {',
  "    cacheLog.push('get:' + key);",
  '    return cacheStore.has(key) ? cacheStore.get(key) : null;',
  '  }',
  '  static put(key, value, saveTime = 0) {',
  "    cacheLog.push('put:' + key + '|' + saveTime + '|' + value);",
  '    cacheStore.set(key, value);',
  '  }',
  '}',
  '',
].join('\n');
stubs['__applog_stub.ts'] = [
  '// Node 重放边界替身：utils/AppLog（只记录条数/消息，不落 hilog）。',
  'export const appLogs = [];',
  'export class Logger {',
  "  static info(message) { appLogs.push('I:' + message); }",
  "  static warn(message) { appLogs.push('W:' + message); }",
  "  static error(message) { appLogs.push('E:' + message); }",
  '  static snapshot() { return appLogs.slice(); }',
  '  static clear() { appLogs.length = 0; }',
  '}',
  '',
].join('\n');
stubs['__dombridge_stub.ts'] = [
  '// Node 重放边界替身：lib/jsoup/lib/DomBridge（Dom.ts 只 import 符号；本 case 不调 parse/select）。',
  'export class DomNode {',
  '  constructor() {',
  "    this.type = ''; this.name = ''; this.data = ''; this.attribs = {}; this.children = []; this.parent = null;",
  '  }',
  '}',
  "export function parseHtmlNative(html) { throw new Error('dombridge stub: parseHtmlNative not used'); }",
  "export function selectAllNative(selector, nodes, xmlMode) { throw new Error('dombridge stub: selectAllNative not used'); }",
  '',
].join('\n');
stubs['__engine_utils_stub.ts'] = [
  '// Node 重放边界替身：service/source/engine/Utils 的 trimAscii（Dom.ets 唯一依赖）。',
  'export function trimAscii(value) {',
  '  let a = 0;',
  '  let b = value.length;',
  '  while (a < b && value.charCodeAt(a) <= 32) a++;',
  '  while (b > a && value.charCodeAt(b - 1) <= 32) b--;',
  '  return value.substring(a, b);',
  '}',
  '',
].join('\n');
stubs['__entities_stub.ts'] = [
  '// Node 重放边界替身：data/entities 的 BookSource/RssSource/Book（仅 ImageUtils 用到的字段/方法）。',
  'export class BookSource {',
  '  constructor() {',
  "    this.bookSourceUrl = ''; this.bookSourceName = ''; this.coverDecodeJs = null;",
  '    this.ruleContent = { imageDecode: null }; this.jsLib = null;',
  '  }',
  '  getContentRule() { return this.ruleContent; }',
  "  getVariable() { return ''; }",
  '}',
  'export class RssSource {',
  '  constructor() {',
  "    this.sourceUrl = ''; this.sourceName = ''; this.coverDecodeJs = null; this.jsLib = null;",
  '  }',
  '}',
  'export class Book {',
  '  constructor(name = null) { this.name = name; this.author = null; this.bookUrl = null; }',
  '}',
  '',
].join('\n');
stubs['__source_scope_eval.ts'] = [
  '// Node 重放边界替身：service/jsengine/SourceScopeEvaluator 的 source-scope 求值面。',
  '// 规则协议与 golden harness 的 ImageEvalProbe handler 同形（hex:/echo-result/reverse-result/throw/return-string）。',
  'export const evalCalls = [];',
  'function hexToBytes(hex) {',
  '  const out = new Uint8Array(hex.length / 2);',
  '  for (let i = 0; i < out.length; i++) out[i] = parseInt(hex.substring(i * 2, i * 2 + 2), 16);',
  '  return out;',
  '}',
  'export class SourceScopeEvaluator {',
  '  static evalSourceJs(jsLib, baseUrl, infoMapJson, jsStr, extraJson = null) {',
  '    evalCalls.push({ jsLib, baseUrl, infoMapJson, jsStr, extraJson });',
  '    const extra = extraJson ? JSON.parse(extraJson) : {};',
  "    if (jsStr.startsWith('hex:')) { return Array.from(hexToBytes(jsStr.substring(4))); }",
  "    if (jsStr === 'echo-result') {",
  '      if (Array.isArray(extra.result)) return extra.result;',
  "      throw new Error('ClassCastException: result not byte array');",
  '    }',
  "    if (jsStr === 'reverse-result') {",
  '      if (Array.isArray(extra.result)) return extra.result.slice().reverse();',
  "      throw new Error('ClassCastException: result not byte array');",
  '    }',
  "    if (jsStr === 'throw') { throw new Error('boom'); }",
  "    if (jsStr === 'return-string') { return 'abc'; }",
  '    return null;',
  '  }',
  '}',
  '',
].join('\n');
for (const [name, content] of Object.entries(stubs)) {
  writeFileSync(resolve(STUB_DIR, name), content, 'utf8');
}

process.stdout.write(JSON.stringify({
  ok: true,
  closure,
  closureFiles: copied.length,
  closureBytes: copied.reduce((n, c) => n + c.bytes, 0),
  productPins: 11,
  tree,
  treeFiles: written.length + Object.keys(stubs).length,
}) + '\n');
