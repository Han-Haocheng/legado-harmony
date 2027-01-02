#!/usr/bin/env node
/**
 * cases/remote-book-wiring/verify.mjs —— 「远程书导入平台装配与落库桥（issue #796）」证据。
 *
 * 被测物（产品真身，非转写）：
 *   entry/src/main/ets/service/remote/RemoteBookPlatform.ets        （RemoteBookWebDavPlatformImpl 7 方法 + RemoteBookShelfPortImpl 1 方法）
 *   entry/src/main/ets/service/remote/RemoteBookImportBridge.ets   （LocalBook.importFiles 落库桥：prepare → importFiles → getBook 回读）
 *   entry/src/main/ets/di/AppModule.ets                            （组合根：两端口安装、importFiles 端口指向真桥、启动 upConfig 触发）
 *   entry/src/main/ets/model/remote/{RemoteBookWebDav,RemoteBook}.ets （接口 7+1 方法从模型派生；sha 未越界）
 *   entry/src/main/ets/ui/book/import/RemoteBookScreen.ets         （旧「未移植」文案清理）
 *   docs/known-deviations.md / docs/facts/reuse-index.json         （偏差与复用族登记）
 * 上游对照（pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd；本机 /mnt/d/Project/legado-with-MD3）：
 *   model/remote/RemoteBookWebDav.kt、RemoteBook.kt、data/repository/RemoteBookRepository.kt:119-130、
 *   help/book/LocalBook.kt:410-446,554-594、App.kt:193-201。
 *
 * 阶段：
 *   s1 source-checks   源级判据（15 项）：接口方法派生覆盖 / 装配顺序 / importFiles 真桥 / 沙箱替身 / 启动 upConfig / 文案 / sha / 登记
 *   s2 behavior        行为重放（13 项）：把两个新文件逐字复制成 .ts（只把 import 指到 stubs.ts）在 Node 驱动，
 *                      断言替身默认值回落、落盘路径、content:// 拦截、网络/更新委托、书架同步查询、落库桥调用序与回读
 *
 * 证据边界（不许夸大）：
 *   - 无 golden：本卡是装配接线卡，不产等价性证据；s1 是源码级判据，s2 只证替身控制流。
 *   - s2 是行为重放，不是 ArkTS 运行时等价（PIPELINE 硬性规则 8）；替身面 = SettingsGateways / FileUtils / NetworkUtils /
 *     StringExtensions / ImportFiles(safeFileName,pathOf,uriOf) / RdbBookStore / ImportPlatform / AppDatabase / BookRepository，
 *     不证真实 WebDAV 网络、SAF 权限、RDB 落库、文件 IO、设备端到端。
 *
 * 用法（仓根）：
 *   node cases/remote-book-wiring/verify.mjs [--stage all|s1|s2] [--json]
 * 退出码：0 = 全 PASS；1 = 有 FAIL；2 = 用法。
 */
import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { join, relative } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const REPO = fileURLToPath(new URL('../../', import.meta.url));
const OUT = join(REPO, 'out', 'remote-book-wiring');
const E = join(REPO, 'entry/src/main/ets');
const PLATFORM = join(E, 'service/remote/RemoteBookPlatform.ets');
const BRIDGE = join(E, 'service/remote/RemoteBookImportBridge.ets');
const APPMODULE = join(E, 'di/AppModule.ets');
const MODEL_WEBDAV = join(E, 'model/remote/RemoteBookWebDav.ets');
const MODEL_REMOTE_BOOK = join(E, 'model/remote/RemoteBook.ets');
const MODEL_LOCALBOOK = join(E, 'model/localBook/LocalBook.ets');
const REPOSITORY = join(E, 'data/repository/RemoteBookRepository.ets');
const SCREEN = join(E, 'ui/book/import/RemoteBookScreen.ets');
const KNOWN_DEV = join(REPO, 'docs/known-deviations.md');
const REUSE = join(REPO, 'docs/facts/reuse-index.json');

