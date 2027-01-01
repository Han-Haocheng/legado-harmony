#!/usr/bin/env node
// cases/domain-b4/src/prepare.mjs —— domain 批 4（读写 UseCase 6 件）的准备阶段：
//   1) 产品依赖显式钉（#459 钉形①：成对 '<产品路径>' + '<64 位 sha256>'，判据 scripts/check-case-pin-drift.mjs）；
//   2) 上游闭包 = 显式 10 文件（6 目标 usecase + BookContentProcessEngine/Models + BookshelfAutoGroup/Gateway），
//      从 UPSTREAM.lock 的 pin commit 用 git show 读 blob，就位到 ${refs}/domain-b4/closure；
//   3) 产品 .ets 按原目录树转成 .ts 放进 cases/domain-b4/.tmp/tree（只改 import 后缀、@kit.ArkTS→stub、接口 import→import type）；
//   4) 结构守卫（§5.1 替换即删除）：ui/book/readRecord/ReadRecordOverviewUseCase.ets 已删除且 Screen 改 import 规范路径。
// fail-closed：产品钉漂移、pin commit 读不到、被测文件缺失、旧文件复活都 exit 2。
import { copyFileSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { dirname, relative, resolve } from 'node:path';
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
  process.stderr.write('prepare(domain-b4): ' + message + '\n');
  process.exit(2);
}

// 0) 产品依赖显式钉（先于任何写操作）。
assertProductPins({
  selfRoot: SELF_ROOT,
  caseDir: CASE_DIR,
  fail,
  pins: [
    [
        "entry/src/main/ets/domain/usecase/readRecord/GetReadRecordOverviewUseCase.ets",
        "1a761159efea02c41681b6f8b67ce356163e2f9f6a53badf727f22d25901e1d4"
    ],
    [
        "entry/src/main/ets/domain/usecase/RelocateMarkingTargetUseCase.ets",
        "64af4785924eff132d2db6d2b97aea4b1fbbace6798df7c4fdc9ba8375c18730"
    ],
    [
        "entry/src/main/ets/domain/usecase/VerifyBookmarkTargetUseCase.ets",
        "6debdc6ef68268817fa3eb08c7665959d3efdd24a74724588b7cc70c016db30c"
    ],
    [
        "entry/src/main/ets/domain/usecase/ApplyBookshelfAutoGroupPlanUseCase.ets",
        "630bc41919951cfa7d8ecf789473336a819f52a4cda543f48c887679d49265b1"
    ],
    [
        "entry/src/main/ets/domain/usecase/SaveBookContentProcessUseCase.ets",
        "ec56611109f3a750555ff5f12c8526a91943b657480c16fc0d88b1c2665a6fad"
    ],
    [
        "entry/src/main/ets/domain/usecase/AddBookUseCase.ets",
        "d28fa72c60af617f1ef03ef55f9900eeab7988b1a2603b6f912ff5e5731b4e06"
    ],
    [
        "entry/src/main/ets/ui/book/readRecord/ReadRecordModels.ets",
        "af5cbd4b5988d863b0745ccb5b80d2c28e911528d65a5f2a5bbdb1737b83c103"
    ],
    [
        "entry/src/main/ets/domain/model/BookContentProcessModels.ets",
        "f2da6015b50201a3f31c1c98165cb35714d08abe305309a1390125a992bbb2ee"
    ],
    [
        "entry/src/main/ets/domain/model/BookContentProcessEngine.ets",
        "d896fc60a5959eb4c61407fd28baf47919901efb9d1c50ce0d3e11270201c381"
    ],
    [
        "entry/src/main/ets/domain/model/TextProjection.ets",
        "8a3603c88a0b53837160c1486e5b7ff8db10dffa4e2c8a065a8a1a6185ceab51"
    ],
    [
        "entry/src/main/ets/data/entities/BookContentProcess.ets",
        "58166c2aa4646b11df27d9d05a98bf31f54553f96da391dc55265325ee47ec14"
    ],
    [
        "entry/src/main/ets/domain/model/BookshelfAutoGroup.ets",
        "bc9357ab25c2d6c6fab1147e80b7e364302e20e8edd5e587e12ff5c595daf58b"
    ],
    [
        "entry/src/main/ets/utils/MD5Utils.ets",
        "a667366a33d6e0f7f8eb6d8e5b49e2b6fa15dd138f68944bcfead98bf5e6ca54"
    ],
    [
        "entry/src/main/ets/utils/NetworkUtils.ets",
        "84f28964c618c22aed21c2ba04fca4cd69f11b71f226fbbcd43497c4bce0d5ba"
    ],
    [
        "entry/src/main/ets/utils/StringExtensions.ets",
        "cb9e2e59d5ae29aeb47287503773897b0b02e904a51bb866b3a70c749d9b55d4"
    ],
    [
        "entry/src/main/ets/utils/Charsets.ets",
        "ee5aa622b47b5334dfb61e0b981701ec2e2d3816e31873ebe28e42eabbff287a"
    ],
    [
        "entry/src/main/ets/utils/kt/KtText.ets",
        "05b469193656e4b65046a24143160b7877b553aec605ef3f220f99c7e7d815e3"
    ],
    [
        "entry/src/main/ets/utils/AppLog.ets",
        "0b6d9853306690e82390bf74da99458f3519d6bf93b9a5a8dfa090e0a174a382"
    ],
    [
        "entry/src/main/ets/ui/book/readRecord/ReadRecordOverviewScreen.ets",
        "aba70467d40124f742107a3f1811d228c5520f6b29aa55e478a1d7caca3906c5"
    ]
],
});

