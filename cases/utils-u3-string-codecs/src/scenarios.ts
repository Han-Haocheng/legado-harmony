// cases/utils-u3-string-codecs/src/scenarios.ts —— stages[1]：31 场景重放（utils 批 U3 的 6 个文件）。
// 驱动逻辑与 harness/Main.kt 逐场景同构；被测逻辑只在 .tmp/tree 下的产品真身 .ts
// （prepare.mjs 从 entry/src/main/ets/** 复制并只改 import 后缀 / 一处 @kit.ArkTS 边界）。
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { gzipSync } from 'node:zlib';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const REPO = resolve(CASE_DIR, '../..');
const TREE = resolve(CASE_DIR, '.tmp/tree');
const UTILS = join(TREE, 'entry/src/main/ets/utils');

async function load(abs: string): Promise<any> {
  return import(pathToFileURL(abs).href);
}

const SU = await load(join(UTILS, 'StringUtils.ts'));
const EU = await load(join(UTILS, 'EncoderUtils.ts'));
const IE = await load(join(UTILS, 'InputStreamExtensions.ts'));
const JU = await load(join(UTILS, 'JsURL.ts'));
const IT = await load(join(UTILS, 'IntentType.ts'));
const RC = await load(join(UTILS, 'RandomColor.ts'));
const StringUtils = SU.StringUtils;
const EncoderUtils = EU.EncoderUtils;
const JsURL = JU.JsURL;
const IntentType = IT.IntentType;
const RandomColor = RC.RandomColor;
const isJson = IE.isJson;
const contains = IE.contains;

