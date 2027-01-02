#!/usr/bin/env node
/**
 * cases/cachebook-host-wire/verify.mjs —— 「CacheBookService 平台宿主接线（卡 A，issue #773）」证据。
 *
 * 被测物（产品真身，非转写）：
 *   entry/src/main/ets/service/cachebook/CacheBookServicePlatform.ets （平台宿主 Host/Context + Builder + DataPort 适配）
 *   entry/src/main/ets/service/CacheBookService.ets                  （端口接口 12+1+3+10 方法，方法清单从本文件派生）
 *   entry/src/main/ets/di/AppModule.ets                              （组合根：宿主构造 + CacheBook.install 第 5 参 + getter）
 *   entry/src/main/ets/entryability/EntryAbility.ets                 （onNewWant + 冷启 launchWant 动作回链）
 *   entry/src/main/ets/pages/FlutterHostPage.ets / pages/Index.ets   （AppModule.init 后 drainPending）
 *   entry/src/main/module.json5 + resources/base/element/string.json （KEEP_BACKGROUND_RUNNING 权限、base 6 项资源串）
 * 上游对照（pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd）：
 *   service/CacheBookService.kt（宿主端口面）、base/BaseService.kt（onCreate/onStartCommand/onDestroy 生命周期）。
 *
 * 阶段：
 *   s1 source-checks   源级接线读数：AppModule 第 5 参非 null / 宿主构造与 getter / 宿主 implements 方法清单（从接口派生）/
 *                      接口派生方法全覆盖 / EntryAbility 与 pages 回链锚点 / module.json5 权限 / 平台 API 与长时任务口径
 *   s2 behavior        宿主 Node 回放：把宿主 .ets 逐字复制成 .ts（只把 import 指向替身），桩 NotificationKit /
 *                      BackgroundTasksKit / AbilityKit(wantAgent) / hidebug / Logger / CacheBookService，断言生命周期序列、
 *                      动作排队与回链、CacheBookNotificationSpec 字段映射、DATA_TRANSFER 请求/进度/停止、DataPort 委托
 *
 * 证据边界（不许夸大）：
 *   - 无 golden：本卡是平台边界接线卡，宿主没有上游 Kotlin 产物可对拍；s1 是源码级判据，s2 只证宿主编排。
 *   - s2 是行为重放，不是 ArkTS 运行时等价（PIPELINE 硬性规则 8），也不证真实通知栏/长时任务/系统权限。
 *   - 仅宿主层：CacheBookModel.install 仍无调用点，下载未恢复（首次下载在 CacheBookModel.createRepository 抛错）。
 *
 * 用法（仓根）：
 *   node cases/cachebook-host-wire/verify.mjs [--stage all|s1|s2] [--json]
 * 退出码：0 = 全 PASS；1 = 有 FAIL；2 = 用法。
 */
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const REPO = fileURLToPath(new URL('../../', import.meta.url));
const OUT = join(REPO, 'out', 'cachebook-host-wire');
const E = join(REPO, 'entry/src/main/ets');
const HOST = join(E, 'service/cachebook/CacheBookServicePlatform.ets');
const SERVICE = join(E, 'service/CacheBookService.ets');
const APPMODULE = join(E, 'di/AppModule.ets');
const ENTRY = join(E, 'entryability/EntryAbility.ets');
const FLUTTER_PAGE = join(E, 'pages/FlutterHostPage.ets');
const INDEX_PAGE = join(E, 'pages/Index.ets');
const MODULE_JSON = join(REPO, 'entry/src/main/module.json5');
const STRINGS_JSON = join(REPO, 'entry/src/main/resources/base/element/string.json');

