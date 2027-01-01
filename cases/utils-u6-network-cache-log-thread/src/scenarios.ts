// cases/utils-u6-network-cache-log-thread/src/scenarios.ts —— stages[1]：重放（utils 批 U6 的 8 个文件）。
// 驱动逻辑与 harness/Main.kt 逐场景逐行同构；被测逻辑是 .tmp/tree 下 prepare.mjs 复制并只改 import 路径/
// 平台边界替换后的产品真身 .ts（ETS 语义等价，不是 ArkTS 运行时等价）。
import { existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, statSync, utimesSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const REPO = resolve(CASE_DIR, '../..');
const TREE = resolve(CASE_DIR, '.tmp/tree');
const UTILS = join(TREE, 'entry/src/main/ets/utils');
const STUBS = join(TREE, 'entry/src/main/ets/__stubs');

async function load(abs: string): Promise<any> {
  return import(pathToFileURL(abs).href);
}

const NET = await load(join(UTILS, 'NetworkUtils.ts'));
const AC = await load(join(UTILS, 'ACache.ts'));
const LOG = await load(join(UTILS, 'LogUtils.ts'));
const DBG = await load(join(UTILS, 'DebugLog.ts'));
const AFH = await load(join(UTILS, 'AsyncFileHandler.ts'));
const HU = await load(join(UTILS, 'HandlerUtils.ts'));
const DEB = await load(join(UTILS, 'Debounce.ts'));
const THR = await load(join(UTILS, 'Throttle.ts'));
const PERF = await load(join(STUBS, '__perf_stub.ts'));
const NETSTUB = await load(join(STUBS, '__networkkit_stub.ts'));

const scenarios: { scenario: string; pages: { text: string }[] }[] = [];
function rec(scenario: string, row: string): void {
  let box = scenarios.find((s) => s.scenario === scenario);
  if (box === undefined) {
    box = { scenario, pages: [] };
    scenarios.push(box);
  }
  box.pages.push({ text: row });
}
function hex4(code: number): string {
  const h = code.toString(16);
  return '0'.repeat(4 - h.length) + h;
}
function esc(s: string): string {
  let out = '';
  for (let i = 0; i < s.length; i++) {
    const code = s.charCodeAt(i);
    if (code === 0x5c) out += '\\\\';
    else if (code === 0x22) out += '\\"';
    else if (code < 0x20 || code >= 0x7f) out += '\\u' + hex4(code);
    else out += s.charAt(i);
  }
  return out;
}
function show(s: string | null | undefined): string {
  return s === null || s === undefined ? '<null>' : '[' + esc(s) + ']';
}
function label(i: number): string {
  return 'c' + String(i + 1).padStart(2, '0');
}
function boolStr(b: boolean): string { return b ? 'true' : 'false'; }
function showBytes(bytes: Uint8Array | null): string {
  if (bytes === null) return '<null>';
  let out = '';
  for (let i = 0; i < bytes.length; i++) out += bytes[i].toString(16).padStart(2, '0');
  return out;
}
function javaHash(key: string): number {
  let h = 0;
  for (let i = 0; i < key.length; i++) h = (h * 31 + key.charCodeAt(i)) | 0;
  return h;
}
function fileOf(dir: string, key: string): string {
  return dir + '/' + String(javaHash(key));
}
function readIfExists(path: string): string {
  return existsSync(path) ? readFileSync(path, 'utf8') : '';
}
function namesIn(dir: string): string[] {
  try { return readdirSync(dir); } catch (e) { return []; }
}

// ---- 平台替身接线（与 golden stubs 同形） ----
HU.registerGlobalExecutor((task: () => void) => { task(); });
HU.registerIoExecutor((task: () => void) => { task(); });
const clock = { now: 1000 };
HU.registerUptimeMillisProvider(() => clock.now);
let mainThreadFlag = true;
HU.registerMainThreadProvider(() => mainThreadFlag);
const fakeQueue: { runnable: () => void; due: number; seq: number }[] = [];
let fakeSeq = 0;
class FakeMainHandler extends HU.MainHandler {
  post(runnable: () => void): void { this.postDelayed(runnable, 0); }
  postDelayed(runnable: () => void, delayMillis: number): void {
    fakeQueue.push({ runnable, due: clock.now + delayMillis, seq: fakeSeq++ });
  }
  removeCallbacks(runnable: () => void): void {
    for (let i = fakeQueue.length - 1; i >= 0; i--) {
      if (fakeQueue[i].runnable === runnable) fakeQueue.splice(i, 1);
    }
  }
}
const fakeHandler = new FakeMainHandler();
HU.registerMainHandlerProvider(() => fakeHandler);
function pendingCount(): number { return fakeQueue.length; }
function clearQueue(): void { fakeQueue.length = 0; fakeSeq = 0; }
function drainDue(): void {
  let guard = 0;
  while (guard++ < 1000) {
    let bestIdx = -1;
    let best: { runnable: () => void; due: number; seq: number } | null = null;
    for (let i = 0; i < fakeQueue.length; i++) {
      const e = fakeQueue[i];
      if (e.due > clock.now) continue;
      if (best === null || e.due < best.due || (e.due === best.due && e.seq < best.seq)) {
        best = e;
        bestIdx = i;
      }
    }
    if (best === null) break;
    fakeQueue.splice(bestIdx, 1);
    best.runnable();
  }
}
function resetClock(t: number): void {
  clearQueue();
  clock.now = t;
}
function advance(ms: number): void {
  clock.now = clock.now + ms;
  drainDue();
}
AC.registerPidProvider(() => '4321');
let buildDebugFlag = false;
DBG.registerBuildDebugProvider(() => buildDebugFlag);
let recordLogFlag = false;
LOG.registerRecordLogProvider(() => recordLogFlag);
let deviceInfo = new LOG.DeviceInfoSnapshot();
LOG.registerDeviceInfoProvider(() => deviceInfo);

// ---------------- NetworkUtils ----------------
function setNet(netId: number, bearerTypes: number[], capsNull: boolean): void {
  NETSTUB.netState.netId = netId;
  NETSTUB.netState.bearerTypes = bearerTypes;
  NETSTUB.netState.capsNull = capsNull;
}
const qInputs = [
  '', 'abc', 'ABC09', 'a b', 'a+b', 'a%20b', '%zz', '%2', '%', 'abc%',
  'a#b', '中文', "!$&'()*+,;=:@/?", 'a~b_c-d.e', 'a[b]c',
];
for (let i = 0; i < qInputs.length; i++) {
  rec('s01_encoded_query', label(i) + ' in=' + show(qInputs[i]) + ' out=' + boolStr(NET.encodedQuery(qInputs[i])));
}
const fInputs = [
  '', 'abc', 'ABC09', 'a b', 'a+b', 'a%20b', '%zz', '%2f', 'abc%2F',
  '*', '-._', '~', 'é', 'a=b', 'a&b', 'a/b', 'a_b-c.d',
];
for (let i = 0; i < fInputs.length; i++) {
  rec('s02_encoded_form', label(i) + ' in=' + show(fInputs[i]) + ' out=' + boolStr(NET.encodedForm(fInputs[i])));
}
const ips: (string | null)[] = [
  null, '', '1.2.3.4', '0.0.0.0', '255.255.255.255', '256.1.1.1', '1.2.3',
  '1.2.3.4.5', '01.2.3.4', '192.168.1.1', '1.2.3.a', '::1', '2001:db8::1',
  'fe80::1%eth0', '1:2:3:4:5:6:7:8', '::ffff:192.168.1.1', 'abc', '1::2',
];
for (let i = 0; i < ips.length; i++) {
  const s = ips[i];
  rec('s03_ip_predicates', label(i) + ' in=' + show(s) + ' v4=' + boolStr(NET.isIPv4Address(s)) +
    ' v6=' + boolStr(NET.isIPv6Address(s)) + ' ip=' + boolStr(NET.isIPAddress(s)));
}
rec('s04_url_parts', 'c01 baseUrl(null)=' + show(NET.getBaseUrl(null)));
const urls = [
  '', 'http://a.com/x', 'HTTPS://a.com', 'http://a.com:8080/x?y=1', 'ftp://a.com/x',
  'http://a.com', ' http://a.com', 'https://www.example.com/x', 'http://www.biquge.com.cn',
  'http://1.2.3.4/a', 'http://www.content.example.com', 'http://a.b.co.uk/x',
  'https://a.b.org.cn/y', 'http://127.0.0.1:8080/x', 'not a url', 'file:///a/b',
  'http://example.com',
];
for (let i = 0; i < urls.length; i++) {
  const u = urls[i];
  rec('s04_url_parts', label(i + 1) + ' in=' + show(u) + ' base=' + show(NET.getBaseUrl(u)) +
    ' sub=' + show(NET.getSubDomain(u)) + ' subOrNull=' + show(NET.getSubDomainOrNull(u)) +
    ' domain=' + show(NET.getDomain(u)));
}
const absCases: [string | null, string][] = [
  [null, 'x'], [null, '  x  '], ['', 'y'],
  ['https://example.com/dir/file.html', 'x.html'],
  ['https://example.com/dir/file.html', '../x'],
  ['https://example.com/dir/file.html', '/abs'],
  ['https://example.com/dir/file.html', '#f'],
  ['https://example.com/dir/file.html', '//cdn.com/x'],
  ['https://example.com/dir/file.html', ''],
  ['https://example.com/dir/file.html', ' https://z.com/q '],
  ['https://example.com/dir/file.html', 'data:image/png;base64,AAAA'],
  ['https://example.com/dir/file.html', 'data:text/plain,abc'],
  ['https://example.com/dir/file.html', 'javascript:void(0)'],
  ['https://example.com/dir/file.html', 'javascript:alert(1)'],
  ['https://example.com/dir/file.html', 'x y'],
  ['https://example.com/dir/file.html', 'a?b=1#c'],
  ['https://example.com', 'x'],
  ['https://example.com/a/b/', '../x'],
  ['https://example.com/a/b/../c', 'x'],
  ['http://u:p@example.com:8080/a?q=1', 'b'],
  ['https://example.com/a,b/c', 'x'],
  ['not a url', 'x'],
  ['http://', 'x'],
  ['https://example.com/a/./b', 'c'],
];
for (let i = 0; i < absCases.length; i++) {
  const pair = absCases[i];
  rec('s05_absolute_url', label(i) + ' base=' + show(pair[0]) + ' rel=' + show(pair[1]) +
    ' => ' + show(NET.getAbsoluteURL(pair[0], pair[1])));
}
const BEARER = NETSTUB.connection.NetBearType;
setNet(0, [], false);
rec('s06_available', 'c01 none=' + boolStr(NET.isAvailable()));
setNet(100, [BEARER.BEARER_WIFI], false);
rec('s06_available', 'c02 wifi=' + boolStr(NET.isAvailable()));
setNet(100, [BEARER.BEARER_CELLULAR], false);
rec('s06_available', 'c03 cellular=' + boolStr(NET.isAvailable()));
setNet(100, [BEARER.BEARER_ETHERNET], false);
rec('s06_available', 'c04 ethernet=' + boolStr(NET.isAvailable()));
setNet(100, [BEARER.BEARER_VPN], false);
rec('s06_available', 'c05 vpn=' + boolStr(NET.isAvailable()));
setNet(100, [BEARER.BEARER_BLUETOOTH], false);
rec('s06_available', 'c06 bluetoothOnly=' + boolStr(NET.isAvailable()));
setNet(100, [], false);
rec('s06_available', 'c07 emptyCaps=' + boolStr(NET.isAvailable()));
setNet(100, [], true);
rec('s06_available', 'c08 capsNull=' + boolStr(NET.isAvailable()));
setNet(100, [BEARER.BEARER_WIFI, BEARER.BEARER_BLUETOOTH], false);
rec('s06_available', 'c09 wifiBluetooth=' + boolStr(NET.isAvailable()));

// ---------------- ACache ----------------
const tmpRoot = mkdtempSync(join(tmpdir(), 'u6-replay-'));
const ac7 = AC.ACache.getByDir(join(tmpRoot, 's07'));
ac7.put('k', 'value-1');
rec('s07_cache_string', 'c01 get=' + show(ac7.getAsString('k')));
ac7.put('k', 'value-2');
rec('s07_cache_string', 'c02 overwrite=' + show(ac7.getAsString('k')));
rec('s07_cache_string', 'c03 missing=' + show(ac7.getAsString('nope')));
ac7.put('num', '42');
rec('s07_cache_string', 'c04 num=' + show(ac7.getAsString('num')));
rec('s07_cache_string', 'c05 filePresent=' + boolStr(ac7.file('k') !== null));
rec('s07_cache_string', 'c06 fileMissing=' + boolStr(ac7.file('nope') === null));
rec('s07_cache_string', 'c07 remove=' + boolStr(ac7.remove('k')));
rec('s07_cache_string', 'c08 afterRemove=' + show(ac7.getAsString('k')));
rec('s07_cache_string', 'c09 removeMissing=' + boolStr(ac7.remove('k')));
ac7.put('a', '1');
ac7.put('b', '2');
ac7.clear();
rec('s07_cache_string', 'c10 clear=' + show(ac7.getAsString('a')) + ',' + show(ac7.getAsString('b')));

const dir8 = join(tmpRoot, 's08');
const ac8 = AC.ACache.getByDir(dir8);
const staleFile = fileOf(dir8, 'expired');
writeFileSync(staleFile, '0000000000001-1 stale');
rec('s08_cache_expiry', 'c01 stale=' + show(ac8.getAsString('expired')));
rec('s08_cache_expiry', 'c02 staleDeleted=' + boolStr(!existsSync(staleFile)));
writeFileSync(fileOf(dir8, 'freshkey'), '9999999999999-1 fresh');
rec('s08_cache_expiry', 'c03 fresh=' + show(ac8.getAsString('freshkey')));
ac8.put('ttl', 'abc', 60);
const rawTtl = readFileSync(fileOf(dir8, 'ttl'), 'utf8');
rec('s08_cache_expiry', 'c04 ttlHeaderShape=' + boolStr(/^\d{13}-60 abc$/.test(rawTtl)));
ac8.put('ttl0', 'raw', 0);
rec('s08_cache_expiry', 'c05 raw=' + show(readFileSync(fileOf(dir8, 'ttl0'), 'utf8')));
const staleByteFile = fileOf(dir8, 'bexpired');
writeFileSync(staleByteFile, '0000000000001-1 bytes');
rec('s08_cache_expiry', 'c06 staleBytes=' + showBytes(ac8.getAsBinary('bexpired')));
rec('s08_cache_expiry', 'c07 staleBytesDeleted=' + boolStr(!existsSync(staleByteFile)));
writeFileSync(fileOf(dir8, 'bfresh'), '8888888888888-1 hello');
rec('s08_cache_expiry', 'c08 freshBytes=' + showBytes(ac8.getAsBinary('bfresh')));

const ac9 = AC.ACache.getByDir(join(tmpRoot, 's09'));
const obj = { a: 1, b: 'x' };
ac9.put('jsonObj', obj);
const back = ac9.getAsJSONObject('jsonObj');
rec('s09_cache_json', 'c01 objBack=' + show(back === null ? null : JSON.stringify(back)));
rec('s09_cache_json', 'c02 objGet=' + (back !== null ? (back['a'] as number).toString() : '<null>') + ',' +
  show(back !== null ? (back['b'] as string) : null));
const arr = [1, 'two'];
ac9.put('jsonArr', arr);
const arrBack = ac9.getAsJSONArray('jsonArr');
rec('s09_cache_json', 'c03 arrBack=' + show(arrBack === null ? null : JSON.stringify(arrBack)) +
  ',len=' + (arrBack !== null ? String(arrBack.length) : '<null>'));
rec('s09_cache_json', 'c04 raw=' + show(ac9.getAsString('jsonObj')));
ac9.put('bad', 'not json');
rec('s09_cache_json', 'c05 badObj=' + show(ac9.getAsJSONObject('bad') === null ? null : JSON.stringify(ac9.getAsJSONObject('bad'))));
rec('s09_cache_json', 'c06 badArr=' + show(ac9.getAsJSONArray('bad') === null ? null : JSON.stringify(ac9.getAsJSONArray('bad'))));
ac9.put('emptyArr', '[]');
rec('s09_cache_json', 'c07 emptyArrAsObj=' + boolStr(ac9.getAsJSONObject('emptyArr') !== null));
ac9.put('emptyObj', '{}');
rec('s09_cache_json', 'c08 emptyObjAsArr=' + boolStr(ac9.getAsJSONArray('emptyObj') !== null));

const dir10 = join(tmpRoot, 's10');
const ac10 = AC.ACache.getByDir(dir10);
const bin = new Uint8Array([0, 1, 2, 65, 66, 67, 127, 255, 128]);
ac10.put('bin', bin);
rec('s10_cache_binary', 'c01 binary=' + showBytes(ac10.getAsBinary('bin')));
const bmpBytes = new TextEncoder().encode('PNGDATA');
ac10.putBitmap('bmp', bmpBytes);
rec('s10_cache_binary', 'c02 bmpAsString=' + show(ac10.getAsString('bmp')));
const bmpBackBytes = ac10.getAsBitmap('bmp');
rec('s10_cache_binary', 'c03 bmpBack=' + show(bmpBackBytes === null ? null : new TextDecoder().decode(bmpBackBytes)));
const drBytes = new TextEncoder().encode('DRAWDATA');
ac10.putDrawable('dr', drBytes);
rec('s10_cache_binary', 'c04 drAsString=' + show(ac10.getAsString('dr')));
const drBackBytes = ac10.getAsDrawable('dr');
rec('s10_cache_binary', 'c05 drBack=' + show(drBackBytes === null ? null : new TextDecoder().decode(drBackBytes)));
ac10.put('rawbmp', new TextEncoder().encode('PROTO'));
const rawBmp = ac10.getAsBitmap('rawbmp');
rec('s10_cache_binary', 'c06 rawAsBitmap=' + show(rawBmp === null ? null : new TextDecoder().decode(rawBmp)));
ac10.put('emptyb', new Uint8Array(0));
rec('s10_cache_binary', 'c07 emptyAsBitmap=' + show(ac10.getAsBitmap('emptyb') === null ? null : 'non-null'));
rec('s10_cache_binary', 'c08 missingBmp=' + show(ac10.getAsBitmap('missing') === null ? null : 'non-null'));
ac10.put('bttl', new TextEncoder().encode('XYZ'), 60);
const braw = readFileSync(fileOf(dir10, 'bttl'));
const brawStr = new TextDecoder().decode(braw);
rec('s10_cache_binary', 'c09 bytesTtlShape=' + boolStr(/^\d{13}-60 XYZ$/.test(brawStr)));
ac10.put('bimg', new TextEncoder().encode('IMGBIN'));
const bimg = ac10.getAsBitmap('bimg');
rec('s10_cache_binary', 'c10 bytesAsBmp=' + show(bimg === null ? null : new TextDecoder().decode(bimg)));

const dir11 = join(tmpRoot, 's11');
const ac11 = AC.ACache.getByDir(dir11, 1000 * 1000, 1);
ac11.put('e1', 'first');
rec('s11_cache_evict', 'c01 e1=' + show(ac11.getAsString('e1')));
ac11.put('e2', 'second');
rec('s11_cache_evict', 'c02 e1After=' + show(ac11.getAsString('e1')));
rec('s11_cache_evict', 'c03 e2=' + show(ac11.getAsString('e2')));
rec('s11_cache_evict', 'c04 dirFileCount=' + String(namesIn(dir11).length));
ac11.clear();
rec('s11_cache_evict', 'c05 afterClearE2=' + show(ac11.getAsString('e2')));

// ---------------- DebugLog ----------------
buildDebugFlag = false;
PERF.clearHilog();
DBG.DebugLog.e('T', 'm-e');
DBG.DebugLog.d('T', 'm-d');
DBG.DebugLog.i('T', 'm-i');
DBG.DebugLog.w('T', 'm-w');
rec('s12_debug_log', 'c01 gateFalseEvents=' + String(PERF.hilogCalls.length));
buildDebugFlag = true;
PERF.clearHilog();
DBG.DebugLog.e('T', 'm-e');
DBG.DebugLog.d('T', 'm-d');
DBG.DebugLog.i('T', 'm-i');
DBG.DebugLog.w('T', 'm-w');
const levelChar: Record<string, string> = { error: 'e', debug: 'd', info: 'i', warn: 'w' };
rec('s12_debug_log', 'c02 gateTrue=' + PERF.hilogCalls.map((c: any) => levelChar[c.level] + '|' + c.tag + '|' + c.text).join(';'));
PERF.clearHilog();
const boom = new Error('boom');
DBG.DebugLog.e('T', 'msg', boom);
const t3: string = PERF.hilogCalls.length === 1 ? PERF.hilogCalls[0].text : '';
rec('s12_debug_log', 'c03 eWithThrowableOk=' + boolStr(t3.startsWith('msg\n') && t3.includes('boom')));
PERF.clearHilog();
DBG.DebugLog.e('T', boom);
const t4: string = PERF.hilogCalls.length === 1 ? PERF.hilogCalls[0].text : '';
rec('s12_debug_log', 'c04 eThrowableOnlyOk=' + boolStr(t4.includes('boom') && t4.includes('\n')));

// ---------------- AsyncFileHandler ----------------
const dir13 = join(tmpRoot, 's13');
mkdirSync(dir13, { recursive: true });
const path13 = join(dir13, 'async.log');
class LFmt extends AFH.Formatter {
  format(record: any): string { return 'L:' + record.message + '\n'; }
}
const h13 = new AFH.AsyncFileHandler(path13);
h13.level = AFH.LEVEL_INFO;
h13.formatter = new LFmt();
h13.publish(new AFH.LogRecord(AFH.LEVEL_INFO, 'hello'));
h13.publish(new AFH.LogRecord(AFH.LEVEL_WARNING, 'warn'));
h13.publish(null);
rec('s13_async_file_handler', 'c03 isLoggableNull=' + boolStr(h13.isLoggable(null)));
rec('s13_async_file_handler', 'c04 isLoggableInfo=' + boolStr(h13.isLoggable(new AFH.LogRecord(AFH.LEVEL_INFO, 'x'))));
h13.close();
rec('s13_async_file_handler', 'c01 content=' + show(readIfExists(path13)));
const path13b = join(dir13, 'off.log');
const h13b = new AFH.AsyncFileHandler(path13b);
h13b.level = AFH.LEVEL_OFF;
h13b.formatter = new LFmt();
h13b.publish(new AFH.LogRecord(AFH.LEVEL_INFO, 'off'));
h13b.close();
rec('s13_async_file_handler', 'c02 lenAfterOff=' + String(readIfExists(path13b).length));

// ---------------- LogUtils ----------------
class CaptureLogHandler extends AFH.LogHandler {
  records: string[] = [];
  publish(record: any): void {
    const lvl = record.level === 800 ? 'INFO' : record.level === 900 ? 'WARNING' : String(record.level);
    this.records.push(lvl + '|' + record.message);
  }
  close(): void {}
}
const cap14 = new CaptureLogHandler();
LOG.LogUtils.logger.addHandler(cap14);
rec('s14_log_utils_capture', 'c01 loggerName=' + show(LOG.LogUtils.logger.getName()));
rec('s14_log_utils_capture', 'c02 info=' + boolStr(LOG.LogUtils.logger.isLoggable(AFH.LEVEL_INFO)) +
  ' fine=' + boolStr(LOG.LogUtils.logger.isLoggable(AFH.LEVEL_FINE)));
LOG.LogUtils.d('Tag', 'hello');
LOG.LogUtils.dLazy('Tag', () => 'lazy-msg');
LOG.LogUtils.e('Tag', 'warn');
rec('s14_log_utils_capture', 'c03 captured=' + cap14.records.join(';'));
LOG.LogUtils.logger.removeHandler(cap14);

const datePatterns: [string, RegExp][] = [
  [LOG.TIME_PATTERN, /^\d{2}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\.\d{3}$/],
  ['yyyy', /^\d{4}$/],
  ['M/d H:m:s', /^(\d{1,2})\/(\d{1,2}) (\d{1,2}):(\d{1,2}):(\d{1,2})$/],
  ['yyyy-MM-dd', /^\d{4}-\d{2}-\d{2}$/],
  ['SSS', /^\d{3}$/],
];
for (let i = 0; i < datePatterns.length; i++) {
  const value = LOG.LogUtils.getCurrentDateStr(datePatterns[i][0]);
  rec('s15_log_date', label(i) + ' pattern=' + show(datePatterns[i][0]) + ' matches=' + boolStr(datePatterns[i][1].test(value)));
}

deviceInfo = new LOG.DeviceInfoSnapshot();
deviceInfo.manufacturer = 'Xiaomi';
deviceInfo.brand = 'Redmi';
deviceInfo.model = 'M2012K11AC';
deviceInfo.sdkInt = '30';
deviceInfo.release = '13';
deviceInfo.webViewUserAgent = 'UA-1';
deviceInfo.packageName = 'io.legado.app';
deviceInfo.heapSize = 12345678;
deviceInfo.versionName = '3.23';
deviceInfo.versionCode = 323;
const cap16 = new CaptureLogHandler();
LOG.LogUtils.logger.addHandler(cap16);
LOG.LogUtils.logDeviceInfo();
LOG.LogUtils.logger.removeHandler(cap16);
const msg16: string = cap16.records.length > 0 ? cap16.records[0] : '';
const lines16 = msg16.split('\n');
function line16(idx: number): string { return idx < lines16.length ? lines16[idx] : '<missing>'; }
rec('s16_log_device_info', 'c01 line0=' + show(line16(0)));
rec('s16_log_device_info', 'c02 line1=' + show(line16(1)));
rec('s16_log_device_info', 'c03 line2=' + show(line16(2)));
rec('s16_log_device_info', 'c04 line3=' + show(line16(3)));
rec('s16_log_device_info', 'c05 line4=' + show(line16(4)));
rec('s16_log_device_info', 'c06 line5=' + show(line16(5)));
rec('s16_log_device_info', 'c07 line6=' + show(line16(6)));
rec('s16_log_device_info', 'c08 heapRegex=' + boolStr(/^heapSize=\d+$/.test(line16(7))));
rec('s16_log_device_info', 'c09 line8=' + show(line16(8)));
rec('s16_log_device_info', 'c10 line9=' + show(line16(9)));
rec('s16_log_device_info', 'c11 lineCount=' + String(lines16.length));

const dir17 = join(tmpRoot, 's17');
const logs17 = join(dir17, 'logs');
mkdirSync(logs17, { recursive: true });
const oldLog = join(logs17, 'old.log');
writeFileSync(oldLog, 'old');
const eightDaysAgo = Date.now() - 8 * 24 * 3600 * 1000;
utimesSync(oldLog, new Date(eightDaysAgo), new Date(eightDaysAgo));
const okLog = join(logs17, 'ok.log');
writeFileSync(okLog, 'ok');
const lckLog = join(logs17, 'x.lck');
writeFileSync(lckLog, 'lck');
recordLogFlag = false;
LOG.LogUtils.init(dir17);
const extra17 = namesIn(logs17).filter((n: string) => !n.startsWith('appLog-')).sort();
rec('s17_log_init_files', 'c01 extra=' + extra17.join(','));
rec('s17_log_init_files', 'c02 oldGone=' + boolStr(!existsSync(oldLog)) + ' lckGone=' + boolStr(!existsSync(lckLog)) +
  ' okKept=' + boolStr(existsSync(okLog)));
function appLog17(): string | null {
  const list = namesIn(logs17).filter((n: string) => n.startsWith('appLog-')).sort();
  return list.length > 0 ? join(logs17, list[0]) : null;
}
function content17(): string {
  const p = appLog17();
  return p !== null ? readIfExists(p) : '';
}
LOG.LogUtils.d('T', 'm1');
rec('s17_log_init_files', 'c03 lenAfterOff=' + String(content17().length));
recordLogFlag = true;
LOG.LogUtils.upLevel();
LOG.LogUtils.d('T', 'm2');
LOG.LogUtils.e('T', 'err');
const content17s = content17();
const lines17 = content17s.split('\n').filter((l: string) => l.length > 0);
rec('s17_log_init_files', 'c04 lineCount=' + String(lines17.length));
const lineOk = lines17.length === 2 && lines17.every((l: string) =>
  /^\d{2}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\.\d{3}: T (m2|err)$/.test(l));
rec('s17_log_init_files', 'c05 linesOk=' + boolStr(lineOk));
rec('s17_log_init_files', 'c06 appLogCount=' + String(namesIn(logs17).filter((n: string) => n.startsWith('appLog-') && n.endsWith('.txt')).length));
const hs17 = LOG.LogUtils.logger.getHandlers();
for (let i = 0; i < hs17.length; i++) {
  LOG.LogUtils.logger.removeHandler(hs17[i]);
}
LOG.LogUtils.init(null);
rec('s17_log_init_files', 'c07 nullCtxHandlers=' + String(LOG.LogUtils.logger.getHandlers().length));

// ---------------- HandlerUtils ----------------
clearQueue();
clock.now = 1000;
mainThreadFlag = true;
rec('s18_handler_run', 'c01 isMain=' + boolStr(HU.isMainThread()));
let exec18 = 0;
HU.runOnUI(() => { exec18++; });
rec('s18_handler_run', 'c02 runOnUI-main=exec:' + String(exec18) + ' queued:' + String(pendingCount()));
const w18 = [0, 0];
clearQueue();
mainThreadFlag = false;
HU.runOnUI(() => { exec18++; });
w18[0] = exec18;
w18[1] = pendingCount();
mainThreadFlag = true;
rec('s18_handler_run', 'c03 runOnUI-worker-before=exec:' + String(w18[0]) + ' queued:' + String(w18[1]));
drainDue();
rec('s18_handler_run', 'c04 runOnUI-worker-after=exec:' + String(exec18) + ' queued:' + String(pendingCount()));
let io18 = 0;
mainThreadFlag = true;
HU.runOnIO(() => { io18++; });
rec('s18_handler_run', 'c05 runOnIO-main=exec:' + String(io18));
let io18b = 0;
mainThreadFlag = false;
HU.runOnIO(() => { io18b++; });
mainThreadFlag = true;
rec('s18_handler_run', 'c06 runOnIO-worker=exec:' + String(io18b));

// ---------------- Debounce / Throttle ----------------
resetClock(1000);
let n19 = 0;
const d19 = new DEB.Debounce<string>(100, -1, false, true, () => { n19++; return 'r' + n19; });
const v19a = d19.invoke();
rec('s19_debounce_basic', 'c01 invoke=' + show(v19a === null ? null : String(v19a)) + ' pending=' + boolStr(d19.pending()) + ' n=' + String(n19));
clock.now = 1050;
const v19b = d19.invoke();
rec('s19_debounce_basic', 'c02 invoke=' + show(v19b === null ? null : String(v19b)) + ' pending=' + boolStr(d19.pending()) + ' n=' + String(n19));
clock.now = 1100;
drainDue();
rec('s19_debounce_basic', 'c03 at1100 n=' + String(n19) + ' pending=' + boolStr(d19.pending()));
clock.now = 1150;
drainDue();
rec('s19_debounce_basic', 'c04 at1150 n=' + String(n19) + ' pending=' + boolStr(d19.pending()));
const f19 = d19.flush();
rec('s19_debounce_basic', 'c05 flush=' + show(f19 === null ? null : String(f19)) + ' n=' + String(n19) + ' pending=' + boolStr(d19.pending()));

resetClock(1000);
let n20 = 0;
const d20 = new DEB.Debounce<string>(100, -1, true, true, () => { n20++; return 'r' + n20; });
const v20a = d20.invoke();
rec('s20_debounce_leading', 'c01 invoke=' + show(v20a === null ? null : String(v20a)) + ' pending=' + boolStr(d20.pending()) + ' n=' + String(n20));
clock.now = 1030;
const v20b = d20.invoke();
rec('s20_debounce_leading', 'c02 invoke=' + show(v20b === null ? null : String(v20b)) + ' pending=' + boolStr(d20.pending()) + ' n=' + String(n20));
clock.now = 1100;
drainDue();
rec('s20_debounce_leading', 'c03 at1100 n=' + String(n20) + ' pending=' + boolStr(d20.pending()));
clock.now = 1130;
drainDue();
rec('s20_debounce_leading', 'c04 at1130 n=' + String(n20) + ' pending=' + boolStr(d20.pending()));
const f20 = d20.flush();
rec('s20_debounce_leading', 'c05 flush=' + show(f20 === null ? null : String(f20)) + ' n=' + String(n20));

resetClock(1000);
let n21 = 0;
const d21 = new DEB.Debounce<string>(100, 150, false, true, () => { n21++; return 'r' + n21; });
rec('s21_debounce_maxwait', 'c01 maxWait=' + String(d21.maxWait) + ' wait=' + String(d21.wait));
const v21a = d21.invoke();
rec('s21_debounce_maxwait', 'c02 invoke=' + show(v21a === null ? null : String(v21a)) + ' pending=' + boolStr(d21.pending()) + ' n=' + String(n21));
clock.now = 1050;
const v21b = d21.invoke();
rec('s21_debounce_maxwait', 'c03 invoke=' + show(v21b === null ? null : String(v21b)) + ' pending=' + boolStr(d21.pending()) + ' n=' + String(n21));
clock.now = 1070;
const v21c = d21.invoke();
rec('s21_debounce_maxwait', 'c04 invoke=' + show(v21c === null ? null : String(v21c)) + ' pending=' + boolStr(d21.pending()) + ' n=' + String(n21));
clock.now = 1150;
drainDue();
rec('s21_debounce_maxwait', 'c05 at1150 n=' + String(n21) + ' pending=' + boolStr(d21.pending()));
const f21 = d21.flush();
rec('s21_debounce_maxwait', 'c06 flush=' + show(f21 === null ? null : String(f21)) + ' n=' + String(n21));
resetClock(1000);
let n21b = 0;
const d21b = new DEB.Debounce<string>(100, 150, false, true, () => { n21b++; return 'r' + n21b; });
const v21d = d21b.invoke();
rec('s21_debounce_maxwait', 'c07 invoke@1000=' + show(v21d === null ? null : String(v21d)));
clock.now = 1150;
const v21e = d21b.invoke();
rec('s21_debounce_maxwait', 'c08 invoke@1150=' + show(v21e === null ? null : String(v21e)) + ' pending=' + boolStr(d21b.pending()));
drainDue();
rec('s21_debounce_maxwait', 'c09 drain@1150 n=' + String(n21b) + ' pending=' + boolStr(d21b.pending()));
clock.now = 1250;
drainDue();
rec('s21_debounce_maxwait', 'c10 drain@1250 n=' + String(n21b) + ' pending=' + boolStr(d21b.pending()));

resetClock(1000);
let n22 = 0;
const d22 = new DEB.Debounce<string>(100, -1, false, true, () => { n22++; return 'r' + n22; });
const v22a = d22.invoke();
rec('s22_debounce_cancel_flush', 'c01 invoke=' + show(v22a === null ? null : String(v22a)) + ' pending=' + boolStr(d22.pending()));
clock.now = 1050;
d22.cancel();
rec('s22_debounce_cancel_flush', 'c02 afterCancel pending=' + boolStr(d22.pending()) + ' queued=' + String(pendingCount()));
const f22 = d22.flush();
rec('s22_debounce_cancel_flush', 'c03 flushAfterCancel=' + show(f22 === null ? null : String(f22)));
clock.now = 1200;
drainDue();
rec('s22_debounce_cancel_flush', 'c04 afterAdvance n=' + String(n22) + ' pending=' + boolStr(d22.pending()));
clock.now = 1300;
const v22b = d22.invoke();
rec('s22_debounce_cancel_flush', 'c05 invoke=' + show(v22b === null ? null : String(v22b)) + ' pending=' + boolStr(d22.pending()));
clock.now = 1350;
const f22b = d22.flush();
rec('s22_debounce_cancel_flush', 'c06 flush=' + show(f22b === null ? null : String(f22b)) + ' n=' + String(n22) + ' pending=' + boolStr(d22.pending()));
clock.now = 1500;
drainDue();
rec('s22_debounce_cancel_flush', 'c07 afterAdvance2 n=' + String(n22) + ' pending=' + boolStr(d22.pending()));

resetClock(1000);
let n23 = 0;
const d23 = new DEB.Debounce<string>(100, -1, true, false, () => { n23++; return 'r' + n23; });
const v23a = d23.invoke();
rec('s23_debounce_trailing_false', 'c01 invoke=' + show(v23a === null ? null : String(v23a)) + ' pending=' + boolStr(d23.pending()) + ' n=' + String(n23));
clock.now = 1050;
const v23b = d23.invoke();
rec('s23_debounce_trailing_false', 'c02 invoke=' + show(v23b === null ? null : String(v23b)) + ' pending=' + boolStr(d23.pending()) + ' n=' + String(n23));
clock.now = 1100;
drainDue();
rec('s23_debounce_trailing_false', 'c03 at1100 n=' + String(n23) + ' pending=' + boolStr(d23.pending()));
clock.now = 1150;
drainDue();
rec('s23_debounce_trailing_false', 'c04 at1150 n=' + String(n23) + ' pending=' + boolStr(d23.pending()));
clock.now = 2000;
let n23b = 0;
const d23b = new DEB.Debounce<string>(100, -1, false, false, () => { n23b++; return 'r' + n23b; });
const v23c = d23b.invoke();
rec('s23_debounce_trailing_false', 'c05 none=' + show(v23c === null ? null : String(v23c)) + ' pending=' + boolStr(d23b.pending()));
clock.now = 2100;
drainDue();
rec('s23_debounce_trailing_false', 'c06 noneAt2100 n=' + String(n23b) + ' pending=' + boolStr(d23b.pending()));

resetClock(1000);
let n24 = 0;
const d24 = new DEB.Debounce<string>(100, -1, false, true, () => { n24++; return 'r' + n24; });
const v24a = d24.invoke();
rec('s24_debounce_clock_back', 'c01 invoke@1000=' + show(v24a === null ? null : String(v24a)) + ' pending=' + boolStr(d24.pending()));
clock.now = 500;
const v24b = d24.invoke();
rec('s24_debounce_clock_back', 'c02 invoke@500=' + show(v24b === null ? null : String(v24b)) + ' pending=' + boolStr(d24.pending()));
clock.now = 1100;
drainDue();
rec('s24_debounce_clock_back', 'c03 at1100 n=' + String(n24) + ' pending=' + boolStr(d24.pending()));

resetClock(1000);
let n25 = 0;
const th25 = new THR.Throttle<string>(100, true, true, () => { n25++; return 'r' + n25; });
rec('s25_throttle', 'c00 wait=' + String(th25.wait) + ' maxWait=' + String(th25.maxWait) + ' leading=' + boolStr(th25.leading) +
  ' trailing=' + boolStr(th25.trailing));
const v25a = th25.invoke();
rec('s25_throttle', 'c01 invoke=' + show(v25a === null ? null : String(v25a)) + ' pending=' + boolStr(th25.pending()) + ' n=' + String(n25));
clock.now = 1050;
const v25b = th25.invoke();
rec('s25_throttle', 'c02 invoke=' + show(v25b === null ? null : String(v25b)) + ' pending=' + boolStr(th25.pending()) + ' n=' + String(n25));
clock.now = 1100;
drainDue();
rec('s25_throttle', 'c03 at1100 n=' + String(n25) + ' pending=' + boolStr(th25.pending()));
clock.now = 1200;
const v25c = th25.invoke();
rec('s25_throttle', 'c04 invoke=' + show(v25c === null ? null : String(v25c)) + ' pending=' + boolStr(th25.pending()) + ' n=' + String(n25));
clock.now = 1250;
const v25d = th25.invoke();
rec('s25_throttle', 'c05 invoke=' + show(v25d === null ? null : String(v25d)) + ' pending=' + boolStr(th25.pending()) + ' n=' + String(n25));
clock.now = 1300;
drainDue();
rec('s25_throttle', 'c06 at1300 n=' + String(n25) + ' pending=' + boolStr(th25.pending()));
clock.now = 2000;
let n25b = 0;
const th25b = THR.throttle<string>(50, true, true, () => { n25b++; return 't' + n25b; });
rec('s25_throttle', 'c07 factoryType=' + boolStr(th25b instanceof THR.Throttle) + ' maxWait=' + String(th25b.maxWait) + ' wait=' + String(th25b.wait));
const v25e = th25b.invoke();
rec('s25_throttle', 'c08 factoryInvoke=' + show(v25e === null ? null : String(v25e)) + ' n=' + String(n25b));
clock.now = 2050;
drainDue();
rec('s25_throttle', 'c09 factoryAt2050 n=' + String(n25b) + ' pending=' + boolStr(th25b.pending()));

resetClock(1000);
let n26 = 0;
const d26 = DEB.debounce<string>(100, -1, false, true, () => { n26++; return 'x' + n26; });
rec('s26_debounce_factory', 'c00 wait=' + String(d26.wait) + ' maxWait=' + String(d26.maxWait) + ' leading=' + boolStr(d26.leading) +
  ' trailing=' + boolStr(d26.trailing));
const v26a = d26.invoke();
rec('s26_debounce_factory', 'c01 invoke=' + show(v26a === null ? null : String(v26a)) + ' pending=' + boolStr(d26.pending()) + ' n=' + String(n26));
clock.now = 1100;
drainDue();
rec('s26_debounce_factory', 'c02 at1100 n=' + String(n26) + ' pending=' + boolStr(d26.pending()));
let n26b = 0;
const d26b = DEB.debounce<string>(100, 120, true, false, () => { n26b++; return 'y' + n26b; });
const v26b = d26b.invoke();
rec('s26_debounce_factory', 'c03 maxWait=' + String(d26b.maxWait) + ' leading=' + boolStr(d26b.leading) +
  ' trailing=' + boolStr(d26b.trailing) + ' invoke=' + show(v26b === null ? null : String(v26b)) + ' n=' + String(n26b));

const target = join(REPO, 'out', 'case', 'utils-u6-network-cache-log-thread', 'actual.json');
mkdirSync(dirname(target), { recursive: true });
writeFileSync(target, JSON.stringify(scenarios, null, 2) + '\n');
process.stdout.write(JSON.stringify({
  ok: true,
  scenarios: scenarios.length,
  pages: scenarios.reduce((n: number, s: { scenario: string; pages: { text: string }[] }): number => n + s.pages.length, 0),
  target,
}) + '\n');