// #459 产品依赖显式钉（钉形① pair；判据主源 scripts/check-case-pin-drift.mjs）。机器面与 prepare.mjs 同钉。
const PRODUCTS = [
  ['entry/src/main/ets/service/remote/RemoteBookPlatform.ets',
   '3e0eddd5949aa7ec2ada5b7f115dad66b1fd752eab0681e34001071efa62afb8'],
  ['entry/src/main/ets/service/remote/RemoteBookImportBridge.ets',
   '808e65f895d04f3f03d43541986d63403de5796bd94c2e93294507078e9b85ed'],
  ['entry/src/main/ets/di/AppModule.ets',
   'e2026e416688d950110dd19d46c964ce1ecfcd0a71182813544b3cd0bf4a7283'],
  ['entry/src/main/ets/model/remote/RemoteBookWebDav.ets',
   '2406eb7678bc907144fffdf88897c01c62f0febb23dcd24553fc94943cc53c00'],
  ['entry/src/main/ets/model/remote/RemoteBook.ets',
   'd39449e724b0aebcd4a5cbbf9479107f62f878f265db19f36fd45f414286338f'],
  ['entry/src/main/ets/model/localBook/LocalBook.ets',
   '8ec28472de52baf5c51fffedeefed1e8c583fe50bb1b2897996ffd6e05ca5a24'],
  ['entry/src/main/ets/data/repository/RemoteBookRepository.ets',
   'e1e71a1c14350f3d7674b0a2eb7a8b978eceeb85b9cd7149930c338bae02105c'],
  ['entry/src/main/ets/ui/book/import/RemoteBookScreen.ets',
   'b197fb3a2742ef4ca8f89aab76ca9b6b7d5a877f8480c2be8df145637d1956bc'],
];

