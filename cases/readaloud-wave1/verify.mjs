#!/usr/bin/env node
/**
 * cases/readaloud-wave1/verify.mjs —— 「朗读波1：起播接线 + 进度回写 + 引擎清单」证据（issue #396）。
 *
 * 被测物（产品真身，非转写）：
 *   entry/src/main/ets/help/audio/ReadAloudEngineCatalog.ets   （引擎清单 + 「选择 → ttsEngine」序列化）
 *   entry/src/main/ets/service/audio/ReadAloudWiring.ets       （端口实现：HTTP 源 / 章节正文 / 进度落盘）
 *   entry/src/main/ets/service/audio/BaseReadAloudService.ets  （进度回写 updateProgress）
 *   entry/src/main/ets/di/AppModule.ets                        （组合根装配行）
 *   entry/src/main/ets/service/audio/ReadAloudDeps.ets + ui/book/readaloud/{ReadAloudViewModel}.ets、config/ReadAloudConfigContent.ets
 *   entry/src/main/ets/view/ReaderView.ets                      （起播注入点）
 * 上游对照（pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd；本机工作副本 /mnt/d/Project/legado-with-MD3）：
 *   ui/book/read/ReadAloudDelegate.kt:142-178、ui/book/readaloud/player/ReadAloudPlayerCoordinator.kt:87-110,382-398,424
 *   service/readaloud/ReadAloudBookSession.kt:192-224、service/BaseReadAloudService.kt:753,886,918,1851
 *
 * 阶段：
 *   s1 source-checks   源级判据：装配点唯一 / 起播注入点 / 进度回写挂点 / 引擎清单消费方 / 上游锚点在文件头
 *   s2 behavior        行为重放：把产品 .ets 逐字复制成 .ts（只改写 import 指向替身），断言引擎清单与
 *                      「选择 → ttsEngine」映射的上游口径（ReadAloudPlayerCoordinator.kt:382-398）
 *
 * 证据边界（不许夸大）：
 *   - 无 golden：本卡是接线卡，正文 / 进度 / 引擎三面都不产 golden；s1 是源码级判据，s2 只覆盖纯函数映射。
 *   - s2 是行为重放，不是 ArkTS 运行时等价（PIPELINE 硬性规则 8）：替身面 = TtsEngineKind /
 *     TtsEngineDescriptor / TtsEngineRegistry.capability()，因此不覆盖 HttpTtsEngineRepository 的真实读库，
 *     也不覆盖引擎清单在 ArkUI 下拉里的渲染。
 *   - 设备项（起播真读正文、章末 books.durChapterPos 变化）未验证：不属本 case 判据。
 *
 * 用法（仓根）：
 *   node cases/readaloud-wave1/verify.mjs [--stage all|s1|s2] [--json]
 * 退出码：0 = 全 PASS；1 = 有 FAIL；2 = 用法。
 */
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const REPO = fileURLToPath(new URL('../../', import.meta.url));
const OUT = join(REPO, 'out', 'readaloud-wave1');
const E = join(REPO, 'entry/src/main/ets');
const ETS_CATALOG = join(E, 'help/audio/ReadAloudEngineCatalog.ets');
const ETS_WIRING = join(E, 'service/audio/ReadAloudWiring.ets');
const ETS_SERVICE = join(E, 'service/audio/BaseReadAloudService.ets');
const ETS_DEPS = join(E, 'service/audio/ReadAloudDeps.ets');
const ETS_VM = join(E, 'ui/book/readaloud/ReadAloudViewModel.ets');
const ETS_CONFIG = join(E, 'ui/book/readaloud/config/ReadAloudConfigContent.ets');
const ETS_READER = join(E, 'view/ReaderView.ets');
const ETS_APPMODULE = join(E, 'di/AppModule.ets');
const ETS_BOOKDAO = join(E, 'data/BookDaoImpl.ets');