// #459 产品依赖显式钉（钉形① pair；判据主源 scripts/check-case-pin-drift.mjs:96-101）。
// README「固定产物（sha256）」是同一读数的文档面；此处是机器面（--changed 判定用）；prepare.mjs 同钉。
const PRODUCTS = [
  ['entry/src/main/ets/service/cachebook/CacheBookServicePlatform.ets',
   'c297b66e92b84d915db8d9e588f5b5f63325d7add6b81b994ee9e9dc74939172'],
  ['entry/src/main/ets/service/CacheBookService.ets',
   'ad3404b1aebd8d840a39d71c2f2d0e1042611de546f754eae3f5d4361b342393'],
  ['entry/src/main/ets/di/AppModule.ets',
   'b23e99bafaab28e7339f8b9c91fd4be0219ae3c213f56759f377cb9bc613c076'],
  ['entry/src/main/ets/entryability/EntryAbility.ets',
   '2c959780bbb75228a742ad5b963efffae7ef4f798bb659dd4767f81cdb7a1ea6'],
  ['entry/src/main/ets/pages/FlutterHostPage.ets',
   '18540f988d36374a1dd3cc624b7696f46344d6a64cbc8d89f2ed5a6b5508f093'],
  ['entry/src/main/ets/pages/Index.ets',
   '77738ab812277a18f308731a73b3a40c7207445d9661e97fade9cfcc1ceab0ef'],
  ['entry/src/main/resources/base/element/string.json',
   '06839ea4ca975031fdba9f0c5d50c8cacaf7f860d801d73a3e00f177e4c42b12'],
  ['entry/src/main/module.json5',
   '043778e69b5d31610b7df1fbe09a0ac3ebebdcc4b5d19e892f7f553d197ef772'],
  ['entry/src/main/ets/data/dao/BookChapterDao.ets',
   'fbe61ea49f4c8c05c9bfae1fc119d8d369196cfa93845af4f5fa0fcee1e335dd'],
  ['entry/src/main/ets/data/dao/BookDao.ets',
   'e576b4b446a8e5881fa2acc46ea7e52b9c5daaabdf2dad57d253ac98f616c65b'],
  ['entry/src/main/ets/data/entities/BookChapter.ets',
   '97f6740671f8326c20e50cb6316784f8dc380e263619b5d7074d7e199cf52e80'],
  ['entry/src/main/ets/data/entities/Book.ets',
   'a5a847b4596133f08fa0cd8ecd3897d47e1514a695619b40308fb3bdb11a3581'],
];

const STAGES = ['s1', 's2'];
const USAGE = 'usage: node cases/cachebook-host-wire/verify.mjs [--stage all|s1|s2] [--json]';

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

function countOf(text, re) {
  const m = text.match(re);
  return m === null ? 0 : m.length;
}

/** 从接口声明派生方法名清单（2 空格缩进的 `name(` 行）；解析不到返回 null。 */
function interfaceMethods(text, name) {
  const start = text.indexOf('export interface ' + name + ' {');
  if (start < 0) return null;
  const open = text.indexOf('{', start);
  const close = text.indexOf('\n}', open);
  if (open < 0 || close < 0) return null;
  const body = text.slice(open + 1, close);
  const names = [];
  for (const line of body.split('\n')) {
    const m = line.match(/^\s{2}([A-Za-z_][A-Za-z0-9_]*)\s*\(/);
    if (m && names.indexOf(m[1]) < 0) names.push(m[1]);
  }
  return names;
}

/** 取导出类体（到行首 `}` 为止；本文件顶层类均为 0 缩进）。 */
function classBody(text, name) {
  const start = text.indexOf('export class ' + name + ' ');
  if (start < 0) return null;
  const open = text.indexOf('{', start);
  if (open < 0) return null;
  const rest = text.slice(open + 1);
  const m = rest.match(/\n\}/);
  if (!m) return null;
  return rest.slice(0, m.index);
}

function hasMethod(body, name) {
  const re = new RegExp('\\n  (?:private |public |protected |static |async )*' + name + '\\s*\\(');
  return re.test(body);
}

/** 取一次调用的顶层参数（括号配平，跳过字符串）。 */
function callArgs(text, callee) {
  const start = text.indexOf(callee + '(');
  if (start < 0) return null;
  let i = start + callee.length + 1;
  let depth = 1;
  let quote = '';
  let cur = '';
  const out = [];
  for (; i < text.length; i++) {
    const ch = text[i];
    if (quote !== '') {
      cur += ch;
      if (ch === '\\') { cur += text[++i]; continue; }
      if (ch === quote) quote = '';
      continue;
    }
    if (ch === "'" || ch === '"' || ch === '`') { quote = ch; cur += ch; continue; }
    if (ch === '(') { depth++; cur += ch; continue; }
    if (ch === ')') {
      depth--;
      if (depth === 0) { out.push(cur); return out.map((s) => s.trim()); }
      cur += ch;
      continue;
    }
    if (ch === ',' && depth === 1) { out.push(cur); cur = ''; continue; }
    cur += ch;
  }
  return null;
}