class ByteArrayInputStream {
  private readonly data: Uint8Array;
  private pos: number = 0;
  constructor(data: Uint8Array) {
    this.data = data;
  }
  read(buffer: Uint8Array, offset: number = 0, length: number = buffer.length - offset): number {
    if (length === 0) {
      return 0;
    }
    if (this.pos >= this.data.length) {
      return -1;
    }
    const n = Math.min(length, this.data.length - this.pos);
    buffer.set(this.data.subarray(this.pos, this.pos + n), offset);
    this.pos += n;
    return n;
  }
  skip(n: number): number {
    if (n <= 0) {
      return 0;
    }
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

function show(s: string | null): string {
  return s === null ? '<null>' : '[' + esc(s) + ']';
}

function hex(bytes: Uint8Array): string {
  let out = '';
  for (let i = 0; i < bytes.length; i++) {
    out += bytes[i].toString(16).padStart(2, '0');
  }
  return out;
}

function bytes(s: string): Uint8Array {
  return new TextEncoder().encode(s);
}

function label(i: number): string {
  return 'c' + String(i + 1).padStart(2, '0');
}

function gzipBase64(text: string): string {
  return gzipSync(bytes(text)).toString('base64');
}

function resultShow(r: any): string {
  return r.isSuccess() ? 'success=' + show(r.getOrThrow()) : 'failure';
}

function urlFields(u: any): string {
  const params = u.searchParams;
  let p = '<null>';
  if (params !== null) {
    const keys: string[] = Array.from(params.keys()).sort();
    p = keys.map((k: string) => esc(k) + '=' + esc(params.get(k))).join('&');
  }
  return 'host=' + show(u.host) + '|origin=' + show(u.origin) + '|path=' + show(u.pathname) +
    '|params=' + show(params === null ? null : p);
}

function urlRow(url: string): string {
  try {
    return 'out=' + urlFields(new JsURL(url));
  } catch (e) {
    return 'throws';
  }
}

function urlBaseRow(url: string, base: string): string {
  try {
    return 'out=' + urlFields(new JsURL(url, base));
  } catch (e) {
    return 'throws';
  }
}

function main(): void {
  // s01 halfToFull
  {
    const inputs = ['abc 123', '', '中文', '~!@', '　', 'AZ~'];
    for (let i = 0; i < inputs.length; i++) {
      rec('s01_half_to_full', label(i) + '=in=' + show(inputs[i]) + ' out=' + show(StringUtils.halfToFull(inputs[i])));
    }
  }
  // s02 fullToHalf
  {
    const inputs = ['ＡＢＣ　１２３', '中文', '', 'ａｂｃ！'];
    for (let i = 0; i < inputs.length; i++) {
      rec('s02_full_to_half', label(i) + '=in=' + show(inputs[i]) + ' out=' + show(StringUtils.fullToHalf(inputs[i])));
    }
  }
  // s03 toFirstCapital
  {
    const inputs = ['hello', 'Hello world', '1abc', '中文abc', 'é'];
    for (let i = 0; i < inputs.length; i++) {
      rec('s03_to_first_capital', label(i) + '=in=' + show(inputs[i]) + ' out=' + show(StringUtils.toFirstCapital(inputs[i])));
    }
  }
  // s04 chineseNumToInt
  {
    const inputs = ['一零二五', '一千零二十五', '一千二', '十二', '一百二十三', '五万', '三亿', 'abc', '两千零五'];
    for (let i = 0; i < inputs.length; i++) {
      rec('s04_chinese_num_to_int', label(i) + '=in=' + show(inputs[i]) + ' out=' + String(StringUtils.chineseNumToInt(inputs[i])));
    }
  }
  // s05 stringToInt
  {
    const inputs = ['123', ' 12 3 ', '１２３', '一百二十三', '-42', 'abc', ''];
    for (let i = 0; i < inputs.length; i++) {
      rec('s05_string_to_int', label(i) + '=in=' + show(inputs[i]) + ' out=' + String(StringUtils.stringToInt(inputs[i])));
    }
    rec('s05_string_to_int', 'c08=in=<null> out=' + String(StringUtils.stringToInt(null)));
  }
  // s06 isContainNumber
  {
    const inputs = ['abc123', 'abc', '', '１２３'];
    for (let i = 0; i < inputs.length; i++) {
      rec('s06_contain_number', label(i) + '=in=' + show(inputs[i]) + ' out=' + String(StringUtils.isContainNumber(inputs[i])));
    }
  }
  // s07 isNumeric
  {
    const inputs = ['123', '-123', '+123', '12a', '', '１２３', '123\n'];
    for (let i = 0; i < inputs.length; i++) {
      rec('s07_numeric', label(i) + '=in=' + show(inputs[i]) + ' out=' + String(StringUtils.isNumeric(inputs[i])));
    }
  }
  // s08 wordCountFormat(Int)
  {
    const wordsList = [0, -5, 500, 10000, 10001, 15000, 20000, 12345, 16777217];
    for (let i = 0; i < wordsList.length; i++) {
      rec('s08_word_count_int', label(i) + '=in=' + String(wordsList[i]) + ' out=' + show(StringUtils.wordCountFormat(wordsList[i])));
    }
  }
  // s09 wordCountFormat(String?)
  {
    const inputs = ['123', '15000', 'abc', '', '１２３', '10000', '-123'];
    for (let i = 0; i < inputs.length; i++) {
      rec('s09_word_count_str', label(i) + '=in=' + show(inputs[i]) + ' out=' + show(StringUtils.wordCountFormatText(inputs[i])));
    }
    rec('s09_word_count_str', 'c08=in=<null> out=' + show(StringUtils.wordCountFormatText(null)));
  }
  // s10 trim
  {
    const inputs = [' a b ', '　全角　', '', '   ', '\tabc\n', '\u0000a'];
    for (let i = 0; i < inputs.length; i++) {
      rec('s10_trim', label(i) + '=in=' + show(inputs[i]) + ' out=' + show(StringUtils.trim(inputs[i])));
    }
  }
  // s11 repeat
  {
    const pairs: [string, number][] = [['ab', 3], ['', 5], ['x', 1], ['y', 0], ['z', -1]];
    for (let i = 0; i < pairs.length; i++) {
      rec('s11_repeat', label(i) + '=in=' + show(pairs[i][0]) + 'x' + String(pairs[i][1]) + ' out=' + show(StringUtils.repeat(pairs[i][0], pairs[i][1])));
    }
  }
  // s12 removeUTFCharacters
  {
    const inputs = ['\\u4e2d\\u6587', 'no-escape', '\\u0041', '\\uZZZZ', '\\u00e9'];
    for (let i = 0; i < inputs.length; i++) {
      rec('s12_remove_utf', label(i) + '=in=' + show(inputs[i]) + ' out=' + show(StringUtils.removeUTFCharacters(inputs[i])));
    }
    rec('s12_remove_utf', 'c06=in=<null> out=' + show(StringUtils.removeUTFCharacters(null)));
  }
  // s13 compress
  {
    const inputs = ['hello', '中文字符串 abc', StringUtils.repeat('repeat-', 32), ''];
    for (let i = 0; i < inputs.length; i++) {
      const compressed = StringUtils.compress(inputs[i]);
      const b64len = compressed.isSuccess() ? compressed.getOrThrow().length : -1;
      const roundtrip = compressed.fold((v: string) => StringUtils.unCompress(v).isSuccess() ? 'success' : 'failure', () => 'skip');
      rec('s13_gzip_roundtrip', label(i) + '=in=' + show(inputs[i]) + ' compressed=' + (compressed.isSuccess() ? 'success' : 'failure') +
        ' b64len=' + String(b64len) + ' b64=' + show(compressed.getOrDefault('')) + ' roundtrip=' + roundtrip);
    }
  }
  // s14 dateConvert
  {
    const pairs: [string, string][] = [
      ['2020-01-01 00:00', 'yyyy-MM-dd HH:mm'],
      ['1999-12-31 00:00', 'yyyy-MM-dd HH:mm'],
      ['not-a-date', 'yyyy-MM-dd HH:mm'],
      ['2020-01-01 15:30', 'yyyy-MM-dd HH:mm'],
    ];
    for (let i = 0; i < pairs.length; i++) {
      rec('s14_date_convert', label(i) + '=in=' + show(pairs[i][0]) + ' pattern=' + pairs[i][1] + ' out=' + show(StringUtils.dateConvert(pairs[i][0], pairs[i][1])));
    }
  }
  // s15 formatFriendlyDate
  {
    const pairs: [string, string][] = [['2020-01-01', 'yyyy-MM-dd'], ['2025-06-15', 'yyyy-MM-dd'], ['not-a-date', 'yyyy-MM-dd']];
    for (let i = 0; i < pairs.length; i++) {
      rec('s15_format_friendly_date', label(i) + '=in=' + show(pairs[i][0]) + ' pattern=' + pairs[i][1] + ' out=' + show(StringUtils.formatFriendlyDate(pairs[i][0], pairs[i][1])));
    }
  }
  // s16 unCompress valid
  {
    const texts = ['hello', '中文字符串 abc', StringUtils.repeat('gzip-', 40), ''];
    for (let i = 0; i < texts.length; i++) {
      rec('s16_uncompress_valid', label(i) + '=plain=' + show(texts[i]) + ' out=' + resultShow(StringUtils.unCompress(gzipBase64(texts[i]))));
    }
  }
  // s16 unCompress invalid
  {
    const raws = ['not base64!!', 'aGVsbG8=', '', 'H4sIAAAAAAAA/w==', '!!!!'];
    for (let i = 0; i < raws.length; i++) {
      rec('s16_uncompress_invalid', label(i) + '=raw=' + show(raws[i]) + ' out=' + resultShow(StringUtils.unCompress(raws[i])));
    }
  }
  // s17 base64Encode(String, flags)
  {
    const a100 = StringUtils.repeat('a', 100);
    const pairs: [string, number][] = [
      ['hello', 2], ['hello', 0], ['hello', 1], ['hello', 8], ['??>>', 8], ['??>>', 2],
      [a100, 0], [a100, 4], [a100, 2], [a100, 6], ['', 2], ['中文', 2],
    ];
    for (let i = 0; i < pairs.length; i++) {
      rec('s17_base64_encode_text', label(i) + '=in=' + show(pairs[i][0]) + ' flags=' + String(pairs[i][1]) + ' out=' + show(EncoderUtils.base64EncodeText(pairs[i][0], pairs[i][1])));
    }
  }
  // s18 base64Encode(ByteArray, flags)
  {
    const all = Uint8Array.from({ length: 256 }, (_v: number, i: number) => i);
    const cases: [Uint8Array, number][] = [[all, 2], [all, 0], [all, 8], [all, 1], [bytes('hello'), 2], [new Uint8Array(0), 0]];
    for (let i = 0; i < cases.length; i++) {
      rec('s18_base64_encode_bytes', label(i) + '=bytes=' + hex(cases[i][0]) + ' len=' + String(cases[i][0].length) + ' flags=' + String(cases[i][1]) + ' out=' + show(EncoderUtils.base64Encode(cases[i][0], cases[i][1])));
    }
  }
  // s19 base64DecodeToByteArray
  {
    const pairs: [string, number][] = [
      ['aGVsbG8=', 0], ['aGVsbG8=', 2], ['aGVsbG8=\n', 0], ['aGVsbG8=\r\n', 2],
      ['Pz8-Pg==', 8], ['5Lit5paH', 2], ['', 0], ['a', 0], ['!!!!', 0], ['aGVsbG8', 0], ['aGVsbG8==', 0],
    ];
    for (let i = 0; i < pairs.length; i++) {
      let out: string;
      try { out = 'hex=' + hex(EncoderUtils.base64DecodeToByteArray(pairs[i][0], pairs[i][1])); } catch (e) { out = 'throws'; }
      rec('s19_base64_decode_bytes', label(i) + '=in=' + show(pairs[i][0]) + ' flags=' + String(pairs[i][1]) + ' out=' + out);
    }
  }
  // s20 base64Decode(String, flags)
  {
    const pairs: [string, number][] = [['aGVsbG8=', 0], ['5Lit5paH', 2], ['!!', 0], ['', 0], ['YQ==', 0]];
    for (let i = 0; i < pairs.length; i++) {
      let out: string;
      try { out = show(EncoderUtils.base64Decode(pairs[i][0], pairs[i][1])); } catch (e) { out = 'throws'; }
      rec('s20_base64_decode_text', label(i) + '=in=' + show(pairs[i][0]) + ' flags=' + String(pairs[i][1]) + ' out=' + out);
    }
  }
  // s21 base64 round-trip
  {
    const patterns: Uint8Array[] = [Uint8Array.from({ length: 256 }, (_v: number, i: number) => i), bytes('hello'), bytes('中文'), new Uint8Array(0)];
    for (let i = 0; i < patterns.length; i++) {
      const orig = patterns[i];
      const enc = EncoderUtils.base64Encode(orig, 2);
      const back = EncoderUtils.base64DecodeToByteArray(enc, 2);
      const same = hex(back) === hex(orig);
      rec('s21_base64_roundtrip', label(i) + '=orig=' + hex(orig) + ' enc=' + show(enc) + ' back=' + hex(back) + ' same=' + String(same));
    }
  }
  // s22 isJson
  {
    const inputs = [
      '{}', '[]', '{ }', ' {} ', '[1,2]', '{bad', 'abc', '', '   ',
      '{' + ' '.repeat(200) + '}', '[' + ' '.repeat(300) + ']',
      '{"a":"' + 'x'.repeat(300) + '"}',
      '[' + '0,'.repeat(100) + '0]',
      'x'.repeat(300) + '}',
      '{' + ' '.repeat(120) + '}',
    ];
    for (let i = 0; i < inputs.length; i++) {
      rec('s22_is_json', label(i) + '=len=' + String(inputs[i].length) + ' out=' + String(isJson(new ByteArrayInputStream(bytes(inputs[i])))));
    }
  }
  // s23 null stream isJson
  rec('s23_is_json_null', 'c01=out=' + String(isJson(null)));
  // s24 contains
  {
    const pairs: [string, string][] = [
      ['hello world', 'world'], ['hello world', 'xyz'], ['abc123def', '\\d+'],
      ['abc', '^abc$'], ['line1\nline2', 'line2'], ['', 'a'], ['中文测试', '测试'],
      ['aaab', 'a{2,}b'], ['abc', '[A-Z]+'],
    ];
    for (let i = 0; i < pairs.length; i++) {
      rec('s24_stream_contains', label(i) + '=in=' + show(pairs[i][0]) + ' pat=' + show(pairs[i][1]) + ' out=' + String(contains(new ByteArrayInputStream(bytes(pairs[i][0])), pairs[i][1])));
    }
  }
  // s25 null stream contains
  rec('s25_stream_contains_null', 'c01=out=' + String(contains(null, 'x')));
  // s26 JsURL full
  {
    const urls = [
      'https://example.com/path/to?x=1&y=2',
      'http://example.com:8080/a/b?q=hello%20world&plus=a+b&empty=',
      'https://example.com',
      'https://example.com/a?b=1=2&c=%E4%B8%AD%E6%96%87',
      'file://localhost/tmp/a.txt',
      'ftp://user@host.example:21/dir/file',
      'http://example.com/path',
      'http://example.com/?a=1',
      'http://example.com/path?',
      'http://example.com/path?a',
      'http://example.com/path?a=%ZZ',
      'not a url',
      'https://example.com/a/b?x=1&x=2',
    ];
    for (let i = 0; i < urls.length; i++) {
      rec('s26_jsurl_full', label(i) + '=in=' + show(urls[i]) + ' ' + urlRow(urls[i]));
    }
  }
  // s27 JsURL base
  {
    const pairs: [string, string][] = [
      ['b?z=9', 'https://example.com/a/c'],
      ['/root?k=v', 'https://example.com/a/c?old=1'],
      ['?q=2', 'https://example.com/a/c?old=1'],
      ['http://other.org/x?p=1', 'https://example.com/a/c'],
      ['c', 'https://example.com/a'],
      ['c', 'https://example.com:8443/a/b'],
    ];
    for (let i = 0; i < pairs.length; i++) {
      rec('s27_jsurl_base', label(i) + '=rel=' + show(pairs[i][0]) + ' base=' + show(pairs[i][1]) + ' ' + urlBaseRow(pairs[i][0], pairs[i][1]));
    }
  }
  // s28 IntentType.from(path)
  {
    const paths: (string | null)[] = [
      'a/b/c.mp3', 'a/b/c.m4a', 'a/b/c.mp4', 'c.3gp', 'c.MP3', 'img.JPG', 'a.txt', 'a.json',
      'a.log', 'a.apk', 'a.tar.gz', 'noext', 'dir/', 'file.', 'a.b/c', '/', 'c.mid', 'c.xmf',
      'c.ogg', 'c.wav', 'c.gif', 'c.png', 'c.jpeg', 'c.bmp', null,
    ];
    for (let i = 0; i < paths.length; i++) {
      rec('s28_intent_type', label(i) + '=in=' + show(paths[i]) + ' out=' + show(IntentType.from(paths[i])));
    }
  }
  // s29 IntentType.from(Uri) / from(File)
  {
    rec('s29_intent_type_uri_file', 'c01=uri=' + show('content://x/a.mp3') + ' out=' + show(IntentType.fromUri('content://x/a.mp3')));
    rec('s29_intent_type_uri_file', 'c02=uri=' + show('https://x/y.PNG?z=1') + ' out=' + show(IntentType.fromUri('https://x/y.PNG?z=1')));
    rec('s29_intent_type_uri_file', 'c03=file=' + show('/storage/a.txt') + ' out=' + show(IntentType.fromFile('/storage/a.txt')));
    rec('s29_intent_type_uri_file', 'c04=file=' + show('/storage/a.MP4') + ' out=' + show(IntentType.fromFile('/storage/a.MP4')));
  }
  // s30 RandomColor
  {
    const combos = [
      [255, 80, 200, 200], [0, 0, 255, 100], [300, -10, 300, 100],
      [-5, 100, 150, 100], [128, 0, 255, 100], [10, 200, 300, 100],
      [10, -5, -1, 1], [999999, 80, 200, 50],
    ];
    for (let i = 0; i < combos.length; i++) {
      const alpha = combos[i][0]; const lower = combos[i][1]; const upper = combos[i][2]; const samples = combos[i][3];
      const prefix = label(i) + '=a=' + String(alpha) + ' l=' + String(lower) + ' u=' + String(upper);
      try {
        const rc = new RandomColor(alpha, lower, upper);
        const effA = alpha > 255 ? 255 : (alpha < 0 ? 0 : alpha);
        const effL = lower < 0 ? 0 : lower;
        const effU = upper > 255 ? 255 : upper;
        let alphaOk = true; let rangeOk = true; let buildThrows = false;
        try {
          for (let n = 0; n < samples; n++) {
            const color = rc.build();
            const a = (color >>> 24) & 0xff;
            const r = (color >>> 16) & 0xff;
            const g = (color >>> 8) & 0xff;
            const b = color & 0xff;
            if (a !== effA) alphaOk = false;
            if (r < effL || r > effU || g < effL || g > effU || b < effL || b > effU) rangeOk = false;
          }
        } catch (e) { buildThrows = true; }
        rec('s30_random_color', prefix + ' alphaOk=' + String(alphaOk) + ' rangeOk=' + String(rangeOk) + ' buildThrows=' + String(buildThrows));
      } catch (e) {
        rec('s30_random_color', prefix + ' ctorThrows=true');
      }
    }
  }
  // s31 RandomColor default ctor
  {
    const rc = new RandomColor();
    let alphaOk = true; let rangeOk = true;
    for (let n = 0; n < 200; n++) {
      const color = rc.build();
      if (((color >>> 24) & 0xff) !== 255) alphaOk = false;
      const r = (color >>> 16) & 0xff; const g = (color >>> 8) & 0xff; const b = color & 0xff;
      if (r < 80 || r > 200 || g < 80 || g > 200 || b < 80 || b > 200) rangeOk = false;
    }
    rec('s31_random_color_default', 'c01=a=255 l=80 u=200 alphaOk=' + String(alphaOk) + ' rangeOk=' + String(rangeOk));
  }

  const target = join(REPO, 'out', 'case', 'utils-u3-string-codecs', 'actual.json');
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
