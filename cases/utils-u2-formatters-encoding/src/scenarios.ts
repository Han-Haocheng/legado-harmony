// cases/utils-u2-formatters-encoding/src/scenarios.ts —— stages[1]：11 场景重放（utils 批 U2 的 6 个文件）。
// 驱动逻辑与 cases/utils-u2-formatters-encoding/harness/Main.kt 逐场景同构；
// 被测逻辑只在 .tmp/tree 下的产品真身 .ts（prepare.mjs 从 entry/src/main/ets/** 复制并只改 import 后缀/两处平台边界）。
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

const RRT = await load(join(UTILS, 'ReadRecordTimeFormatter.ts'));
const TIME = await load(join(UTILS, 'TimeUtils.ts'));
const TE = await load(join(UTILS, 'ThrowableExtensions.ts'));
const BOM = await load(join(UTILS, 'Utf8BomUtils.ts'));
const UUID = await load(join(UTILS, 'UuidExtensions.ts'));
const CE = await load(join(UTILS, 'CustomExportUtils.ts'));
const SETTINGS = await load(join(UTILS, '__stub_settings_gateways.ts'));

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

function label(i: number): string {
  return 'c' + String(i + 1).padStart(2, '0');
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

function bin(...values: number[]): Uint8Array {
  return new Uint8Array(values);
}

function fakeError(message: string, stack: string): Error {
  const e = new Error(message);
  e.stack = stack;
  return e;
}

function bomBytesRow(lab: string, input: Uint8Array): string {
  const out: Uint8Array = BOM.Utf8BomUtils.removeUTF8BOMBytes(input);
  return lab + '=len=' + out.length + ' hex=' + hex(out) + ' same=' + String(out === input);
}

async function main(): Promise<void> {
  // s01 formatReadDuration
  {
    const values: number[] = [
      0, 1, 999, 1000, 59000, 60000, 61000, 3599000, 3600000, 3661000,
      86399000, 86400000, 90000000, 90061000, 9 * 86400000 + 5 * 3600000 + 7 * 60000 + 11000,
      -1, -90061000, -86400000, 1700000000000, 10000000000,
    ];
    for (let i = 0; i < values.length; i++) {
      rec('s01_format_read_duration', label(i) + '=' + show(RRT.formatReadDuration(values[i])));
    }
  }
  // s02 toTimeAgo past
  {
    const now = Date.now();
    const deltas: number[] = [
      5500, 45500, 59500, 60500, 90500, 119500, 120500, 359500, 3599500, 3600500,
      7200500, 86399500, 86400500, 172800500, 604799500, 604800500, 2419200500,
      2628000500, 31535999500, 31536000500, 63072000500, 100000000500,
    ];
    for (let i = 0; i < deltas.length; i++) {
      rec('s02_to_time_ago_past', label(i) + '=' + show(TIME.toTimeAgo(now - deltas[i])));
    }
  }
  // s03 toTimeAgo future
  {
    const now = Date.now();
    const deltas: number[] = [
      5500, 45500, 65500, 125500, 3665500, 86405500, 604805500, 2628005500, 31536005500,
    ];
    for (let i = 0; i < deltas.length; i++) {
      rec('s03_to_time_ago_future', label(i) + '=' + show(TIME.toTimeAgo(now + deltas[i])));
    }
  }
  // s04 Throwable.stackTraceStr
  {
    rec('s04_stack_trace_str', 'c01=' + show(TE.stackTraceStr(fakeError('MSG', 'STACK-A\n\tat f1\n'))));
    rec('s04_stack_trace_str', 'c02=' + show(TE.stackTraceStr(fakeError('LOC', ''))));
    rec('s04_stack_trace_str', 'c03=' + show(TE.stackTraceStr(fakeError('', ''))));
    rec('s04_stack_trace_str', 'c04=' + show(TE.stackTraceStr(fakeError('LOC', '   '))));
    rec('s04_stack_trace_str', 'c05=' + show(TE.stackTraceStr(fakeError('', 'X'))));
    rec('s04_stack_trace_str', 'c06=' + show(TE.stackTraceStr(fakeError('MSG', '\u6808\n'))));
  }
  // s05 Throwable.asIOException
  {
    const e1 = new Error('boom');
    const io1 = TE.asIOException(e1);
    const ioRec1: { cause?: Object } = io1;
    rec('s05_as_io_exception', 'c01=' + io1.name + '|' + show(io1.message) + '|' + String(ioRec1.cause === e1) + '|' + String(io1 !== e1));
    const e2 = new Error('');
    const io2 = TE.asIOException(e2);
    const ioRec2: { cause?: Object } = io2;
    rec('s05_as_io_exception', 'c02=' + io2.name + '|' + show(io2.message) + '|' + String(ioRec2.cause === e2) + '|' + String(io2 !== e2));
    const e3 = new Error('中文错误');
    const io3 = TE.asIOException(e3);
    const ioRec3: { cause?: Object } = io3;
    rec('s05_as_io_exception', 'c03=' + io3.name + '|' + show(io3.message) + '|' + String(ioRec3.cause === e3) + '|' + String(io3 !== e3));
    const e4 = new Error('a:b|c');
    const io4 = TE.asIOException(e4);
    const ioRec4: { cause?: Object } = io4;
    rec('s05_as_io_exception', 'c04=' + io4.name + '|' + show(io4.message) + '|' + String(ioRec4.cause === e4) + '|' + String(io4 !== e4));
  }
  // s06 Utf8BomUtils.removeUTF8BOM(String)
  {
    const texts: string[] = [
      '\uFEFFabc', '\uFEFF', '\uFEFFa', '\uFEFF\uFEFFabc', 'abc', '',
      'a\uFEFFb', '\uFEFF中文', '\uFEFF\uD83D\uDCD6', '\uFEFF\uD800', '\uD800', '\uFEFF ',
    ];
    for (let i = 0; i < texts.length; i++) {
      rec('s06_utf8_bom_string', label(i) + '=' + show(BOM.Utf8BomUtils.removeUTF8BOM(texts[i])));
    }
  }
  // s07 Utf8BomUtils.removeUTF8BOM(ByteArray) + hasBom
  {
    rec('s07_utf8_bom_bytes', bomBytesRow('c01', bin(0x61, 0x62, 0x63)));
    rec('s07_utf8_bom_bytes', bomBytesRow('c02', bin(0xEF, 0xBB, 0xBF, 0x61, 0x62, 0x63)));
    rec('s07_utf8_bom_bytes', bomBytesRow('c03', bin(0xEF, 0xBB, 0xBF)));
    rec('s07_utf8_bom_bytes', bomBytesRow('c04', bin(0xEF, 0xBB, 0xBF, 0x00)));
    rec('s07_utf8_bom_bytes', bomBytesRow('c05', bin()));
    rec('s07_utf8_bom_bytes', bomBytesRow('c06', bin(0xEF, 0xBB, 0xBF, 0xEF, 0xBB, 0xBF, 0x61)));
    rec('s07_utf8_bom_bytes', bomBytesRow('c07', bin(0x61, 0xEF, 0xBB, 0xBF)));
    rec('s07_utf8_bom_bytes', 'c08=' + String(BOM.Utf8BomUtils.hasBom(bin(0xEF, 0xBB, 0xBF, 0x61))));
    rec('s07_utf8_bom_bytes', 'c09=' + String(BOM.Utf8BomUtils.hasBom(bin(0xEF, 0xBB, 0xBF))));
    rec('s07_utf8_bom_bytes', 'c10=' + String(BOM.Utf8BomUtils.hasBom(bin(0xEF, 0xBB, 0xBF, 0x00))));
    rec('s07_utf8_bom_bytes', 'c11=' + String(BOM.Utf8BomUtils.hasBom(bin(0xEF, 0xBB))));
    rec('s07_utf8_bom_bytes', 'c12=' + String(BOM.Utf8BomUtils.hasBom(bin())));
    rec('s07_utf8_bom_bytes', 'c13=' + String(BOM.Utf8BomUtils.hasBom(bin(0x61, 0x62, 0x63))));
  }
  // s08 nameUuidFromBytes
  {
    rec('s08_name_uuid_from_bytes', 'c01=' + UUID.nameUuidFromBytes(bytes('')));
    rec('s08_name_uuid_from_bytes', 'c02=' + UUID.nameUuidFromBytes(bytes('hello')));
    rec('s08_name_uuid_from_bytes', 'c03=' + UUID.nameUuidFromBytes(bytes('abc')));
    rec('s08_name_uuid_from_bytes', 'c04=' + UUID.nameUuidFromBytes(bytes('你好')));
    rec('s08_name_uuid_from_bytes', 'c05=' + UUID.nameUuidFromBytes(bytes('provider:model:1234567890')));
    rec('s08_name_uuid_from_bytes', 'c06=' + UUID.nameUuidFromBytes(Uint8Array.from({ length: 16 }, (_v, i) => i)));
    rec('s08_name_uuid_from_bytes', 'c07=' + UUID.nameUuidFromBytes(new Uint8Array(16).fill(0xff)));
    rec('s08_name_uuid_from_bytes', 'c08=' + UUID.nameUuidFromBytes(bin(0x00)));
    rec('s08_name_uuid_from_bytes', 'c09=' + UUID.nameUuidFromBytes(Uint8Array.from({ length: 64 }, (_v, i) => (i * 7) & 0xff)));
    rec('s08_name_uuid_from_bytes', 'c10=' + UUID.nameUuidFromBytes(bytes('The quick brown fox jumps over the lazy dog')));
  }
  // s09 nameUuidFromString
  {
    const texts: string[] = ['', 'abc', '中文', '\uD83D\uDCD6emoji', '\uD800', 'provider:model:1234567890'];
    for (let i = 0; i < texts.length; i++) {
      rec('s09_name_uuid_from_string', label(i) + '=' + UUID.nameUuidFromString(texts[i]));
    }
  }
  // s10 enableCustomExport
  {
    const combos: [boolean, number][] = [
      [true, 1], [true, 0], [true, 2], [false, 1], [false, 0], [true, -1],
    ];
    for (let i = 0; i < combos.length; i++) {
      SETTINGS.SettingsGateways.bookExport.currentSettings = { enableCustomExport: combos[i][0], exportType: combos[i][1] };
      rec('s10_enable_custom_export', label(i) + '=' + String(CE.enableCustomExport()));
    }
  }
  // s11 verificationField
  {
    const texts: string[] = [
      '1', '1-3', '1,2', '1-3,5', '1-3,5-7,9', '01', '999999', '1-0', '1,1', '1-3,5-7,9-11,13',
      '', 'abc', '1-', '1,,', ',1', '1,', '-1', '1-2-3', '1 2', ' 1',
      '1 ', '1\n', '1\r\n', '\u0661', '\uFF11', '1--2', '+1', '1-3 ', '\n1', '1\t',
    ];
    for (let i = 0; i < texts.length; i++) {
      rec('s11_verification_field', label(i) + '=' + show(texts[i]) + '=' + String(CE.verificationField(texts[i])));
    }
  }

  const target = join(REPO, 'out', 'case', 'utils-u2-formatters-encoding', 'actual.json');
  mkdirSync(dirname(target), { recursive: true });
  writeFileSync(target, JSON.stringify(scenarios, null, 2) + '\n');
  process.stdout.write(JSON.stringify({
    ok: true,
    scenarios: scenarios.length,
    pages: scenarios.reduce((n: number, s: { scenario: string; pages: { text: string }[] }): number => n + s.pages.length, 0),
    target,
  }) + '\n');
}

await main();