// #459 产品依赖显式钉（钉形① pair；判据主源 scripts/check-case-pin-drift.mjs:96-101）。
// 上表 README「固定产物（sha256）」是同一读数的文档面；此处是机器面（--changed 判定用）。
const PRODUCTS = [
  ['entry/src/main/ets/help/audio/ReadAloudEngineCatalog.ets',
   '40821ce9beddae5f11148e6635e36fedffc63e5c3fd58c5005860fa897dae4d7'],
  ['entry/src/main/ets/service/audio/ReadAloudWiring.ets',
   '1ccbbc0b58e5693310fe8e204f980a8d6336dc8de21326c7acaf6a6d547bf5fa'],
  ['entry/src/main/ets/service/audio/BaseReadAloudService.ets',
   '2303c8e911129759bbf4bf41b3910b1e4482bcaada88c5af128c213700cd320e'],
  ['entry/src/main/ets/service/audio/ReadAloudDeps.ets',
   '3e43554781d3766adc872e92ea0332b8b4f0646136d5f085f04d638965026c52'],
  ['entry/src/main/ets/ui/book/readaloud/ReadAloudViewModel.ets',
   '88bcf9f18780630c6cf549b9fc78efccb032345fe06695e6a15aa9beba0c29ee'],
  ['entry/src/main/ets/ui/book/readaloud/config/ReadAloudConfigContent.ets',
   '46030ab2eb447ebc5ea4f8faf97c6e7a8c8169366bdf72dd73c0ca02bf544f84'],
  ['entry/src/main/ets/view/ReaderView.ets',
   '7d503cb669570b97f5c2110257b5d36632e926e2f6959732408761ad92b8a1f6'],
  ['entry/src/main/ets/di/AppModule.ets',
   '039a27f66d632500685edc13b7ca9c466644599eb3901cc59c7da268fb321df1'],
  ['entry/src/main/ets/data/BookDaoImpl.ets',
   'a13244c544f0ef979343804fa90af18ab5b75bdd6571984273f3acafee9c1822'],
];

const STAGES = ['s1', 's2'];
const USAGE = 'usage: node cases/readaloud-wave1/verify.mjs [--stage all|s1|s2] [--json]';

function usageFail(msg) {
  process.stderr.write('verify.mjs: ' + msg + '\n' + USAGE + '\n');
  process.exit(2);
}

const argv = process.argv.slice(2);
const args = { stage: 'all', json: false };
for (let i = 0; i < argv.length; i++) {
  const a = argv[i];
  if (a === '--stage') {
    const v = argv[++i];
    if (v !== 'all' && STAGES.indexOf(v) < 0) usageFail('unknown stage: ' + v);
    args.stage = v;
  } else if (a === '--json') {
    args.json = true;
  } else if (a === '-h' || a === '--help') {
    process.stdout.write(USAGE + '\n');
    process.exit(0);
  } else {
    usageFail('unknown arg: ' + a);
  }
}
const wanted = args.stage === 'all' ? STAGES : [args.stage];

/** 数一段文本里某个正则出现几次 */
function countOf(text, re) {
  const m = text.match(re);
  return m === null ? 0 : m.length;
}