// 1) 上游 pin 校验（静态读 UPSTREAM.lock files: 清单），先于第一个写操作。
assertUpstreamPin(UPSTREAM);

// 2) 上游闭包：10 文件，全部按 pin commit 的 git blob 读取（与上游工作副本 HEAD 解耦）。
const ENTRIES = [
  'app/src/main/java/io/legado/app/domain/usecase/readRecord/GetReadRecordOverviewUseCase.kt',
  'app/src/main/java/io/legado/app/domain/usecase/RelocateMarkingTargetUseCase.kt',
  'app/src/main/java/io/legado/app/domain/usecase/VerifyBookmarkTargetUseCase.kt',
  'app/src/main/java/io/legado/app/domain/usecase/ApplyBookshelfAutoGroupPlanUseCase.kt',
  'app/src/main/java/io/legado/app/domain/usecase/SaveBookContentProcessUseCase.kt',
  'app/src/main/java/io/legado/app/domain/usecase/AddBookUseCase.kt',
  'app/src/main/java/io/legado/app/domain/model/BookContentProcessEngine.kt',
  'app/src/main/java/io/legado/app/domain/model/BookContentProcessModels.kt',
  'app/src/main/java/io/legado/app/domain/model/BookshelfAutoGroup.kt',
  'app/src/main/java/io/legado/app/domain/gateway/BookshelfAutoGroupGateway.kt',
];
const refsRoot = resolve(refs);
const closure = resolve(refsRoot, 'domain-b4/closure');
if (!closure.startsWith(refsRoot + '/') || !closure.endsWith('/domain-b4/closure')) {
  fail('闭包路径不在 refs 下或不含 domain-b4/closure: ' + closure);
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

// 3) 产品 .ets -> .ts 语料树（cases/domain-b4/.tmp/tree，gitignored）。
const tree = resolve(CASE_DIR, '.tmp/tree');
rmSync(resolve(CASE_DIR, '.tmp'), { recursive: true, force: true });
const PRODUCT_FILES = [
  'entry/src/main/ets/domain/usecase/readRecord/GetReadRecordOverviewUseCase.ets',
  'entry/src/main/ets/domain/usecase/RelocateMarkingTargetUseCase.ets',
  'entry/src/main/ets/domain/usecase/VerifyBookmarkTargetUseCase.ets',
  'entry/src/main/ets/domain/usecase/ApplyBookshelfAutoGroupPlanUseCase.ets',
  'entry/src/main/ets/domain/usecase/SaveBookContentProcessUseCase.ets',
  'entry/src/main/ets/domain/usecase/AddBookUseCase.ets',
  'entry/src/main/ets/ui/book/readRecord/ReadRecordModels.ets',
  'entry/src/main/ets/domain/model/BookContentProcessModels.ets',
  'entry/src/main/ets/domain/model/BookContentProcessEngine.ets',
  'entry/src/main/ets/domain/model/TextProjection.ets',
  'entry/src/main/ets/data/entities/BookContentProcess.ets',
  'entry/src/main/ets/domain/model/BookshelfAutoGroup.ets',
  'entry/src/main/ets/utils/MD5Utils.ets',
  'entry/src/main/ets/utils/NetworkUtils.ets',
  'entry/src/main/ets/utils/StringExtensions.ets',
  'entry/src/main/ets/utils/Charsets.ets',
  'entry/src/main/ets/utils/kt/KtText.ets',
  'entry/src/main/ets/utils/AppLog.ets',
];
const STUB_KIT = 'entry/src/main/ets/stubs/KitArkTs.ts';
const STUB_NETWORK = 'entry/src/main/ets/stubs/NetworkKit.ts';
const STUB_PERF = 'entry/src/main/ets/stubs/PerfKit.ts';
const TYPE_ONLY = new Set([
  'BookContentProcessGateway',
  'BookshelfAutoGroupGateway',
  'OtherSettingsGateway',
  'ReadSettingsGateway',
]);
function relSpec(fromRel, toRel) {
  let r = relative(dirname(fromRel), toRel).split('\\').join('/');
  if (!r.startsWith('.')) r = './' + r;
  return r;
}
function toRunnable(rel, text, interfaceNames) {
  let out = text.replace(/(from\s+|import\s*)(['"])(\.\.?\/[^'"]+)\2/g, (m, pre, q, spec) => {
    let next = spec;
    if (next.endsWith('.ets')) next = next.slice(0, -4) + '.ts';
    else if (!next.endsWith('.ts')) next += '.ts';
    return pre + q + next + q;
  });
  out = out.replace(/(from\s+|import\s*)(['"])@kit\.ArkTS\2/g, (m, pre, q) => pre + q + relSpec(rel, STUB_KIT) + q);
  out = out.replace(/(from\s+|import\s*)(['"])@kit\.NetworkKit\2/g, (m, pre, q) => pre + q + relSpec(rel, STUB_NETWORK) + q);
  out = out.replace(/(from\s+|import\s*)(['"])@kit\.PerformanceAnalysisKit\2/g, (m, pre, q) => pre + q + relSpec(rel, STUB_PERF) + q);
  out = out.replace(/import\s*\{([^}]+)\}\s*from\s*(['"][^'"]+['"]);?/g, (m, bindings, fromPart) => {
    const names = bindings.split(',').map((s) => s.trim()).filter(Boolean);
    if (names.length === 0) return m;
    const types = names.filter((n) => interfaceNames.has(n) || TYPE_ONLY.has(n));
    const values = names.filter((n) => !interfaceNames.has(n) && !TYPE_ONLY.has(n));
    const parts = [];
    if (types.length > 0) parts.push('import type { ' + types.join(', ') + ' } from ' + fromPart + ';');
    if (values.length > 0) parts.push('import { ' + values.join(', ') + ' } from ' + fromPart + ';');
    return parts.join('\n');
  });
  return out;
}
const rendered = new Map();
const interfaceNames = new Set();
for (const rel of PRODUCT_FILES) {
  const from = resolve(SELF_ROOT, rel);
  if (!existsSync(from)) fail('被测产品文件缺失：' + rel);
  const src = readFileSync(from, 'utf8');
  rendered.set(rel, src);
  for (const m of src.matchAll(/export\s+interface\s+(\w+)/g)) interfaceNames.add(m[1]);
}
const written = [];
for (const rel of PRODUCT_FILES) {
  const to = resolve(tree, rel.replace(/\.ets$/, '.ts'));
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, toRunnable(rel.replace(/\.ets$/, '.ts'), rendered.get(rel), interfaceNames), 'utf8');
  written.push(to);
}

// 3b) 重放边界 stub（只写进 .tmp/tree，不进产品树；README 证据边界）。
const stubs = new Map();
stubs.set(STUB_KIT, [
  '// case 替身：@kit.ArkTS 的 util.generateRandomUUID（固定 UUID 便于 golden 与重放逐字对比）',
  'export const util = {',
  "  generateRandomUUID(_entropyCache: boolean = false): string { return '00000000-0000-4000-8000-000000000001'; }",
  '};',
].join('\n'));
stubs.set(STUB_NETWORK, [
  '// case 替身：@kit.NetworkKit connection 空壳（AddBookUseCase 只经 NetworkUtils.getBaseUrl，不读联网状态）',
  'export const connection = {',
  '  NetBearType: { BEARER_CELLULAR: 0, BEARER_WIFI: 1, BEARER_BLUETOOTH: 2, BEARER_ETHERNET: 3, BEARER_VPN: 4 },',
  '  getDefaultNetSync() { return { netId: 0 }; },',
  '  getNetCapabilitiesSync() { return { bearerTypes: [] }; },',
  '  getConnectionPropertiesSync() { return { linkAddresses: [] }; },',
  '};',
].join('\n'));
stubs.set(STUB_PERF, [
  '// case 替身：@kit.PerformanceAnalysisKit hilog 空壳（AppLog 只在错误路径打日志）',
  'export const hilog = { debug: () => void 0, info: () => void 0, warn: () => void 0, error: () => void 0 };',
].join('\n'));
stubs.set('entry/src/main/ets/data/entities/Book.ts', [
  '// case 替身：上游 data/entities/Book（本 case 只验 AddBook 编排与 GetReadRecordOverview 统计，不验实体其它方法）',
  'export class Book {',
  "  bookUrl: string = '';",
  "  origin: string = '';",
  "  originName: string = '';",
  "  name: string = '';",
  "  author: string = '';",
  '  totalChapterNum: number = 0;',
  '  durChapterIndex: number = 0;',
  '  durChapterPos: number = 0;',
  '  durChapterTitle: string | null = null;',
  '  durChapterTime: number = 0;',
  '  order: number = 0;',
  '  group: number = 0;',
  '  type: number = 0;',
  '  wordCount: string | null = null;',
  '  readConfig: object | null = null;',
  '}',
].join('\n'));
stubs.set('entry/src/main/ets/data/entities/BookChapter.ts', [
  '// case 替身：上游 data/entities/BookChapter（只承载 AddBook 目录传参）',
  'export class BookChapter {',
  "  title: string = '';",
  "  url: string = '';",
  '  index: number = 0;',
  "  bookUrl: string = '';",
  '}',
].join('\n'));
stubs.set('entry/src/main/ets/data/entities/BookSource.ts', [
  '// case 替身：上游 data/entities/BookSource（AddBook 只读 bookSourceUrl/bookSourceName/bookUrlPattern）',
  'export class BookSource {',
  "  bookSourceUrl: string = '';",
  "  bookSourceName: string = '';",
  '  bookUrlPattern: string | null = null;',
  '}',
].join('\n'));
stubs.set('entry/src/main/ets/data/entities/ReadRecord.ts', [
  '// case 替身：上游 data/entities/readRecord/ReadRecord（GetReadRecordOverview 只读字段）',
  'export class ReadRecord {',
  "  deviceId: string = '';",
  "  bookName: string = '';",
  "  bookAuthor: string = '';",
  '  readTime: number = 0;',
  '  lastRead: number = 0;',
  '}',
].join('\n'));
stubs.set('entry/src/main/ets/data/entities/ReadRecordDetail.ts', [
  '// case 替身：上游 data/entities/readRecord/ReadRecordDetail（GetReadRecordOverview 只读字段）',
  'export class ReadRecordDetail {',
  "  deviceId: string = '';",
  "  bookName: string = '';",
  "  bookAuthor: string = '';",
  "  date: string = '';",
  '  readTime: number = 0;',
  '  readWords: number = 0;',
  '  firstReadTime: number = 0;',
  '  lastReadTime: number = 0;',
  '}',
].join('\n'));
stubs.set('entry/src/main/ets/data/entities/ReadRecordSession.ts', [
  '// case 替身：上游 ReadRecordSession（ReadRecordModels 只把它当类型用）',
  'export class ReadRecordSession {',
  '  id: number = 0;',
  '}',
].join('\n'));
for (const [rel, content] of stubs) {
  const to = resolve(tree, rel);
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, content, 'utf8');
}

// 4) 结构守卫（§5.1 替换即删除）：ui 旧实现不得复活，Screen 改 import 规范路径。
const OLD_UI = 'entry/src/main/ets/ui/book/readRecord/ReadRecordOverviewUseCase.ets';
if (existsSync(resolve(SELF_ROOT, OLD_UI))) {
  fail('旧实现仍在（§5.1 替换即删除）：' + OLD_UI);
}
const CANONICAL = 'entry/src/main/ets/domain/usecase/readRecord/GetReadRecordOverviewUseCase.ets';
if (!existsSync(resolve(SELF_ROOT, CANONICAL))) {
  fail('规范路径实现缺失：' + CANONICAL);
}
const screen = readFileSync(resolve(SELF_ROOT, 'entry/src/main/ets/ui/book/readRecord/ReadRecordOverviewScreen.ets'), 'utf8');
if (!screen.includes("from '../../../domain/usecase/readRecord/GetReadRecordOverviewUseCase'")) {
  fail('ReadRecordOverviewScreen.ets 未 import 规范路径 GetReadRecordOverviewUseCase');
}

process.stdout.write(JSON.stringify({
  ok: true,
  closure,
  closureFiles: copied.length,
  closureBytes: copied.reduce((n, c) => n + c.bytes, 0),
  productPins: 18,
  tree,
  treeFiles: written.length + stubs.size,
  guards: { oldUiRemoved: true, canonicalExists: true, screenImportsCanonical: true },
}) + '\n');