function stageS1() {
  const files = [HOST, SERVICE, APPMODULE, ENTRY, FLUTTER_PAGE, INDEX_PAGE, MODULE_JSON, STRINGS_JSON];
  for (const p of files) {
    if (!existsSync(p)) {
      return { pass: false, items: 1, assertions: [{ name: 's1.product-file-present', pass: false, detail: 'missing ' + p }], detail: 'FAIL product file missing' };
    }
  }
  const host = readFileSync(HOST, 'utf8');
  const service = readFileSync(SERVICE, 'utf8');
  const app = readFileSync(APPMODULE, 'utf8');
  const entry = readFileSync(ENTRY, 'utf8');
  const flutterPage = readFileSync(FLUTTER_PAGE, 'utf8');
  const indexPage = readFileSync(INDEX_PAGE, 'utf8');
  const moduleJson = readFileSync(MODULE_JSON, 'utf8');
  const checks = [];
  const add = (name, pass, detail) => checks.push({ name: name, pass: pass === true, detail: detail === undefined ? '' : String(detail) });

  add('s1.product-files-present', true, files.length + ' files');
  add('s1.appmodule-host-import',
    /import \{[^}]*CacheBookServicePlatformHost[^}]*CacheBookServiceDataPortImpl[^}]*\} from '\.\.\/service\/cachebook\/CacheBookServicePlatform'/.test(app),
    'AppModule 引宿主 + DataPortImpl');
  const installArgs = callArgs(app, 'CacheBook.install');
  const fifth = installArgs !== null && installArgs.length >= 5 ? installArgs[4] : null;
  add('s1.appmodule-install-fifth-arg',
    installArgs !== null && installArgs.length === 5 && fifth !== null && fifth !== 'null' && /cacheBookServiceHost/.test(fifth),
    'args=' + (installArgs === null ? 'null' : installArgs.length) + ' fifth=' + fifth);
  add('s1.appmodule-host-constructed',
    app.indexOf('AppModule.cacheBookServiceHostInstance = new CacheBookServicePlatformHost(') >= 0 &&
    app.indexOf('new CacheBookServiceDataPortImpl(AppModule.chapters, AppModule.book)') >= 0,
    'init 构造宿主 + DataPort 绑定 DAO');
  add('s1.appmodule-host-getter',
    app.indexOf('static get cacheBookServiceHost(): CacheBookServicePlatformHost') >= 0 &&
    app.indexOf('return AppModule.cacheBookServiceHostInstance;') >= 0,
    'getter 已加');
  add('s1.host-implements',
    host.indexOf('export class CacheBookServicePlatformHost implements CacheBookServiceHost, CacheBookServiceContext') >= 0 &&
    host.indexOf('export class CacheBookServiceDataPortImpl implements CacheBookServiceDataPort') >= 0 &&
    host.indexOf('export class CacheBookNotificationBuilderImpl implements CacheBookNotificationBuilder') >= 0,
    'Host+Context / DataPort / Builder 三处 implements');
  const iface = {
    host: interfaceMethods(service, 'CacheBookServiceHost'),
    context: interfaceMethods(service, 'CacheBookServiceContext'),
    data: interfaceMethods(service, 'CacheBookServiceDataPort'),
    builder: interfaceMethods(service, 'CacheBookNotificationBuilder'),
  };
  const hostBody = classBody(host, 'CacheBookServicePlatformHost');
  const dataBody = classBody(host, 'CacheBookServiceDataPortImpl');
  const builderBody = classBody(host, 'CacheBookNotificationBuilderImpl');
  function missingFor(names, body) {
    if (names === null || names.length === 0 || body === null) return ['<interface-or-class-unparsed>'];
    return names.filter((n) => !hasMethod(body, n));
  }
  const missHost = missingFor(iface.host, hostBody);
  add('s1.host-methods-host-derived', iface.host !== null && iface.host.length > 0 && missHost.length === 0,
    'derived=' + (iface.host === null ? 'null' : iface.host.length) + ' missing=' + missHost.join(','));
  const missContext = missingFor(iface.context, hostBody);
  add('s1.host-methods-context-derived', iface.context !== null && iface.context.length > 0 && missContext.length === 0,
    'derived=' + (iface.context === null ? 'null' : iface.context.length) + ' missing=' + missContext.join(','));
  const missData = missingFor(iface.data, dataBody);
  add('s1.host-methods-data-port-derived', iface.data !== null && iface.data.length > 0 && missData.length === 0,
    'derived=' + (iface.data === null ? 'null' : iface.data.length) + ' missing=' + missData.join(','));
  const missBuilder = missingFor(iface.builder, builderBody);
  add('s1.host-methods-builder-derived', iface.builder !== null && iface.builder.length > 0 && missBuilder.length === 0,
    'derived=' + (iface.builder === null ? 'null' : iface.builder.length) + ' missing=' + missBuilder.join(','));
  add('s1.entryability-onnewWant',
    entry.indexOf('onNewWant(want: Want, launchParams: AbilityConstant.LaunchParam): void') >= 0 &&
    entry.indexOf('super.onNewWant(want, launchParams);') >= 0 &&
    entry.indexOf('CacheBookServicePlatformHost.dispatchWant(want);') >= 0,
    'onNewWant 先 super 再 dispatchWant');
  add('s1.entryability-cold-launch-want',
    entry.indexOf('const launchWant: Want | undefined = this.launchWant;') >= 0 &&
    countOf(entry, /CacheBookServicePlatformHost\.dispatchWant\(/g) === 2,
    'onCreate 读 launchWant + onNewWant，共 2 处 dispatchWant');
  add('s1.pages-drain-after-init',
    countOf(flutterPage, /AppModule\.cacheBookServiceHost\.drainPending\(\)/g) === 1 &&
    fluentDrainAfterInit(flutterPage) &&
    countOf(indexPage, /AppModule\.cacheBookServiceHost\.drainPending\(\)/g) === 1 &&
    fluentDrainAfterInit(indexPage),
    'FlutterHostPage/Index 各 1 处且晚于 AppModule.init');
  add('s1.module-keep-background-permission',
    moduleJson.indexOf('ohos.permission.KEEP_BACKGROUND_RUNNING') >= 0,
    'module.json5 权限仍在');
  const apiAnchors = [
    'notificationManager.publish(',
    'backgroundTaskManager.startBackgroundRunning(',
    'backgroundTaskManager.stopBackgroundRunning(',
    'backgroundTaskManager.updateDataTransferProgress(',
    'wantAgent.getWantAgent(',
    'hidebug.getAppVMMemoryInfo()',
    'hidebug.getAppMemoryLimit()',
    "from '../../utils/AppLog'",
    "from '@kit.NotificationKit'",
    "from '@kit.BackgroundTasksKit'",
    "from '@kit.AbilityKit'",
    "from '@ohos.hidebug'",
  ];
  const missingApis = apiAnchors.filter((a) => host.indexOf(a) < 0);
  add('s1.host-platform-apis', missingApis.length === 0, 'missing=' + missingApis.join(' | '));
  add('s1.host-continuous-task-request',
    host.indexOf('new backgroundTaskManager.ContinuousTaskRequest()') >= 0 &&
    host.indexOf('backgroundTaskManager.BackgroundTaskMode.MODE_DATA_TRANSFER') >= 0 &&
    host.indexOf('backgroundTaskManager.BackgroundTaskSubmode.SUBMODE_LIVE_VIEW_NOTIFICATION') >= 0 &&
    host.indexOf('request.backgroundTaskModes =') >= 0 &&
    host.indexOf('request.backgroundTaskSubmodes =') >= 0,
    'API 21+ ContinuousTaskRequest + DATA_TRANSFER + LIVE_VIEW');
  add('s1.stop-background-by-id-only',
    host.indexOf('backgroundTaskManager.stopBackgroundRunning(this.context, taskId)') >= 0 &&
    !/stopBackgroundRunning\(\s*this\.context\s*\)/.test(host),
    '只按 continuousTaskId 停，不用无 ID 重载（会取消全部长时任务）');
  add('s1.host-no-appmodule-import',
    !/from '\.\.\/\.\.\/di\/AppModule'/.test(host) && !hasCodeReference(host, 'AppModule.'),
    '宿主不反向依赖组合根');
  const hostImports = (app.indexOf("from '../service/cachebook/CacheBookServicePlatform'") >= 0 ? 1 : 0) +
    (entry.indexOf("from '../service/cachebook/CacheBookServicePlatform'") >= 0 ? 1 : 0);
  add('s1.host-imported-by-product', hostImports >= 2, 'AppModule+EntryAbility imports=' + hostImports);
  add('s1.host-file-extension-ets-only', HOST.endsWith('.ets') && existsSync(HOST), 'new host is .ets');

  const passed = checks.filter((c) => c.pass).length;
  return { pass: passed === checks.length, items: checks.length, assertions: checks, detail: passed + '/' + checks.length + ' checks passed' };
}

