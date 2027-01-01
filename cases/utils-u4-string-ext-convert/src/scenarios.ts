// cases/utils-u4-string-ext-convert/src/scenarios.ts —— stages[1]：重放（utils 批 U4 的 5 个文件）。
// 驱动逻辑与 harness/Main.kt 逐场景同构；被测逻辑只在 .tmp/tree 下的产品真身 .ts
// （prepare.mjs 从 entry/src/main/ets/** 复制并只改 import 后缀 / 两处平台边界替换）。
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const REPO = resolve(CASE_DIR, '../..');
const TREE = resolve(CASE_DIR, '.tmp/tree');
const UTILS = join(TREE, 'entry/src/main/ets/utils');

async function load(abs: string): Promise<any> {
  return import(pathToFileURL(abs).href);
}

const SE = await load(join(UTILS, 'StringExtensions.ts'));
const CE = await load(join(UTILS, 'ConvertExtensions.ts'));
const CFG = await load(join(UTILS, 'ConfigurationExtensions.ts'));
const TTS = await load(join(UTILS, 'TTSCacheUtils.ts'));
const COR = await load(join(UTILS, 'CoroutineExtensions.ts'));
const REC = await load(join(UTILS, '__fileutils_recorder.ts'));
const ConvertUtils = CE.ConvertUtils;
const hexString = CE.hexString;
const Configuration = CFG.Configuration;
const isNightMode = CFG.isNightMode;
const sysConfiguration = CFG.sysConfiguration;
const registerSysConfiguration = CFG.registerSysConfiguration;
const TTSCacheUtils = TTS.TTSCacheUtils;
const registerTtsCacheDirs = TTS.registerTtsCacheDirs;
const withTimeoutAsync = COR.withTimeoutAsync;
const withTimeoutOrNullAsync = COR.withTimeoutOrNullAsync;
const TimeoutCancellationException = COR.TimeoutCancellationException;

class ByteArrayInputStream {
  private readonly data: Uint8Array;
  private pos: number = 0;
  constructor(data: Uint8Array) {
    this.data = data;
  }
  read(buffer: Uint8Array, offset: number = 0, length: number = buffer.length - offset): number {
    if (length === 0) return 0;
    if (this.pos >= this.data.length) return -1;
    const n = Math.min(length, this.data.length - this.pos);
    buffer.set(this.data.subarray(this.pos, this.pos + n), offset);
    this.pos += n;
    return n;
  }
  skip(n: number): number {
    if (n <= 0) return 0;
    const k = Math.min(n, this.data.length - this.pos);
    this.pos += k;
    return k;
  }
  available(): number {
    return this.data.length - this.pos;
  }
  close(): void {
  }
}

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

function arrShow(items: string[]): string {
  return String(items.length) + ':' + items.map((x: string) => show(x)).join(',');
}

function boolStr(b: boolean): string {
  return b ? 'true' : 'false';
}

function hexBytes(bytes: Uint8Array): string {
  let out = '';
  for (let i = 0; i < bytes.length; i++) out += bytes[i].toString(16).padStart(2, '0');
  return out;
}

function bytes(s: string): Uint8Array {
  return new TextEncoder().encode(s);
}

function floatBits(v: number): string {
  const buf = new ArrayBuffer(4);
  const view = new DataView(buf);
  view.setFloat32(0, v, false);
  return view.getUint32(0, false).toString(16);
}

function splitLiteralRow(text: string, delims: string[], limit: number): string {
  try {
    return arrShow(SE.splitNotBlank(text, delims, limit));
  } catch (e) {
    return 'throws';
  }
}

function splitRegexRow(text: string, pattern: string, limit: number): string {
  try {
    return arrShow(SE.splitNotBlankRegex(text, new RegExp(pattern), limit));
  } catch (e) {
    return 'throws';
  }
}

function ipRow(text: string): string {
  const list = SE.parseIpsFromString(text);
  return list === null ? '<null>' : list.join(',');
}