const STAGES = ['s1', 's2'];
const USAGE = 'usage: node cases/remote-book-wiring/verify.mjs [--stage all|s1|s2] [--json]';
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
function sha256(file) {
  return createHash('sha256').update(readFileSync(file)).digest('hex');
}
function braceBody(src, openIndex) {
  let depth = 0;
  for (let i = openIndex; i < src.length; i++) {
    const ch = src[i];
    if (ch === '{') depth++;
    else if (ch === '}') {
      depth--;
      if (depth === 0) return src.slice(openIndex, i + 1);
    }
  }
  return null;
}
function interfaceMethods(src, name) {
  const idx = src.indexOf('export interface ' + name);
  if (idx < 0) return [];
  const open = src.indexOf('{', idx);
  if (open < 0) return [];
  const body = braceBody(src, open);
  if (body === null) return [];
  const out = [];
  const re = /^\s*([A-Za-z_$][\w$]*)\s*\(/gm;
  let m;
  while ((m = re.exec(body.slice(1, -1))) !== null) out.push(m[1]);
  return out;
}
function classBodyOf(src, name) {
  const re = new RegExp('class\\s+' + name + '[^{]*\\{');
  const m = re.exec(src);
  if (m === null) return null;
  return braceBody(src, m.index + m[0].length - 1);
}
function methodBodyOf(src, name) {
  if (src === null) return null;
  const re = new RegExp('(?:async\\s+)?' + name + '\\s*\\([^)]*\\)[^{]*\\{');
  const m = re.exec(src);
  if (m === null) return null;
  return braceBody(src, m.index + m[0].length - 1);
}
function walkProduct() {
  const out = [];
  const entries = readdirSync(E, { recursive: true, withFileTypes: true });
  for (const ent of entries) {
    if (!ent.isFile() || !ent.name.endsWith('.ets')) continue;
    const parent = ent.parentPath || ent.path || '';
    out.push(relative(REPO, join(parent, ent.name)).split('\\').join('/'));
  }
  return out;
}
function pinFromCase(file, relPath) {
  if (!existsSync(file)) return null;
  const t = readFileSync(file, 'utf8');
  const esc = relPath.split('.').join('\\.');
  const m = new RegExp("\\[\\s*'" + esc + "'\\s*,\\s*'([0-9a-f]{64})'\\s*\\]").exec(t);
  return m === null ? null : m[1];
}

function stageS1() {
  const needed = [PLATFORM, BRIDGE, APPMODULE, MODEL_WEBDAV, MODEL_REMOTE_BOOK, MODEL_LOCALBOOK, REPOSITORY, SCREEN, KNOWN_DEV, REUSE];
  for (const p of needed) {
    if (!existsSync(p)) {
      return { pass: false, items: 1, assertions: [{ name: 's1.files-present', pass: false, detail: 'missing ' + p }], detail: 'FAIL product file missing' };
    }
  }
  const platform = readFileSync(PLATFORM, 'utf8');
  const bridge = readFileSync(BRIDGE, 'utf8');
  const app = readFileSync(APPMODULE, 'utf8');
  const repository = readFileSync(REPOSITORY, 'utf8');
  const webdavModel = readFileSync(MODEL_WEBDAV, 'utf8');
  const remoteBookModel = readFileSync(MODEL_REMOTE_BOOK, 'utf8');
  const screen = readFileSync(SCREEN, 'utf8');
  const dev = readFileSync(KNOWN_DEV, 'utf8');
  const checks = [];
  const add = (name, pass, detail) => checks.push({ name: name, pass: !!pass, detail: detail === undefined ? '' : String(detail) });

  // 1) 接口方法从模型派生（RemoteBookWebDavPlatform 7 / RemoteBookShelfPort 1），平台实现全覆盖
  const webdavMethods = interfaceMethods(webdavModel, 'RemoteBookWebDavPlatform');
  const shelfMethods = interfaceMethods(remoteBookModel, 'RemoteBookShelfPort');
  const implWebdav = platform.indexOf('class RemoteBookWebDavPlatformImpl implements RemoteBookWebDavPlatform') >= 0;
  const implShelf = platform.indexOf('class RemoteBookShelfPortImpl implements RemoteBookShelfPort') >= 0;
  const missingWebdav = webdavMethods.filter((m) => platform.indexOf(m + '(') < 0);
  const missingShelf = shelfMethods.filter((m) => platform.indexOf(m + '(') < 0);
  add('s1.platform-7-methods', webdavMethods.length === 7 && implWebdav && missingWebdav.length === 0,
    'derived=' + webdavMethods.join(',') + ' missing=' + missingWebdav.join(','));

  // 2) 书架端口：同步 isOnBookShelf，复用 RdbBookStore.hasFile，不用异步 BookDaoImpl
  const shelfClass = classBodyOf(platform, 'RemoteBookShelfPortImpl');
  const shelfMethod = methodBodyOf(shelfClass, 'isOnBookShelf');
  const shelfSync = shelfMethod !== null && shelfMethod.indexOf('await') < 0 && shelfMethod.indexOf('Promise') < 0
    && shelfMethod.indexOf('this.bookStore.hasFile(fileName)') >= 0;
  const shelfStore = shelfClass !== null && shelfClass.indexOf('new RdbBookStore(store)') >= 0;
  const noAsyncDao = platform.indexOf('BookDaoImpl') < 0 && platform.indexOf('data/dao/') < 0;
  add('s1.shelf-port-sync', shelfMethods.length === 1 && implShelf && shelfSync && shelfStore && noAsyncDao,
    'shelf=' + shelfMethods.join(',') + ' sync=' + shelfSync + ' rdbStore=' + shelfStore + ' noAsyncDao=' + noAsyncDao);

  // 3) 装配顺序：两端口各 1 次，且在 bookRepo 之后、AppWebDav.of / 首次 upConfig / initialized 之前
  const installPlatformCalls = countOf(app, /RemoteBookWebDav\.installPlatform\(/g);
  const installShelfCalls = countOf(app, /RemoteBook\.installShelfPort\(/g);
  const idxBookRepo = app.indexOf('AppModule.bookRepo = new BookRepositoryImpl(store)');
  const idxInstallPlatform = app.indexOf('RemoteBookWebDav.installPlatform(');
  const idxInstallShelf = app.indexOf('RemoteBook.installShelfPort(');
  const idxAppWebDav = app.indexOf('AppWebDav.of(AppModule.backupSettingsRepository)');
  const idxFirstUpConfig = app.indexOf('appWebDav.upConfig()');
  const idxInitialized = app.indexOf('AppModule.initialized = true');
  const orderOk = idxBookRepo >= 0 && idxInstallPlatform > idxBookRepo && idxInstallShelf > idxBookRepo
    && idxAppWebDav > idxInstallPlatform && idxAppWebDav > idxInstallShelf
    && idxFirstUpConfig > idxInstallPlatform && idxFirstUpConfig > idxInstallShelf
    && idxFirstUpConfig < idxInitialized;
  add('s1.install-order', installPlatformCalls === 1 && installShelfCalls === 1 && orderOk,
    'platform=' + installPlatformCalls + ' shelf=' + installShelfCalls + ' bookRepo=' + idxBookRepo + ' installPlatform=' + idxInstallPlatform + ' installShelf=' + idxInstallShelf + ' appWebDav=' + idxAppWebDav + ' firstUpConfig=' + idxFirstUpConfig + ' initialized=' + idxInitialized);

  // 4) RemoteBookRepositoryDeps.importFiles 端口指向真桥；旧 fail-closed 文案全产品树清零
  const bridgeImport = app.indexOf("from '../service/remote/RemoteBookImportBridge'") >= 0;
  const bridgeCtor = countOf(app, /new RemoteBookImportBridge\(/g);
  const portClosure = app.indexOf('importFiles: (uri: string): Promise<Book[]> => remoteImportBridge.importFiles(uri)') >= 0;
  const repoAsyncPort = repository.indexOf('importFiles: (uri: string) => Promise<Book[]>') >= 0
    && countOf(repository, /await this\.importFilesValue\(/g) === 2;
  const oldPortHits = [];
  for (const p of walkProduct()) {
    const t = readFileSync(join(REPO, p), 'utf8');
    if (t.indexOf('importFiles 端口未装配') >= 0) oldPortHits.push(p);
  }
  add('s1.importfiles-port-bridge', bridgeImport && bridgeCtor === 1 && portClosure && repoAsyncPort && oldPortHits.length === 0,
    'import=' + bridgeImport + ' ctor=' + bridgeCtor + ' portClosure=' + portClosure + ' repoAsyncPort=' + repoAsyncPort + ' oldPortHits=' + oldPortHits.join(','));

  // 5) 落库桥调用序：new ImportPlatform → await prepare([uri]) → createLocalBook().importFiles(uri) → getBook 回读
  const bridgeBody = methodBodyOf(classBodyOf(bridge, 'RemoteBookImportBridge'), 'importFiles');
  const bridgeParts = bridgeBody !== null && [
    bridgeBody.indexOf('new ImportPlatform(this.context, AppDatabase.getStore())') >= 0,
    bridgeBody.indexOf('await platform.prepare([uri])') >= 0,
    bridgeBody.indexOf('.createLocalBook().importFiles(uri)') >= 0,
    bridgeBody.indexOf('await this.bookRepository.getBook(imported[i].bookUrl)') >= 0,
  ];
  const idxPrepare = bridgeBody === null ? -1 : bridgeBody.indexOf('await platform.prepare([uri])');
  const idxImport = bridgeBody === null ? -1 : bridgeBody.indexOf('.createLocalBook().importFiles(uri)');
  const idxGetBook = bridgeBody === null ? -1 : bridgeBody.indexOf('this.bookRepository.getBook(');
  const bridgeSig = bridge.indexOf('async importFiles(uri: string): Promise<Book[]>') >= 0;
  add('s1.bridge-flow', bridgeSig && bridgeParts !== false && bridgeParts.every((v) => v) && idxPrepare >= 0 && idxPrepare < idxImport && idxImport < idxGetBook,
    'sig=' + bridgeSig + ' parts=' + (bridgeParts === false ? 'no-body' : bridgeParts.join(',')) + ' order=' + idxPrepare + '/' + idxImport + '/' + idxGetBook);

  // 6) 替身默认位置：读 OtherSettings.defaultBookTreeUri，空/空白回落 file://<filesDir>/books
  const subDefault = platform.indexOf('SettingsGateways.other.currentSettings.defaultBookTreeUri') >= 0
    && platform.indexOf('uriOf(this.booksDir)') >= 0 && platform.indexOf('Constants.BOOK_DIR') >= 0;
  add('s1.substitute-default-tree-uri', subDefault, 'readOtherSettings=' + (platform.indexOf('SettingsGateways.other.currentSettings.defaultBookTreeUri') >= 0) + ' fallback=' + (platform.indexOf('uriOf(this.booksDir)') >= 0) + ' bookDir=' + (platform.indexOf('Constants.BOOK_DIR') >= 0));

  // 7) 替身落盘：safeFileName + FileUtils.writeBytes + 失败抛错 + uriOf(destPath)
  const platformClass = classBodyOf(platform, 'RemoteBookWebDavPlatformImpl');
  const saveBody = methodBodyOf(platformClass, 'saveBookFile');
  const saveOk = saveBody !== null
    && saveBody.indexOf('safeFileName(fileName)') >= 0
    && saveBody.indexOf('FileUtils.writeBytes(destPath, input)') >= 0
    && saveBody.indexOf('NoStackTraceException') >= 0
    && saveBody.indexOf('return uriOf(destPath)') >= 0;
  add('s1.substitute-save-book-file', saveOk, 'saveBody=' + (saveBody === null ? 'null' : 'len ' + saveBody.length));

  // 8) 复用既有实现，不重写同名 helper
  const reuseImports = platform.indexOf("import { safeFileName, pathOf, uriOf } from '../localBook/import/ImportFiles'") >= 0
    && platform.indexOf("import { FileUtils } from '../../utils/FileUtils'") >= 0
    && platform.indexOf("import { isAvailable } from '../../utils/NetworkUtils'") >= 0
    && platform.indexOf("import { isContentScheme as stringIsContentScheme } from '../../utils/StringExtensions'") >= 0
    && platform.indexOf("import { RdbBookStore } from '../localBook/import/BookStoreRdb'") >= 0;
  const localDefs = platform.indexOf('function safeFileName') >= 0 || platform.indexOf('function pathOf') >= 0
    || platform.indexOf('function uriOf') >= 0 || platform.indexOf('function isContentScheme') >= 0
    || platform.indexOf('function isAvailable') >= 0;
  add('s1.substitute-reuse-not-redefine', reuseImports && !localDefs, 'reuseImports=' + reuseImports + ' localDefs=' + localDefs);

  // 9) 网络/内容 URI 守卫：networkAvailable 调 isAvailable；content:// 拦截
  const readBody = methodBodyOf(platformClass, 'readContentBytes');
  const pathBody = methodBodyOf(platformClass, 'uriPath');
  const netBody = methodBodyOf(platformClass, 'networkAvailable');
  const contentOk = readBody !== null && readBody.indexOf('stringIsContentScheme(uri)') >= 0
    && readBody.indexOf('throw new NoStackTraceException') >= 0 && readBody.indexOf('FileUtils.readBytes(') >= 0
    && pathBody !== null && pathBody.indexOf('stringIsContentScheme(uri)') >= 0 && pathBody.indexOf('return null') >= 0
    && pathBody.indexOf('pathOf(uri)') >= 0
    && netBody !== null && netBody.indexOf('return isAvailable()') >= 0;
  add('s1.substitute-content-network-guards', contentOk, 'read=' + (readBody !== null) + ' path=' + (pathBody !== null) + ' net=' + (netBody !== null));

  // 10) 启动 upConfig 触发：AppWebDav.of + 初始 upConfig + subscribe 重触发
  const upConfigCalls = countOf(app, /appWebDav\.upConfig\(\)/g);
  const subscribeOk = app.indexOf('AppModule.backupSettingsRepository.subscribe(') >= 0;
  const startupOk = idxAppWebDav > idxInstallShelf && upConfigCalls >= 2 && subscribeOk && idxInitialized > idxAppWebDav;
  add('s1.startup-upconfig-trigger', startupOk, 'appWebDav=' + idxAppWebDav + ' upConfigCalls=' + upConfigCalls + ' subscribe=' + subscribeOk + ' initialized=' + idxInitialized);

  // 11) 旧文案清理：RemoteBookScreen 不再称模型未移植；功能点 6-10 仍为 [ ]
  const pointsKeep = ['[ ] 6.', '[ ] 7.', '[ ] 8.', '[ ] 9.', '[ ] 10.'].every((p) => screen.indexOf(p) >= 0);
  const screenOk = screen.indexOf('未移植') < 0 && screen.indexOf('不可用：上游 book/import/remote') < 0
    && screen.indexOf('暂未接线') >= 0 && pointsKeep;
  add('s1.screen-copy-cleaned', screenOk, 'oldText=' + (screen.indexOf('未移植') >= 0) + ' newCopy=' + (screen.indexOf('暂未接线') >= 0) + ' points=' + pointsKeep);

  // 12) known-deviations：旧条目改写 + #796 替身/装配差异条目
  const devOk = dev.indexOf('导入远程书籍只有服务器管理') < 0
    && dev.indexOf('RemoteBookWebDav.kt` 未移植') < 0
    && dev.indexOf('远程书导入平台端口（issue #796') >= 0
    && dev.indexOf('可证范围') >= 0 && dev.indexOf('失效范围') >= 0
    && dev.indexOf('applyTagGroupRulesForBook') >= 0
    && dev.indexOf('distinctUntilChanged') >= 0;
  add('s1.known-deviations-registered', devOk, 'oldRow=' + (dev.indexOf('导入远程书籍只有服务器管理') >= 0) + ' newSection=' + (dev.indexOf('远程书导入平台端口（issue #796') >= 0));

  // 13) 模型 sha 未越界：与既有 model-remote-m5 / model-m3-localbook 钉值一致
  const remoteBookPin = pinFromCase(join(REPO, 'cases/model-remote-m5/src/prepare.mjs'), 'entry/src/main/ets/model/remote/RemoteBook.ets');
  const webdavPin = pinFromCase(join(REPO, 'cases/model-remote-m5/src/prepare.mjs'), 'entry/src/main/ets/model/remote/RemoteBookWebDav.ets');
  const localBookPin = pinFromCase(join(REPO, 'cases/model-m3-localbook/src/prepare.mjs'), 'entry/src/main/ets/model/localBook/LocalBook.ets');
  const remoteOk = remoteBookPin !== null && remoteBookPin === sha256(MODEL_REMOTE_BOOK);
  const webdavOk = webdavPin !== null && webdavPin === sha256(MODEL_WEBDAV);
  const localOk = localBookPin !== null && localBookPin === sha256(MODEL_LOCALBOOK);
  add('s1.model-sha-not-crossed', remoteOk && webdavOk && localOk, 'remoteBook=' + remoteOk + ' remoteBookWebDav=' + webdavOk + ' localBook=' + localOk);

  // 14) reuse-index 新族登记
  let reuseRegistered = false;
  let reuseDetail = '';
  try {
    const idx = JSON.parse(readFileSync(REUSE, 'utf8'));
    const fams = idx.families || [];
    const f1 = fams.find((f) => f.id === 'remoteBookPlatform');
    const f2 = fams.find((f) => f.id === 'remoteBookImportBridge');
    reuseRegistered = !!f1 && !!f2
      && existsSync(join(REPO, String(f1.canonical).split('#')[0]))
      && existsSync(join(REPO, String(f2.canonical).split('#')[0]));
    reuseDetail = 'remoteBookPlatform=' + (!!f1) + ' remoteBookImportBridge=' + (!!f2);
  } catch (e) {
    reuseDetail = 'parse error: ' + e.message;
  }
  add('s1.reuse-index-registered', reuseRegistered, reuseDetail);

  // 15) 无反向依赖 + 两新文件被 AppModule import（进入可达图）
  const noReverse = platform.indexOf('di/AppModule') < 0 && bridge.indexOf('di/AppModule') < 0;
  const appImportsPlatform = app.indexOf("from '../service/remote/RemoteBookPlatform'") >= 0;
  const appImportsBridge = app.indexOf("from '../service/remote/RemoteBookImportBridge'") >= 0;
  add('s1.no-reverse-dep-and-reachable', noReverse && appImportsPlatform && appImportsBridge,
    'noReverse=' + noReverse + ' appImportsPlatform=' + appImportsPlatform + ' appImportsBridge=' + appImportsBridge);

  const passed = checks.filter((c) => c.pass).length;
  return { pass: passed === checks.length, items: checks.length, assertions: checks, detail: passed + '/' + checks.length + ' checks passed' };
}

/** 平台替身/落库桥的 import 全部指向这一份替身（行为重放只证控制流，不证真实 IO）。 */
const STUBS = [
  'export const __state = {',
  '  settingsUri: null,',
  '  available: false,',
  '  writeOk: true,',
  '  written: [],',
  '  files: new Map(),',
  '  hasFileCalls: [],',
  '  hasFileResult: () => false,',
  '  updateCalls: [],',
  '  prepared: [],',
  '  importCalls: [],',
  '  getBookCalls: [],',
  '  seq: [],',
  '  imported: [],',
  '  stored: new Map(),',
  '  platformConstructed: null,',
  '  store: { marker: "store" },',
  '};',
  'export const relationalStore = {};',
  'export const Book = class Book {};',
  'export const BookRepository = class BookRepository {};',
  'export const common = {};',
  'export const Constants = { BOOK_DIR: "books" };',
  'export class NoStackTraceException extends Error {',
  '  constructor(msg) { super(msg); this.name = "NoStackTraceException"; }',
  '}',
  'export const SettingsGateways = { other: { get currentSettings() { return { defaultBookTreeUri: __state.settingsUri }; } } };',
  'export const FileUtils = {',
  '  writeBytes(filepath, data) {',
  '    if (!__state.writeOk) return false;',
  '    __state.written.push({ path: filepath, bytes: data });',
  '    __state.files.set(filepath, data);',
  '    return true;',
  '  },',
  '  readBytes(filepath) {',
  '    return __state.files.has(filepath) ? __state.files.get(filepath) : null;',
  '  },',
  '};',
  'export function isAvailable() { return __state.available; }',
  'export function isContentScheme(value) { return typeof value === "string" && value.startsWith("content://"); }',
  'export function pathOf(uri) { return uri.indexOf("file://") === 0 ? uri.substring(7) : uri; }',
  'export function uriOf(path) { return "file://" + path; }',
  'export function safeFileName(name) { return name.split("/").join("_"); }',
  'export class RdbBookStore {',
  '  constructor(store) { this.store = store; }',
  '  hasFile(fileName) { __state.hasFileCalls.push(fileName); return __state.hasFileResult(fileName); }',
  '}',
  'export const AppDatabase = { getStore() { return __state.store; } };',
  'export class ImportPlatform {',
  '  constructor(context, store) { __state.platformConstructed = { context: context, store: store }; }',
  '  async prepare(uris) { __state.seq.push("prepare"); __state.prepared.push(uris.slice()); }',
  '  createLocalBook() {',
  '    return { importFiles: (uri) => { __state.seq.push("importFiles"); __state.importCalls.push(uri); return __state.imported; } };',
  '  }',
  '}',
  'export const RemoteBookWebDavPlatform = {};',
  'export const RemoteBookShelfPort = {};',
  ''
].join('\n');

function materialize() {
  const srcDir = join(OUT, 'src');
  mkdirSync(srcDir, { recursive: true });
  const rewrite = (text) => text.replace(/(^import[^\n]*from\s+)'[^']+'/gm, "$1'./stubs.ts'");
  writeFileSync(join(srcDir, 'RemoteBookPlatform.ts'), rewrite(readFileSync(PLATFORM, 'utf8')));
  writeFileSync(join(srcDir, 'RemoteBookImportBridge.ts'), rewrite(readFileSync(BRIDGE, 'utf8')));
  writeFileSync(join(srcDir, 'stubs.ts'), STUBS);
  return { srcDir };
}

async function stageS2() {
  const materialized = materialize();
  const stubMod = await import(pathToFileURL(join(materialized.srcDir, 'stubs.ts')).href);
  const platformMod = await import(pathToFileURL(join(materialized.srcDir, 'RemoteBookPlatform.ts')).href);
  const bridgeMod = await import(pathToFileURL(join(materialized.srcDir, 'RemoteBookImportBridge.ts')).href);
  const state = stubMod.__state;
  const checks = [];
  const add = (name, pass, detail) => checks.push({ name: name, pass: !!pass, detail: detail === undefined ? '' : String(detail) });
  const updateCalls = [];
  const port = new platformMod.RemoteBookWebDavPlatformImpl('/data/files', async (book) => { updateCalls.push(book); });

  // 1-3 默认保存位置：null / 空白回落沙箱 books；自定义非空值原样返回
  state.settingsUri = null;
  const nullUri = await port.defaultBookTreeUri();
  add('s2.default-tree-null-fallback', nullUri === 'file:///data/files/books', 'uri=' + nullUri);
  state.settingsUri = '   ';
  const blankUri = await port.defaultBookTreeUri();
  add('s2.default-tree-blank-fallback', blankUri === 'file:///data/files/books', 'uri=' + blankUri);
  state.settingsUri = 'content://com.example/tree/books';
  const customUri = await port.defaultBookTreeUri();
  add('s2.default-tree-custom-value', customUri === 'content://com.example/tree/books', 'uri=' + customUri);

  // 4-5 落盘：写 <filesDir>/books/<safeFileName>，返回 file://；写失败抛 NoStackTraceException
  state.writeOk = true;
  state.written = [];
  state.files = new Map();
  const bytes = new Uint8Array([1, 2, 3]);
  const savedUri = await port.saveBookFile(bytes, 'dir/evil.txt');
  add('s2.save-book-writes-books-dir',
    savedUri === 'file:///data/files/books/dir_evil.txt' && state.written.length === 1
    && state.written[0].path === '/data/files/books/dir_evil.txt' && state.written[0].bytes === bytes
    && state.files.get('/data/files/books/dir_evil.txt') === bytes,
    'uri=' + savedUri + ' written=' + JSON.stringify(state.written.map((w) => w.path)));
  state.writeOk = false;
  let failErr = null;
  try { await port.saveBookFile(bytes, 'x.txt'); } catch (e) { failErr = e; }
  state.writeOk = true;
  add('s2.save-book-failure-throws', failErr !== null && failErr.name === 'NoStackTraceException' && failErr.message.indexOf('保存书籍文件失败') >= 0,
    'err=' + (failErr === null ? 'none' : failErr.name + ':' + failErr.message));

  // 6-8 网络 / content scheme / uriPath 委托与判定
  state.available = false;
  const netFalse = port.networkAvailable();
  state.available = true;
  const netTrue = port.networkAvailable();
  add('s2.network-delegates', netFalse === false && netTrue === true, 'false=' + netFalse + ' true=' + netTrue);
  add('s2.is-content-scheme', port.isContentScheme('content://a/b') === true && port.isContentScheme('file:///a/b') === false,
    'content=' + port.isContentScheme('content://a/b') + ' file=' + port.isContentScheme('file:///a/b'));
  const filePath = port.uriPath('file:///data/a.txt');
  const contentPath = port.uriPath('content://tree/a.txt');
  add('s2.uri-path', filePath === '/data/a.txt' && contentPath === null, 'file=' + filePath + ' content=' + String(contentPath));

  // 9 读本地字节：file 读取、缺失抛错、content:// 显式抛错
  state.files = new Map();
  state.files.set('/data/read.bin', bytes);
  let readOk = false;
  try { const got = await port.readContentBytes('file:///data/read.bin'); readOk = got === bytes; } catch (e) { readOk = false; }
  let missErr = null;
  try { await port.readContentBytes('file:///data/none.bin'); } catch (e) { missErr = e; }
  let contentErr = null;
  try { await port.readContentBytes('content://tree/x'); } catch (e) { contentErr = e; }
  add('s2.read-bytes-guards', readOk && missErr !== null && contentErr !== null && contentErr.message.indexOf('不支持读取 content://') >= 0,
    'read=' + readOk + ' miss=' + (missErr !== null) + ' contentErr=' + (contentErr === null ? 'none' : contentErr.name));

  // 10 updateBook 委托回调
  updateCalls.length = 0;
  const ub = { bookUrl: 'book://u' };
  await port.updateBook(ub);
  add('s2.update-book-delegates', updateCalls.length === 1 && updateCalls[0] === ub, 'calls=' + updateCalls.length);

  // 11 书架端口同步委托 RdbBookStore.hasFile（非 Promise）
  state.hasFileCalls = [];
  state.hasFileResult = () => true;
  const shelf = new platformMod.RemoteBookShelfPortImpl({ marker: 'rdb-store' });
  const onShelf = shelf.isOnBookShelf('book.txt');
  state.hasFileResult = () => false;
  const offShelf = shelf.isOnBookShelf('other.txt');
  add('s2.shelf-port-sync', onShelf === true && offShelf === false && !(onShelf instanceof Promise) && state.hasFileCalls.join(',') === 'book.txt,other.txt',
    'on=' + onShelf + ' off=' + offShelf + ' calls=' + state.hasFileCalls.join(','));

  // 12-13 落库桥：prepare → importFiles → getBook 回读持久行；getBook 空时回落内存对象
  state.seq = [];
  state.prepared = [];
  state.importCalls = [];
  state.getBookCalls = [];
  state.platformConstructed = null;
  const storedBook = { bookUrl: 'file:///data/files/books/a.txt', addTime: 123 };
  const importedBook = { bookUrl: 'file:///data/files/books/a.txt', addTime: 0 };
  state.imported = [importedBook];
  state.stored = new Map([[storedBook.bookUrl, storedBook]]);
  const repo = { async getBook(bookUrl) { state.seq.push('getBook'); state.getBookCalls.push(bookUrl); return state.stored.has(bookUrl) ? state.stored.get(bookUrl) : null; } };
  const bridge = new bridgeMod.RemoteBookImportBridge({ filesDir: '/data/files' }, repo);
  const imported = await bridge.importFiles('file:///data/files/books/a.txt');
  add('s2.bridge-order-and-readback', imported.length === 1 && imported[0] === storedBook
    && state.platformConstructed !== null && state.platformConstructed.context.filesDir === '/data/files'
    && state.platformConstructed.store === state.store
    && state.prepared.length === 1 && state.prepared[0][0] === 'file:///data/files/books/a.txt'
    && state.seq.join(',') === 'prepare,importFiles,getBook',
    'seq=' + state.seq.join(',') + ' len=' + imported.length + ' same=' + (imported[0] === storedBook));
  state.seq = [];
  state.getBookCalls = [];
  state.imported = [importedBook];
  state.stored = new Map();
  const fallback = await bridge.importFiles('file:///data/files/books/a.txt');
  add('s2.bridge-fallback-inmemory', fallback.length === 1 && fallback[0] === importedBook && state.getBookCalls.length === 1
    && state.getBookCalls[0] === importedBook.bookUrl,
    'same=' + (fallback[0] === importedBook) + ' getBookCalls=' + state.getBookCalls.length);

  const passed = checks.filter((c) => c.pass).length;
  return { pass: passed === checks.length, items: checks.length, scenarios: 2, assertions: checks, detail: passed + '/' + checks.length + ' assertions passed' };
}

const results = {};
if (wanted.indexOf('s1') >= 0) { results.s1 = stageS1(); }
if (wanted.indexOf('s2') >= 0) { results.s2 = await stageS2(); }
const keys = Object.keys(results);
const pass = keys.every((k) => results[k].pass === true);
const items = keys.reduce((n, k) => n + (results[k].items || 0), 0);
const evidence = { case: 'remote-book-wiring', pass: pass, items: items, stages: results };
mkdirSync(OUT, { recursive: true });
writeFileSync(join(OUT, 'evidence.json'), JSON.stringify(evidence, null, 2) + '\n');
if (args.json) {
  process.stdout.write(JSON.stringify(evidence) + '\n');
} else {
  for (const k of keys) { process.stdout.write(k + ': ' + (results[k].pass ? 'PASS' : 'FAIL') + ' - ' + results[k].detail + '\n'); }
  process.stdout.write('result: ' + (pass ? 'PASS' : 'FAIL') + ' (items=' + items + ')\n');
}
process.exit(pass ? 0 : 1);