function codeOnly(text) {
  return text.split('\n').filter((line) => {
    const t = line.trim();
    return !(t.startsWith('*') || t.startsWith('/*') || t.startsWith('//'));
  }).join('\n');
}

function hasCodeReference(text, needle) {
  return codeOnly(text).indexOf(needle) >= 0;
}

function fluentDrainAfterInit(text) {
  const initPos = text.indexOf('await AppModule.init(') >= 0 ? text.indexOf('await AppModule.init(') : text.indexOf('AppModule.init(');
  const drainPos = text.indexOf('AppModule.cacheBookServiceHost.drainPending()');
  return initPos >= 0 && drainPos >= 0 && initPos < drainPos;
}

// Node 回放替身（@kit.* / @ohos.hidebug / Logger / CacheBookService 边界）
const STUB_LINES = [
  'export const __state = {',
  '  events: [], logs: [], wantAgentInfos: [], publish: [], cancel: [], bgStart: [], bgStop: [], transferProgress: [],',
  '};',
  'export function __reset() {',
  '  __state.events.length = 0; __state.logs.length = 0; __state.wantAgentInfos.length = 0; __state.publish.length = 0;',
  '  __state.cancel.length = 0; __state.bgStart.length = 0; __state.bgStop.length = 0; __state.transferProgress.length = 0;',
  '}',
  'export const common = {};',
  'export class BusinessError extends Error {}',
  'export class Want {}',
  'export class WantAgent {}',
  'export const wantAgent = {',
  '  OperationType: { START_ABILITY: 2 },',
  '  getWantAgent(info) {',
  '    __state.wantAgentInfos.push(JSON.parse(JSON.stringify(info)));',
  '    return Promise.resolve({ agentFrom: info.requestCode });',
  '  },',
  '};',
  'export const backgroundTaskManager = {',
  '  BackgroundTaskMode: { MODE_DATA_TRANSFER: 1 },',
  '  BackgroundTaskSubmode: { SUBMODE_LIVE_VIEW_NOTIFICATION: 3 },',
  '  ContinuousTaskRequest: class {',
  '    constructor() { this.backgroundTaskModes = []; this.backgroundTaskSubmodes = []; this.wantAgent = null; }',
  '  },',
  '  startBackgroundRunning(context, request) {',
  '    __state.bgStart.push({ modes: request.backgroundTaskModes.slice(), submodes: request.backgroundTaskSubmodes.slice(), hasAgent: request.wantAgent !== null });',
  '    return Promise.resolve({ slotType: 2, contentType: 1, notificationId: 9001, continuousTaskId: 9000 });',
  '  },',
  '  stopBackgroundRunning(context, taskId) {',
  '    __state.bgStop.push(taskId === undefined ? null : taskId);',
  '    return Promise.resolve();',
  '  },',
  '  updateDataTransferProgress(context, data) {',
  '    __state.transferProgress.push(JSON.parse(JSON.stringify(data)));',
  '  },',
  '};',
  'export const notificationManager = {',
  '  ContentType: { NOTIFICATION_CONTENT_BASIC_TEXT: 0 },',
  '  SlotType: { SERVICE_INFORMATION: 2 },',
  '  publish(request) { __state.publish.push(request); return Promise.resolve(); },',
  '  cancel(id) { __state.cancel.push(id); return Promise.resolve(); },',
  '};',
  'export const hidebug = {',
  '  getAppVMMemoryInfo() { return { totalHeap: BigInt(4096), heapUsed: BigInt(1024), allArraySize: BigInt(0) }; },',
  '  getAppMemoryLimit() { return { rssLimit: BigInt(0), vssLimit: BigInt(0), vmHeapLimit: BigInt(0), vmTotalHeapSize: BigInt(8192) }; },',
  '};',
  'export class Logger {',
  "  static info(message) { __state.logs.push(['I', message]); }",
  "  static warn(message) { __state.logs.push(['W', message]); }",
  "  static error(message) { __state.logs.push(['E', message]); }",
  '}',
  'export class CacheBookNotificationSpec {',
  '  constructor() {',
  "    this.channelId = ''; this.smallIcon = ''; this.contentTitle = ''; this.contentText = '';",
  '    this.progressMax = 0; this.progress = 0; this.indeterminate = false; this.ongoing = false;',
  "    this.onlyAlertOnce = false; this.visibility = 0; this.actions = []; this.contentIntent = '';",
  '  }',
  '}',
  'export class CacheBookPendingIntent {',
  '  constructor(kind, code) { this.kind = kind; this.code = code; }',
  "  toString() { return this.kind + ':' + this.code; }",
  '}',
  'export class CacheBookRuntimeMemory {',
  '  constructor(usedMb, totalMb, maxMb) { this.usedMb = usedMb; this.totalMb = totalMb; this.maxMb = maxMb; }',
  '}',
  'export class CacheBookServiceIntent {',
  "  constructor(action = '') { this.action = action; this.extras = new Map(); }",
  '  putExtra(key, value) { this.extras.set(key, value); return this; }',
  '}',
  'export class CacheBookService {',
  '  static isRun = false;',
  '  constructor(gateway, host, data) {',
  '    this.gateway = gateway; this.host = host; this.data = data; this.lastStartId = 0;',
  "    __state.events.push('new');",
  '  }',
  "  onCreate() { CacheBookService.isRun = true; __state.events.push('onCreate'); }",
  '  onStartCommand(intent, flags, startId) {',
  '    this.lastStartId = startId;',
  "    __state.events.push('onStartCommand:' + startId + ':' + (intent === null ? 'null' : intent.action));",
  "    if (intent !== null && intent.action === 'stop') { this.host.stopSelf(); }",
  '    return 3;',
  '  }',
  "  onDestroy() { CacheBookService.isRun = false; __state.events.push('onDestroy'); }",
  '}',
  'export class CacheBookNotificationBuilder {}',
  'export class CacheBookServiceContext {}',
  'export class CacheBookServiceDataPort {}',
  'export class CacheBookServiceHost {}',
  'export class Book {}',
  'export class BookChapter {}',
  'export class BookChapterDao {}',
  'export class BookDao {}',
  'export class DownloadCacheSettingsGateway {}',
  '',
];