async function main(): Promise<void> {
  const trims: (string | null)[] = [null, '', '   ', '\t\n', '  abc  ', '\u00a0abc\u3000', 'null', 'a b'];
  for (let i = 0; i < trims.length; i++) {
    const s = trims[i];
    rec('s01_safe_trim', label(i) + ' in=' + show(s) + ' out=' + show(SE.safeTrim(s)));
  }
  const kinds: (string | null)[] = [
    null, '', 'content://x', 'CONTENT://x', 'file:///a', 'FILE://a', 'http://a', 'HTTPS://a',
    'http://', 'data:text/plain;base64,AAAA', 'data:image/png;base64,QQ==', 'data:text/plain,abc',
    'data:;base64,', ' data:x;base64,AA==', 'data:x;base64,', 'https://evil',
  ];
  for (let i = 0; i < kinds.length; i++) {
    const s = kinds[i];
    rec('s02_kind_predicates', label(i) + ' in=' + show(s) + ' content=' + boolStr(SE.isContentScheme(s)) +
      ' uri=' + boolStr(SE.isUri(s)) + ' abs=' + boolStr(SE.isAbsUrl(s)) + ' data=' + boolStr(SE.isDataUrl(s)));
  }
  const jsons: (string | null)[] = [
    null, '', '{}', '[]', '{a}', '[1]', '  {}  ', '\u00a0[1]\u3000', '<a>', ' <a> ', '<>', '<a',
    'a<b>', '{}x', '[1][2]', '{"a":1}', 'null', '\n{}\n', '\t{\n}\n', ' { } ', ']', '{', '<>',
  ];
  for (let i = 0; i < jsons.length; i++) {
    const s = jsons[i];
    rec('s03_json_predicates', label(i) + ' in=' + show(s) + ' json=' + boolStr(SE.isJson(s)) +
      ' obj=' + boolStr(SE.isJsonObject(s)) + ' arr=' + boolStr(SE.isJsonArray(s)) + ' xml=' + boolStr(SE.isXml(s)));
  }
  const trues: (string | null)[] = [
    null, '', '   ', 'null', ' null ', 'false', 'FALSE', 'False', 'no', 'No', 'not', 'NOT',
    '0', '0.0', '0.00', '0a0', '0 0', '1', 'true', 'yes', 'abc', '  false  ', 'f', 'n', 'no\n',
  ];
  for (let i = 0; i < trues.length; i++) {
    const s = trues[i];
    rec('s04_is_true', label(i) + ' in=' + show(s) + ' f=' + boolStr(SE.isTrue(s, false)) + ' t=' + boolStr(SE.isTrue(s, true)));
  }
  const hexes = ['', '0', '09afAF', 'g', '12 3', '0x10', '\u00c4', 'ABCDEF', 'abcDEF0123'];
  for (let i = 0; i < hexes.length; i++) {
    rec('s05_is_hex', label(i) + ' in=' + show(hexes[i]) + ' out=' + boolStr(SE.isHex(hexes[i])));
  }
  {
    const cases: [string, string[], number[]][] = [
      ['a,,b,', [','], [0, 1, 2, 3]],
      [' a , b ', [','], [0, 2]],
      ['a\nb\n\nc', ['\n'], [0, 2]],
      ['a,b;c', [',', ';'], [0, 2]],
      ['a||b||', ['||'], [0, 2]],
      ['', [','], [0]],
      [',,,', [','], [0]],
      ['  x  ', [','], [0, -1]],
    ];
    let idx = 0;
    for (const c of cases) {
      for (const limit of c[2]) {
        rec('s06_split_literal', label(idx) + ' in=' + show(c[0]) + ' delims=' +
          c[1].map((d: string) => esc(d)).join('|') + ' limit=' + String(limit) + ' => ' +
          splitLiteralRow(c[0], c[1], limit));
        idx++;
      }
    }
  }
  {
    const cases: [string, string, number[]][] = [
      ['a,,b,', ',', [0, 1, 2]],
      [' a , b ', '[,;]', [0, 2]],
      ['a,b;c', '[,;]', [0]],
      [' a\u00a0,\u3000b ', ',', [0]],
      ['abc', ',', [0, 1]],
      ['a---b--c', '-+', [0, 2]],
      ['', ',', [0]],
    ];
    let idx = 0;
    for (const c of cases) {
      for (const limit of c[2]) {
        rec('s07_split_regex', label(idx) + ' in=' + show(c[0]) + ' re=' + show(c[1]) +
          ' limit=' + String(limit) + ' => ' + splitRegexRow(c[0], c[1], limit));
        idx++;
      }
    }
  }
  const mems: (string | null)[] = [null, '', 'abc', '中文', 'a\uD83D\uDE00b'];
  for (let i = 0; i < mems.length; i++) {
    rec('s08_memory_size', label(i) + ' in=' + show(mems[i]) + ' out=' + String(SE.memorySize(mems[i])));
  }
  const chs = ['abc', '中文', 'abc中', '，', '', '一', '\u4e00', '\u9fa5', '\u9fa6'];
  for (let i = 0; i < chs.length; i++) {
    rec('s09_is_chinese', label(i) + ' in=' + show(chs[i]) + ' out=' + boolStr(SE.isChinese(chs[i])));
  }
  const arrs = ['abc', '中文', 'a\uD83D\uDE00b', '\uD83D\uDE00', '', 'ab\uD83D', '\uDE00x'];
  for (let i = 0; i < arrs.length; i++) {
    rec('s10_to_string_array', label(i) + ' in=' + show(arrs[i]) + ' out=' + arrShow(SE.toStringArray(arrs[i])));
  }
  const escs = ['', 'abc', 'a.b*c+d?e^f$g|h\\i', '[](){}', '中文.+'];
  for (let i = 0; i < escs.length; i++) {
    rec('s11_escape_regex', label(i) + ' in=' + show(escs[i]) + ' out=' + show(SE.escapeRegex(escs[i])));
  }
  const encs = ['', 'abcXYZ09_.-~', 'a b', '中文', '\uD83D\uDE00', '%', '#', '?',
    "!$&'()*+,;=:@/?", '\n', 'a#b?c d', '\u00e9'];
  for (let i = 0; i < encs.length; i++) {
    rec('s12_encode_uri', label(i) + ' in=' + show(encs[i]) + ' out=' + show(SE.encodeURI(encs[i])));
  }
  const fns = ['', 'abc', 'a\\b/c:d*e?f"g<h>i|j', '书籍:第1章?.txt', 'nochange'];
  for (let i = 0; i < fns.length; i++) {
    rec('s13_normalize_file_name', label(i) + ' in=' + show(fns[i]) + ' out=' + show(SE.normalizeFileName(fns[i])));
  }
  const esjs = ['', 'abc', 'a\\b', '"quote"', "'single'", 'line1\nline2\r\nend',
    'tab\there', 'u\u2028v\u2029w', '\\n literal'];
  for (let i = 0; i < esjs.length; i++) {
    rec('s14_escape_for_js', label(i) + ' in=' + show(esjs[i]) + ' out=' + show(SE.escapeForJs(esjs[i])));
  }
  const qrjs = ['', 'abc', '\\', 'a\\b', '\\\\', 'a\nb'];
  for (let i = 0; i < qrjs.length; i++) {
    rec('s15_quote_replacement_js', label(i) + ' in=' + show(qrjs[i]) + ' out=' + show(SE.quoteReplacementJs(qrjs[i])));
  }
  const ips = ['127.0.0.1', ' 127.0.0.1 , 10.0.0.2 ', '127.0.0.1, bad host, 10.0.0.3',
    ' , ', '', 'bad host', '127.0.0.1, bad host', '0.0.0.0,255.255.255.255'];
  for (let i = 0; i < ips.length; i++) {
    rec('s16_parse_ips', label(i) + ' in=' + show(ips[i]) + ' out=' + ipRow(ips[i]));
  }

  const intObjs: any[] = ['123', '-45', '+7', ' 12', '12 ', '12.5', 'abc', '', '2147483647',
    '-2147483648', '2147483648', '0x10', '0012', '-0', '1e3', 'NaN', 123, -5, 0, 12.5, true, false];
  for (let i = 0; i < intObjs.length; i++) {
    const o = intObjs[i];
    rec('s20_to_int_obj', label(i) + ' in=' + show(String(o)) + ' out=' + String(ConvertUtils.toInt(o)));
  }
  const byteCases: number[][] = [
    [], [0], [1], [0x7f], [0x80], [0xff],
    [1, 2], [1, 2, 3, 4], [0xff, 0xff, 0xff, 0xff],
    [0x00, 0x01, 0x02, 0x03], [1, 2, 3, 4, 5],
    [0x80, 0, 0, 0], [0xff, 0xff, 0xff, 0x7f],
  ];
  for (let i = 0; i < byteCases.length; i++) {
    const b = new Uint8Array(byteCases[i].length);
    for (let k = 0; k < b.length; k++) b[k] = byteCases[i][k];
    rec('s21_to_int_bytes', label(i) + ' in=' + hexBytes(b) + ' out=' + String(ConvertUtils.toIntFromBytes(b)));
  }
  const floatObjs: any[] = ['1.5', '-2', ' 3.25f ', 'abc', 'NaN', 'Infinity', '-Infinity', '+Infinity',
    '1e3', '0.1', '3.4028235e38', '1e39', '1.4e-45', '', '0x1.0p0', '0x1.8p1', '-0.0', 2.5, 1];
  for (let i = 0; i < floatObjs.length; i++) {
    const o = floatObjs[i];
    rec('s22_to_float_obj', label(i) + ' in=' + show(String(o)) + ' bits=' + floatBits(ConvertUtils.toFloat(o)));
  }
  {
    rec('s23_to_string_objects', 'c01=' + show(ConvertUtils.toString(['a', 'b'], ',')));
    rec('s23_to_string_objects', 'c02=' + show(ConvertUtils.toString([], ',')));
    rec('s23_to_string_objects', 'c03=' + show(ConvertUtils.toString([1, 2.5, true], '|')));
    rec('s23_to_string_objects', 'c04=' + show(ConvertUtils.toString(['x'], '')));
    rec('s23_to_string_objects', 'c05=' + show(ConvertUtils.toString(['中', 3], '=>')));
  }
  const sizes = [0, -1, -1024, 1, 999, 1023, 1024, 1025, 1536, 2048, 1048575,
    1048576, 1572864, 1073741824, 10737418240, 1099511627775, 1099511627776];
  for (let i = 0; i < sizes.length; i++) {
    rec('s24_format_file_size', label(i) + ' in=' + String(sizes[i]) + ' out=' + show(ConvertUtils.formatFileSize(sizes[i])));
  }
  {
    const cases: [string, string, string][] = [
      ['a\nb\nc', 'utf-8', 'utf-8'],
      ['a\n\n', 'utf-8', 'utf-8'],
      ['', 'utf-8', 'utf-8'],
      ['a', 'utf-8', 'utf-8'],
      ['a\r\nb\rc\n', 'utf-8', 'utf-8'],
      ['中文\n行', 'utf-8', 'utf-8'],
    ];
    for (let i = 0; i < cases.length; i++) {
      const b = bytes(cases[i][0]);
      const stream = new ByteArrayInputStream(b);
      rec('s25_stream_to_string', label(i) + ' in=' + hexBytes(b) + ' cs=' + cases[i][1] + ' out=' +
        show(ConvertUtils.toStringFromStream(stream, cases[i][2])));
    }
  }
  const hexInts = [0, 15, 16, 255, 256, 4096, -1, -2147483648, 2147483647, -559038737];
  for (let i = 0; i < hexInts.length; i++) {
    rec('s26_hex_string', label(i) + ' in=' + String(hexInts[i]) + ' out=' + hexString(hexInts[i]));
  }

  const modes = [0x00, 0x01, 0x10, 0x20, 0x30, 0x11, 0x21, 0x2f, 0x31, 0xff];
  for (let i = 0; i < modes.length; i++) {
    rec('s30_is_night_mode', label(i) + ' uiMode=' + String(modes[i]) + ' out=' + boolStr(isNightMode(new Configuration(modes[i]))));
  }
  let currentCfg = new Configuration(0x21);
  registerSysConfiguration(() => currentCfg);
  const sc1 = sysConfiguration();
  rec('s31_sys_configuration', 'c01=uiMode=' + String(sc1.uiMode) + ' night=' + boolStr(isNightMode(sc1)));
  currentCfg = new Configuration(0x10);
  const sc2 = sysConfiguration();
  rec('s31_sys_configuration', 'c02=uiMode=' + String(sc2.uiMode) + ' night=' + boolStr(isNightMode(sc2)));

  let extDir: string | null = '/cache-ext';
  let cacheDir = '/cache-int';
  registerTtsCacheDirs(() => extDir, () => cacheDir);
  REC.recordedCalls.length = 0;
  TTSCacheUtils.clearTtsCache();
  rec('s40_clear_tts_cache', 'c01=external=>' + REC.recordedCalls.join(';'));
  REC.recordedCalls.length = 0;
  extDir = null;
  TTSCacheUtils.clearTtsCache();
  rec('s40_clear_tts_cache', 'c02=fallback=>' + REC.recordedCalls.join(';'));

  const delay = (ms: number): Promise<void> => new Promise<void>((r) => setTimeout(r, ms));
  {
    const v1 = await withTimeoutAsync(5000, () => delay(5).then(() => 'ok'));
    rec('s50_with_timeout_async', 'c01=success=>' + show(v1));
    const v2 = await withTimeoutAsync(5000, () => Promise.resolve('instant'));
    rec('s50_with_timeout_async', 'c02=instant=>' + show(v2));
    let v3: string;
    try {
      await withTimeoutAsync(30, () => delay(400).then(() => 'late'));
      v3 = 'no-timeout';
    } catch (e) {
      v3 = 'timeout=>' + esc((e as Error).message);
    }
    rec('s50_with_timeout_async', 'c03=' + v3);
  }
  {
    const v4 = await withTimeoutOrNullAsync(5000, () => delay(5).then(() => 'v'));
    rec('s51_with_timeout_or_null', 'c01=' + show(v4));
    const v5 = await withTimeoutOrNullAsync(30, () => delay(400).then(() => 'late'));
    rec('s51_with_timeout_or_null', 'c02=' + show(v5));
  }
  {
    const te = new TimeoutCancellationException('Timed out waiting for 30 ms');
    rec('s52_timeout_exception', 'cls=' + te.constructor.name + ' msg=' + show(te.message));
  }

  const target = join(REPO, 'out', 'case', 'utils-u4-string-ext-convert', 'actual.json');
  mkdirSync(dirname(target), { recursive: true });
  writeFileSync(target, JSON.stringify(scenarios, null, 2) + '\n');
  process.stdout.write(JSON.stringify({
    ok: true,
    scenarios: scenarios.length,
    pages: scenarios.reduce((n: number, s: { scenario: string; pages: { text: string }[] }): number => n + s.pages.length, 0),
    target,
  }) + '\n');
}

main();