function stageS1() {
  for (const p of [ETS_CATALOG, ETS_WIRING, ETS_SERVICE, ETS_DEPS, ETS_CONFIG, ETS_READER, ETS_APPMODULE, ETS_BOOKDAO]) {
    if (!existsSync(p)) {
      return { pass: false, items: 1, assertions: [{ name: 's1.product-file-present', pass: false, detail: 'missing ' + p }], detail: 'FAIL product file missing' };
    }
  }
  const catalog = readFileSync(ETS_CATALOG, 'utf8');
  const wiring = readFileSync(ETS_WIRING, 'utf8');
  const service = readFileSync(ETS_SERVICE, 'utf8');
  const deps = readFileSync(ETS_DEPS, 'utf8');
  const vm = readFileSync(ETS_VM, 'utf8');
  const config = readFileSync(ETS_CONFIG, 'utf8');
  const reader = readFileSync(ETS_READER, 'utf8');
  const app = readFileSync(ETS_APPMODULE, 'utf8');
  const bookDao = readFileSync(ETS_BOOKDAO, 'utf8');
  const checks = [];
  const add = (name, pass, detail) => checks.push({ name: name, pass: pass, detail: detail });

  // ① 起播接线：装配点全仓唯一（di/AppModule.init），判据「configure 调用点 0 → 1」
  const allText = [catalog, wiring, service, deps, vm, config, reader, app].join('\n');
  const appConfigure = countOf(app, /ReadAloudDeps\.shared\(\)\.configure\(/g);
  const otherConfigure = countOf(allText, /ReadAloudDeps\.shared\(\)\.configure\(/g) - appConfigure;
  add('s1.configure-call-count', appConfigure === 1 && otherConfigure === 0,
    'AppModule=' + appConfigure + ' elsewhere=' + otherConfigure);
  add('s1.isWired-true', deps.indexOf('isWired(): boolean') >= 0 &&
    deps.indexOf('this.voiceDao !== null && this.castDao !== null && this.chapterLoader !== null') >= 0 &&
    vm.indexOf('deps.isWired()') >= 0 && config.indexOf('engineEntries') >= 0,
    'deps.isWired() 由 ViewModel 读取（depsReady）');
  add('s1.applyTo-injection-points',
    countOf(vm, /deps\.applyTo\(ReadAloud\.shared\(\)\)/g) === 1 &&
    countOf(reader, /ReadAloudDeps\.shared\(\)\.applyTo\(ReadAloud\.shared\(\)\)/g) === 1,
    'ViewModel + ReaderView 各 1 处（起播注入点）');
  add('s1.chapter-loader-wired',
    app.indexOf('createReadAloudChapterLoader(') >= 0 && app.indexOf('loadChapterContent(book, chapter)') >= 0 &&
    wiring.indexOf('createContentProcessor(') >= 0 && wiring.indexOf('SemanticChapterBridge.semanticBody(') >= 0,
    '组合根建 loader（AppModule 传 parser.loadChapterContent，wiring 走 ContentProcessor + 语义投影）');

  // ② 进度回写：BookDao.upReadAloudProgress 调用点 0 → 1；挂点齐备
  const appProgressCall = countOf(app, /AppModule\.bookDao!\.upReadAloudProgress\(/g);
  add('s1.upReadAloudProgress-call-count',
    appProgressCall === 1 && bookDao.indexOf('async upReadAloudProgress(') >= 0 &&
    service.indexOf('export interface ReadAloudProgressSink') >= 0,
    '唯一落库调用在 di/AppModule（端口声明在 service，实现在 data/BookDaoImpl.ets）：' + appProgressCall);
  add('s1.progress-sink-hooks',
    service.indexOf('setProgressSink(sink: ReadAloudProgressSink | null)') >= 0 &&
    countOf(service, /this\.updateProgress\(/g) >= 2 &&
    service.indexOf('this.updateProgress(progress, true)') >= 0 &&
    countOf(app, /setProgressSink\(new WriteFunctionProgressSink/g) === 1,
    '段末节流 + pause / 换章 / 章末 / stop 强制；装配点 1');
  add('s1.progress-throttle-and-guard',
    service.indexOf('now - this.lastSavedAt < 1000') >= 0 && service.indexOf('this.chapterIndex < 0 || this.bookUrl.length === 0') >= 0,
    '上游 ReadAloudBookSession.kt:195-196,208 的两条守卫在');

  // ③ 引擎清单：消费方存在（下拉有数据源）+ 选择落 PreferKey.ttsEngine
  add('s1.engine-catalog-consumer',
    config.indexOf("from '../../../../help/audio/ReadAloudEngineCatalog'") >= 0 &&
    config.indexOf('ReadAloudEngineCatalog.load(') >= 0 &&
    app.indexOf("from '../service/audio/ReadAloudWiring'") >= 0,
    '设置页消费 catalog；AppModule 消费 wiring（两新文件都在可达图）');
  add('s1.engine-selection-writes-prefer',
    config.indexOf('SettingsGateways.readAloud.update(') >= 0 && config.indexOf('next.ttsEngine = value.length > 0 ? value : null;') >= 0 &&
    config.indexOf('entryValues: this.engineValues()') >= 0,
    'DropdownRow → selectEngine → PreferKey.ttsEngine（appTtsEngine）');
  add('s1.upstream-anchors',
    catalog.indexOf('ReadAloudDelegate.kt:142-178') >= 0 && catalog.indexOf('ReadAloudPlayerCoordinator.kt:382-398') >= 0 &&
    service.indexOf('ReadAloudBookSession.kt:192-224') >= 0 && wiring.indexOf('ReadAloudBookSession.kt:213-223') >= 0,
    '三处上游锚点写在被测文件头（可复核）');

  const passed = checks.filter((c) => c.pass).length;
  return { pass: passed === checks.length, items: checks.length, assertions: checks, detail: passed + '/' + checks.length + ' checks passed' };
}

/** 把产品 .ets 逐字复制成 .ts：只改写 import 指向（引擎面替身 -> ./stubs.ts） */
const STUBS = [
  'export class TtsEngineDescriptor {',
  '  constructor(id, kind, sourceId, displayName, providerName = "", supportsVoiceDiscovery = false, loginUrl = "") {',
  '    this.id = id; this.kind = kind; this.sourceId = sourceId; this.displayName = displayName;',
  '    this.providerName = providerName; this.supportsVoiceDiscovery = supportsVoiceDiscovery; this.loginUrl = loginUrl;',
  '  }',
  '}',
  'export const TtsEngineKind = { System: "System", Cloud: "Cloud", Http: "Http" };',
  'export class TtsCapability { constructor() { this.available = false; this.reason = ""; this.providerName = ""; } }',
  'export const TtsEngineRegistry = {',
  '  current: new TtsCapability(),',
  '  capability() { return this.current; },',
  '};',
  ''
].join('\n');

function materialize() {
  const srcDir = join(OUT, 'src');
  mkdirSync(srcDir, { recursive: true });
  const text = readFileSync(ETS_CATALOG, 'utf8');
  const rewritten = text
    .replace("import { HttpTtsEngineGateway } from '../../domain/gateway/HttpTtsEngineGateway';",
      "import type { HttpTtsEngineGateway } from './stubs.ts';")
    .replace("from '../../domain/model/readaloud/TtsCatalogModels';", "from './stubs.ts';")
    .replace("from './TtsEnginePort';", "from './stubs.ts';");
  writeFileSync(join(srcDir, 'ReadAloudEngineCatalog.ts'), rewritten);
  writeFileSync(join(srcDir, 'stubs.ts'), STUBS);
  return { srcDir };
}

async function stageS2() {
  const materialized = materialize();
  const stubMod = await import(pathToFileURL(join(materialized.srcDir, 'stubs.ts')).href);
  const mod = await import(pathToFileURL(join(materialized.srcDir, 'ReadAloudEngineCatalog.ts')).href);
  const Catalog = mod.ReadAloudEngineCatalog;
  const Entry = mod.ReadAloudEngineEntry;
  const Kind = stubMod.TtsEngineKind;
  const Registry = stubMod.TtsEngineRegistry;
  const Capability = stubMod.TtsCapability;
  const Descriptor = stubMod.TtsEngineDescriptor;
  const checks = [];
  const add = (name, pass, detail) => checks.push({ name: name, pass: pass, detail: detail === undefined ? '' : detail });

  // 场景 1：未接线（httpEngines = null）→ 只有系统项；上游缺省项恒在清单首行
  Registry.current = new Capability();
  const only = await Catalog.load(null);
  add('s2.1 system-only-when-unwired', only.length === 1 && only[0].id === 'system' && only[0].kind === Kind.System,
    'len=' + only.length + ' id=' + only[0].id);

  // 场景 2：系统源 + 3 个 HTTP 源 → 4 项且系统在前（上游 ReadAloudDelegate.kt:147-173 buildList 顺序）
  const gateway = {
    async observeAll() {
      return [
        new Descriptor('http:11', Kind.Http, '11', 'source-a', 'HTTP TTS', false, ''),
        new Descriptor('http:22', Kind.Http, '22', 'source-b', 'HTTP TTS', false, ''),
        new Descriptor('http:33', Kind.Http, '33', 'source-c', 'HTTP TTS', false, ''),
      ];
    },
  };
  const list = await Catalog.load(gateway);
  add('s2.2 catalog-size-and-order',
    list.length === 4 && list[0].id === 'system' && list[1].id === 'http:11' && list[3].id === 'http:33',
    'ids=' + list.map((e) => e.id).join(','));

  // 场景 3：HTTP → 源 id 原样（上游 ReadAloudPlayerCoordinator.kt:383）
  add('s2.3 http-pref-value', Catalog.toPreferenceValue(list[1]) === '11', 'value=' + Catalog.toPreferenceValue(list[1]));

  // 场景 4：SYSTEM 且 engineId 空 → null（上游 :384-386 的 null 分支）
  const sysDefault = new Entry();
  sysDefault.kind = Kind.System;
  sysDefault.engineId = '';
  sysDefault.displayName = '系统语音合成';
  add('s2.4 system-default-null', Catalog.toPreferenceValue(sysDefault) === null, 'value=' + Catalog.toPreferenceValue(sysDefault));

  // 场景 5/6：SYSTEM 非空 → SelectItem JSON，字段名与上游 lib/dialogs/SelectItem.kt:4-7 的 title / value 一致
  const sysNamed = new Entry();
  sysNamed.kind = Kind.System;
  sysNamed.engineId = 'core-speech';
  sysNamed.displayName = 'Core Speech Kit';
  const json = Catalog.toPreferenceValue(sysNamed);
  let parsed = null;
  try { parsed = JSON.parse(json); } catch (e) { parsed = null; }
  add('s2.5 system-selectitem-json',
    parsed !== null && parsed.title === 'Core Speech Kit' && parsed.value === 'core-speech',
    'json=' + json);
  add('s2.6 selectitem-field-names',
    parsed !== null && Object.keys(parsed).sort().join(',') === 'title,value',
    'keys=' + (parsed === null ? 'none' : Object.keys(parsed).sort().join(',')));

  // 场景 7：Cloud 不在本卡清单（两源）→ 不猜值
  const cloud = new Entry();
  cloud.kind = Kind.Cloud;
  cloud.engineId = 'engine-x';
  add('s2.7 cloud-not-converted', Catalog.toPreferenceValue(cloud) === null, 'value=' + Catalog.toPreferenceValue(cloud));

  // 场景 8/9：系统源能力项——注册了平台实现时 engineId = providerName、可用；未注册时 available = false + reason
  const available = new Capability();
  available.available = true;
  available.providerName = 'Core Speech Kit';
  available.reason = '';
  Registry.current = available;
  const sysOk = Catalog.systemEntry();
  add('s2.8 system-entry-available',
    sysOk.available === true && sysOk.engineId === 'Core Speech Kit' && sysOk.reason === '',
    'engineId=' + sysOk.engineId + ' available=' + sysOk.available);
  const missing = new Capability();
  missing.available = false;
  missing.providerName = '';
  missing.reason = '当前构建 SDK 不提供语音合成 API';
  Registry.current = missing;
  const sysBad = Catalog.systemEntry();
  add('s2.9 system-entry-unavailable',
    sysBad.available === false && sysBad.engineId === '' && sysBad.reason.length > 0,
    'available=' + sysBad.available + ' engineId=<' + sysBad.engineId + '> reason=' + sysBad.reason);

  const passed = checks.filter((c) => c.pass).length;
  return { pass: passed === checks.length, items: checks.length, scenarios: 9, assertions: checks, detail: passed + '/' + checks.length + ' assertions passed' };
}

const results = {};
if (wanted.indexOf('s1') >= 0) { results.s1 = stageS1(); }
if (wanted.indexOf('s2') >= 0) { results.s2 = await stageS2(); }

const keys = Object.keys(results);
const pass = keys.every((k) => results[k].pass === true);
const items = keys.reduce((n, k) => n + (results[k].items || 0), 0);
const evidence = { case: 'readaloud-wave1', pass: pass, items: items, stages: results };
mkdirSync(OUT, { recursive: true });
writeFileSync(join(OUT, 'evidence.json'), JSON.stringify(evidence, null, 2) + '\n');
if (args.json) {
  process.stdout.write(JSON.stringify(evidence) + '\n');
} else {
  for (const k of keys) { process.stdout.write(k + ': ' + (results[k].pass ? 'PASS' : 'FAIL') + ' - ' + results[k].detail + '\n'); }
  process.stdout.write('result: ' + (pass ? 'PASS' : 'FAIL') + ' (items=' + items + ')\n');
}
process.exit(pass ? 0 : 1);