function materialize() {
  const dir = join(OUT, 'replay');
  mkdirSync(dir, { recursive: true });
  const src = readFileSync(HOST, 'utf8');
  // @ohos.hidebug 的 SDK 导出是 default（export default hidebug），回放桩用同名命名导出；rewrite 前把它转成命名 import。
  const rewritten = src.replace("import hidebug from '@ohos.hidebug';", "import { hidebug } from '@ohos.hidebug';")
    .replace(/from\s+'[^']+'/g, "from './__stubs.ts'");
  writeFileSync(join(dir, 'CacheBookServicePlatform.ts'), rewritten);
  writeFileSync(join(dir, '__stubs.ts'), STUB_LINES.join('\n'));
  return dir;
}

async function stageS2() {
  const dir = materialize();
  const stubs = await import(pathToFileURL(join(dir, '__stubs.ts')).href);
  const mod = await import(pathToFileURL(join(dir, 'CacheBookServicePlatform.ts')).href);
  const state = stubs.__state;
  const Host = mod.CacheBookServicePlatformHost;
  const Intent = stubs.CacheBookServiceIntent;
  const checks = [];
  const add = (name, pass, detail) => checks.push({ name: name, pass: pass === true, detail: detail === undefined ? '' : String(detail) });
  const tick = () => new Promise((resolve) => setTimeout(resolve, 0));
  const ctx = { abilityInfo: { bundleName: 'com.example.legado', name: 'EntryAbility' } };
  const gateway = { currentSettings: { cacheBookThreadCount: 2 } };
  const dataPort = { chapterCount: async () => 0, insertChapters: async () => {}, updateBook: async () => {} };

  // 0) 冷启排队：host 尚未构造时 dispatchWant → 静态 pendingActions；构造后 drainPending 投递
  stubs.__reset();
  Host.dispatchWant({ parameters: { cacheBookAction: 'stop' } });
  const host0 = new Host(ctx, gateway, dataPort);
  add('s2.no-dispatch-before-drain', state.events.length === 0, 'events=' + state.events.join(','));
  host0.drainPending();
  add('s2.cold-queue-drain', state.events.join(',') === 'new,onCreate,onStartCommand:1:stop', state.events.join(','));
  add('s2.stop-self-deferred', state.events.indexOf('onDestroy') < 0, 'after-drain=' + state.events.join(','));
  await tick();
  add('s2.stop-self-destroy-after-tick', state.events.join(',') === 'new,onCreate,onStartCommand:1:stop,onDestroy', state.events.join(','));

  // 1) 生命周期：懒建实例、startId 递增、stopSelf 微任务销毁、重启新建
  stubs.__reset();
  const host1 = new Host(ctx, gateway, dataPort);
  host1.startForegroundService(new Intent('start'));
  host1.startForegroundService(new Intent('pause'));
  add('s2.lazy-create-once', state.events.join(',') === 'new,onCreate,onStartCommand:1:start,onStartCommand:2:pause', state.events.join(','));
  host1.stopSelf();
  add('s2.stop-self-not-sync', state.events.indexOf('onDestroy') < 0, state.events.join(','));
  await tick();
  add('s2.stop-self-destroy', state.events[state.events.length - 1] === 'onDestroy', state.events.join(','));
  host1.startForegroundService(new Intent('start'));
  add('s2.restart-new-instance', state.events.slice(-3).join(',') === 'new,onCreate,onStartCommand:3:start', state.events.join(','));

  // 2) stopScheduled 期间新投递：先完成旧实例销毁，再投递新实例（防重入）
  stubs.__reset();
  const host2 = new Host(ctx, gateway, dataPort);
  host2.startForegroundService(new Intent('stop'));
  host2.startForegroundService(new Intent('resume'));
  add('s2.reentry-destroy-then-restart',
    state.events.join(',') === 'new,onCreate,onStartCommand:1:stop,onDestroy,new,onCreate,onStartCommand:2:resume',
    state.events.join(','));
  await tick();
  add('s2.reentry-no-double-destroy', state.events.filter((e) => e === 'onDestroy').length === 1, state.events.join(','));

  // 3) 通知 builder/spec 映射 + publish + DATA_TRANSFER 长时任务
  stubs.__reset();
  const host3 = new Host(ctx, gateway, new mod.CacheBookServiceDataPortImpl({ getChapterCount: async () => 0, insert: async () => {} }, { update: async () => {} }));
  const builder = host3.newNotificationBuilder('channel_download');
  const contentIntent = host3.activityPendingIntent('cacheActivity');
  const stopIntent = host3.servicePendingIntent('stop');
  const spec = builder.setSmallIcon('ic_download').setOngoing(true).setOnlyAlertOnce(true)
    .setContentTitle(host3.getString('offline_cache')).setContentText('Downloading')
    .setContentIntent(contentIntent).addAction('ic_stop_black_24dp', host3.getString('cancel'), stopIntent)
    .setVisibility(1).setProgress(5, 2, false).build();
  add('s2.builder-spec-snapshot',
    spec.channelId === 'channel_download' && spec.smallIcon === 'ic_download' && spec.ongoing === true &&
    spec.onlyAlertOnce === true && spec.contentTitle === 'Offline cache' && spec.contentText === 'Downloading' &&
    spec.progressMax === 5 && spec.progress === 2 && spec.indeterminate === false && spec.visibility === 1 &&
    spec.contentIntent === 'activity:cacheActivity' && spec.actions.length === 1 &&
    spec.actions[0] === 'ic_stop_black_24dp|Cancel|service:stop',
    JSON.stringify(spec));
  host3.startForeground(103, spec);
  await tick();
  const req = state.publish[state.publish.length - 1];
  add('s2.publish-basic-text',
    state.publish.length === 1 && req.id === 103 && req.content.notificationContentType === 0 &&
    req.content.normal.title === 'Offline cache' && req.content.normal.text === 'Downloading' &&
    req.content.normal.additionalText === '2/5' && req.isOngoing === true && req.isAlertOnce === true &&
    req.notificationSlotType === 2,
    'publish=' + state.publish.length);
  add('s2.publish-intents-and-action',
    req.wantAgent !== null && req.wantAgent !== undefined && Array.isArray(req.actionButtons) &&
    req.actionButtons.length === 1 && req.actionButtons[0].title === 'Cancel' &&
    req.actionButtons[0].wantAgent !== null && req.actionButtons[0].wantAgent !== undefined,
    'buttons=' + (req.actionButtons ? req.actionButtons.length : 0));
  const stopInfo = state.wantAgentInfos.find((info) => info.wants[0].parameters && info.wants[0].parameters.cacheBookAction === 'stop');
  add('s2.service-want-carries-action',
    stopInfo !== undefined && stopInfo.actionType === 2 && stopInfo.wants[0].bundleName === 'com.example.legado' &&
    stopInfo.wants[0].abilityName === 'EntryAbility' && typeof stopInfo.requestCode === 'number',
    'wantAgentInfos=' + state.wantAgentInfos.length);
  add('s2.continuous-task-request',
    state.bgStart.length === 1 && state.bgStart[0].modes.join(',') === '1' &&
    state.bgStart[0].submodes.join(',') === '3' && state.bgStart[0].hasAgent === true,
    JSON.stringify(state.bgStart));
  add('s2.progress-updated',
    state.transferProgress.length >= 1 &&
    state.transferProgress[0].continuousTaskId === 9000 &&
    state.transferProgress[0].progressInfo.title === 'Offline cache' &&
    state.transferProgress[0].progressInfo.fileName === 'Downloading' &&
    state.transferProgress[0].progressInfo.progressValue === 40,
    JSON.stringify(state.transferProgress));
  const spec2 = builder.setContentText('Done').setProgress(5, 5, false).build();
  host3.notify(103, spec2);
  await tick();
  add('s2.notify-no-duplicate-bg-task',
    state.bgStart.length === 1 && state.publish.length === 2 &&
    state.publish[1].content.normal.text === 'Done' &&
    state.transferProgress[state.transferProgress.length - 1].progressInfo.progressValue === 100,
    'bgStart=' + state.bgStart.length + ' publish=' + state.publish.length);
  host3.stopForeground(0);
  await tick();
  add('s2.stop-foreground-own-task-only',
    state.bgStop.length === 1 && state.bgStop[0] === 9000 && state.cancel.indexOf(103) >= 0,
    'bgStop=' + JSON.stringify(state.bgStop) + ' cancel=' + JSON.stringify(state.cancel));
  stubs.__reset();
  const host3b = new Host(ctx, gateway, dataPort);
  host3b.startForeground(103, spec);
  host3b.stopForeground(0);
  await tick();
  add('s2.stop-during-request-cancels-by-id',
    state.bgStop.length === 1 && state.bgStop[0] === 9000, 'bgStop=' + JSON.stringify(state.bgStop));

  // 4) 资源串（值从 base string.json 派生）+ 内存 + 日志 + DataPort 委托
  stubs.__reset();
  const host4 = new Host(ctx, gateway, dataPort);
  const strings = JSON.parse(readFileSync(STRINGS_JSON, 'utf8'));
  const wanted = ['service_starting', 'offline_cache', 'cancel', 'error_no_source', 'error_get_book_info', 'error_get_chapter_list'];
  const values = {};
  for (const name of wanted) {
    const found = strings.string.find((item) => item.name === name);
    values[name] = found ? found.value : null;
  }
  add('s2.resource-strings-base',
    wanted.every((name) => values[name] !== null && host4.getString(name) === values[name]) && host4.getString('unknown') === '',
    JSON.stringify(values));
  const mem = host4.runtimeMemory();
  add('s2.runtime-memory-vm-heap', mem.usedMb === 1 && mem.totalMb === 4 && mem.maxMb === 8, JSON.stringify(mem));
  host4.logError('err-msg');
  host4.appLog('app-msg');
  host4.logDiagnostics('diag-msg');
  add('s2.logs-mapped',
    state.logs.length === 3 && state.logs[0][0] === 'E' && state.logs[0][1] === '[CacheBook] err-msg' &&
    state.logs[1][0] === 'W' && state.logs[1][1] === '[CacheBook] app-msg' &&
    state.logs[2][0] === 'I' && state.logs[2][1] === '[CacheBookDiagnostics] diag-msg',
    JSON.stringify(state.logs));
  const calls = [];
  const port = new mod.CacheBookServiceDataPortImpl({
    async getChapterCount(bookUrl) { calls.push('count:' + bookUrl); return 7; },
    async insert(bookUrl, chapters) { calls.push('insert:' + bookUrl + ':' + chapters.length); },
  }, { async update(books) { calls.push('update:' + books.length + ':' + books[0].bookUrl); } });
  const count = await port.chapterCount('book-1');
  await port.insertChapters([]);
  await port.insertChapters([{ bookUrl: 'book-1', index: 0 }, { bookUrl: 'book-1', index: 1 }]);
  await port.updateBook({ bookUrl: 'book-1' });
  add('s2.data-port-delegates',
    count === 7 && calls.join(',') === 'count:book-1,insert:book-1:2,update:1:book-1',
    'count=' + count + ' calls=' + calls.join(','));

  // 5) 热启回链：host 已激活时 dispatchWant 立即投递；无参数/空动作忽略
  stubs.__reset();
  Host.dispatchWant({ parameters: { cacheBookAction: 'pause' } });
  add('s2.warm-dispatch-immediate',
    state.events.join(',') === 'new,onCreate,onStartCommand:1:pause', state.events.join(','));
  stubs.__reset();
  Host.dispatchWant({ parameters: {} });
  Host.dispatchWant({ parameters: { cacheBookAction: '' } });
  Host.dispatchWant({});
  add('s2.dispatch-ignores-blank', state.events.length === 0, state.events.join(','));

  const passed = checks.filter((c) => c.pass).length;
  return { pass: passed === checks.length, items: checks.length, assertions: checks, detail: passed + '/' + checks.length + ' assertions passed' };
}

const results = {};
if (wanted.indexOf('s1') >= 0) { results.s1 = stageS1(); }
if (wanted.indexOf('s2') >= 0) { results.s2 = await stageS2(); }

const keys = Object.keys(results);
const pass = keys.every((k) => results[k].pass === true);
const items = keys.reduce((n, k) => n + (results[k].items || 0), 0);
const evidence = { case: 'cachebook-host-wire', pass: pass, items: items, stages: results };
mkdirSync(OUT, { recursive: true });
writeFileSync(join(OUT, 'evidence.json'), JSON.stringify(evidence, null, 2) + '\n');
if (args.json) {
  process.stdout.write(JSON.stringify(evidence) + '\n');
} else {
  for (const k of keys) { process.stdout.write(k + ': ' + (results[k].pass ? 'PASS' : 'FAIL') + ' - ' + results[k].detail + '\n'); }
  process.stdout.write('result: ' + (pass ? 'PASS' : 'FAIL') + ' (items=' + items + ')\n');
}
process.exit(pass ? 0 : 1);
