// cases/utils-u5-json-xml-image-url/src/scenarios.ts —— stages[1]：重放（utils 批 U5 的 6 个文件）。
// 驱动逻辑与 harness/Main.kt 逐场景同构；被测逻辑只在 .tmp/tree 下的产品真身 .ts
// （prepare.mjs 从 entry/src/main/ets/** 复制并只改 import / 平台边界替换为 __stubs 同形替身）。
import { mkdirSync, writeFileSync } from 'node:fs';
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

const GS = await load(join(UTILS, 'GsonExtensions.ts'));
const JE = await load(join(UTILS, 'JsonExtensions.ts'));
const IMM = await load(join(UTILS, 'InfoMap.ts'));
const JSX = await load(join(UTILS, 'JsoupExtensions.ts'));
const IMG = await load(join(UTILS, 'ImageUtils.ts'));
const UU = await load(join(UTILS, 'UrlUtil.ts'));
const CACHE = await load(join(STUBS, '__cachemgr_stub.ts'));
const EV = await load(join(STUBS, '__source_scope_eval.ts'));
const ENT = await load(join(STUBS, '__entities_stub.ts'));
const LOG = await load(join(STUBS, '__applog_stub.ts'));

const GSON = GS.GSON;
const INITIAL_GSON = GS.INITIAL_GSON;
const GSONStrict = GS.GSONStrict;
const MapDeserializerDoubleAsIntFix = GS.MapDeserializerDoubleAsIntFix;
const StringJsonDeserializer = GS.StringJsonDeserializer;
const IntJsonDeserializer = GS.IntJsonDeserializer;
const jsonPath = JE.jsonPath;
const getString = JE.getString;
const getInt = JE.getInt;
const getFloat = JE.getFloat;
const getBoolean = JE.getBoolean;
const InfoMap = IMM.InfoMap;
const textArray = JSX.textArray;
const findNS = JSX.findNS;
const findNSPrefix = JSX.findNSPrefix;
const toElements = JSX.toElements;
const ImageUtils = IMG.ImageUtils;
const UrlUtil = UU.UrlUtil;
const registerUrlHeadProvider = UU.registerUrlHeadProvider;
const registerUrlRecordLogProvider = UU.registerUrlRecordLogProvider;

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
  return '0000'.substring(h.length) + h;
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
  return s === null || s === undefined ? '<null>' : '[' + esc(s) + ']';
}

function boolStr(b: boolean): string {
  return b ? 'true' : 'false';
}

function label(i: number): string {
  return 'c' + String(i + 1).padStart(2, '0');
}

function hexBytes(bytes: Uint8Array | number[]): string {
  let sb = '';
  for (let i = 0; i < bytes.length; i++) {
    const h = (bytes[i] & 0xff).toString(16);
    sb += '00'.substring(h.length) + h;
  }
  return sb;
}

function hexToBytes(hex: string): Uint8Array {
  const out = new Uint8Array(hex.length / 2);
  for (let i = 0; i < out.length; i++) {
    out[i] = parseInt(hex.substring(i * 2, i * 2 + 2), 16);
  }
  return out;
}

function bytesDisp(bytes: Uint8Array): string {
  return bytes.length === 0 ? '<empty>' : hexBytes(bytes);
}

function showValue(v: any): string {
  try {
    return GSON.toJson(v);
  } catch (e) {
    return 'ERR:' + String((e as Error).message);
  }
}

function showResult(r: any): string {
  if (r.isSuccess()) {
    return 'ok:' + showValue(r.getOrNull());
  }
  const msg: string = r.errorMessage();
  const tag = msg === '解析字符串为空' ? 'empty-str' : msg === '解析流为空' ? 'empty-stream' : 'other';
  return 'fail:' + tag;
}

function recResult(scenario: string, rowLabel: string, r: any): void {
  rec(scenario, rowLabel + '=' + showResult(r));
}

function floatBits(v: number): string {
  const buf = new ArrayBuffer(4);
  const dv = new DataView(buf);
  dv.setFloat32(0, v, false);
  const h = dv.getUint32(0, false).toString(16);
  return '00000000'.substring(h.length) + h;
}

class BytesInputStream {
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

function streamOf(text: string): BytesInputStream {
  return new BytesInputStream(new TextEncoder().encode(text));
}

function readAllStream(input: any): Uint8Array {
  const chunks: Uint8Array[] = [];
  let total = 0;
  const buf = new Uint8Array(4096);
  while (true) {
    const n: number = input.read(buf, 0, buf.length);
    if (n < 0) break;
    if (n === 0) continue;
    const copy = new Uint8Array(n);
    copy.set(buf.subarray(0, n));
    chunks.push(copy);
    total += n;
  }
  const out = new Uint8Array(total);
  let offset = 0;
  for (const c of chunks) {
    out.set(c, offset);
    offset += c.length;
  }
  return out;
}

function writeOut(any: any): string {
  const chunks: Uint8Array[] = [];
  const sink = {
    write(bytes: Uint8Array): void {
      chunks.push(new Uint8Array(bytes));
    },
    close(): void {
    },
  };
  GSON.writeToOutputStream(sink, any);
  let total = 0;
  for (const c of chunks) total += c.length;
  const all = new Uint8Array(total);
  let offset = 0;
  for (const c of chunks) {
    all.set(c, offset);
    offset += c.length;
  }
  return new TextDecoder('utf-8').decode(all);
}

// ---------------- GsonExtensions ----------------
{
  const fix = new MapDeserializerDoubleAsIntFix();
  const fixInputs = [
    '{"a":3.0,"b":3,"c":1.5,"d":-1.5,"e":true,"f":"s"}',
    '[1,2.5,-0.5,{"k":4.0}]',
    '"hello"',
    '3.0',
    '-1.5',
    'null',
  ];
  fixInputs.forEach((t, i) => {
    rec('s01_map_fix_read', label(i) + '=' + showValue(fix.read(JSON.parse(t))));
  });
  const deserInputs = ['{"a":1.0}', '[1]', '"x"', 'null'];
  deserInputs.forEach((t, i) => {
    let out: string;
    try {
      out = showValue(fix.deserialize(JSON.parse(t)));
    } catch (e) {
      out = 'throws';
    }
    rec('s02_map_fix_deserialize', label(i) + '=' + out);
  });
  const sd = new StringJsonDeserializer();
  const sdInputs = ['"abc"', '123', '1.5', 'true', 'null', '{"k":1}', '[1,2]'];
  sdInputs.forEach((t, i) => {
    rec('s03_string_deserializer', label(i) + '=' + show(sd.deserialize(JSON.parse(t))));
  });
  const id = new IntJsonDeserializer();
  const idInputs = ['5', '-7', '3.9', '-3.9', 'true', '"42"', 'null', '{"a":1}', '[1]'];
  idInputs.forEach((t, i) => {
    let out: string;
    try {
      const v = id.deserialize(JSON.parse(t));
      out = v === null || v === undefined ? '<null>' : String(v);
    } catch (e) {
      out = 'throws:' + String((e as Error).name);
    }
    rec('s04_int_deserializer', label(i) + '=' + out);
  });
  const objTexts: (string | null)[] = [
    '{"a":2.0,"b":2,"c":2.5,"d":"x","e":true,"g":[1,2.0],"h":{"k":3.0}}',
    '{}',
    '{bad',
    null,
    'null',
  ];
  objTexts.forEach((t, i) => {
    recResult('s05_from_json_object_map', label(i), GSON.fromJsonObject(t));
  });
  const arrInputs: (string | null)[] = [
    '[{"a":"x"},{"b":"y"},null,{"c":"z"}]',
    '[]',
    '["x","y",null]',
    '[1,',
    '{"a":1}',
    null,
  ];
  arrInputs.forEach((t, i) => {
    recResult('s06_from_json_array', label(i), GSON.fromJsonArray(t));
  });
  const streamObjInputs = ['{"a":1.0}', '{bad'];
  streamObjInputs.forEach((t, i) => {
    recResult('s07_stream_object', label(i), GSON.fromJsonObjectFromStream(streamOf(t)));
  });
  recResult('s07_stream_object', 'c03', GSON.fromJsonObjectFromStream(null));
  recResult('s08_stream_array', 'c01', GSON.fromJsonArrayFromStream(streamOf('[{"a":"x"},null]')));
  recResult('s08_stream_array', 'c02', GSON.fromJsonArrayFromStream(streamOf('{"a":1}')));
  recResult('s08_stream_array', 'c03', GSON.fromJsonArrayFromStream(null));
  const objs: any[] = [
    ['a', 'b'],
    ['a', null, 'b'],
    [],
    [{ k: 1, s: 'v' }, {}],
    { a: 'x', b: 2, c: { d: true, e: [1, 2] } },
    'hello',
    42,
  ];
  objs.forEach((v, i) => {
    rec('s09_write_to_output_stream', label(i) + '=' + esc(writeOut(v)));
  });
  const strictTexts = ['{"a":1}', '{"a":1,}', "{'a':1}", '{a:1}', '{bad'];
  strictTexts.forEach((t, i) => {
    recResult('s10_strict_gson', label(i), GSON.fromJsonObject(t));
    recResult('s10_strict_gson', label(i) + 's', GSONStrict.fromJsonObject(t));
  });
  const iv = '{"n":1.0,"d":2.5,"x":"y"}';
  recResult('s11_initial_vs_gson', 'init', INITIAL_GSON.fromJsonObject(iv));
  recResult('s11_initial_vs_gson', 'gson', GSON.fromJsonObject(iv));
}

// ---------------- JsonExtensions ----------------
{
  const jdoc = '{"name":"阅读","speed":5,"rate":1.5,"ok":true,"no":false,"nil":null,"arr":[1,2,{"k":"v"}],"nested":{"a":"b"},"strnum":"42","strbad":"abc","neg":-3.7,"obj":{"p":1}}';
  const doc = jsonPath.parse(jdoc);
  const strPaths = ['$.name', '$.speed', '$.rate', '$.ok', '$.no', '$.nil', '$.missing', '$.arr[0]', '$.nested.a', "$['name']", '$.arr', '$.nested', '$.obj'];
  strPaths.forEach((p, i) => {
    rec('s12_read_string', label(i) + ' ' + p + '=' + show(doc.readString(p)));
  });
  const boolPaths = ['$.ok', '$.no', '$.nil', '$.missing'];
  boolPaths.forEach((p, i) => {
    const v = doc.readBool(p);
    rec('s13_read_bool', label(i) + ' ' + p + '=' + (v === null || v === undefined ? '<null>' : String(v)));
  });
  const intPaths = ['$.speed', '$.rate', '$.neg', '$.strnum', '$.nil', '$.missing', "$['speed']"];
  intPaths.forEach((p, i) => {
    const v = doc.readInt(p);
    rec('s14_read_int', label(i) + ' ' + p + '=' + (v === null || v === undefined ? '<null>' : String(v)));
  });
  const badPaths = ['$.name', '$.ok', '$.strbad'];
  badPaths.forEach((p, i) => {
    let out: string;
    try {
      const v = doc.readInt(p);
      out = v === null || v === undefined ? '<null>' : String(v);
    } catch (e) {
      out = 'throws';
    }
    rec('s15_read_int_bad', label(i) + ' ' + p + '=' + out);
  });
  const longPaths = ['$.speed', '$.rate', '$.neg', '$.strnum', '$.missing'];
  longPaths.forEach((p, i) => {
    const v = doc.readLong(p);
    rec('s16_read_long', label(i) + ' ' + p + '=' + (v === null || v === undefined ? '<null>' : String(v)));
  });
  const parseTexts = ['{"a":1,"b":[2,3]}', '[1,2]', '{bad', ''];
  parseTexts.forEach((t, i) => {
    let out: string;
    try {
      const d = jsonPath.parse(t);
      out = 'ok:' + esc(d.jsonString());
    } catch (e) {
      out = 'throws';
    }
    rec('s17_parse_and_json_string', label(i) + '=' + out);
  });
  rec('s17_parse_and_json_string', 'c05=' + show(doc.readString('$.a..b')));
  const joText = '{"name":"n","num":5,"rate":1.5,"bool":true,"nil":null,"obj":{"k":1},"strnum":"42","str":"true","pi":3.14159,"big":16777217}';
  const jo = JSON.parse(joText);
  rec('s19_jsonobject_get_string', 'name=' + show(getString(jo, 'name')));
  rec('s19_jsonobject_get_string', 'num=' + show(getString(jo, 'num')));
  rec('s19_jsonobject_get_string', 'rate=' + show(getString(jo, 'rate')));
  rec('s19_jsonobject_get_string', 'bool=' + show(getString(jo, 'bool')));
  rec('s19_jsonobject_get_string', 'nil=' + show(getString(jo, 'nil')));
  rec('s19_jsonobject_get_string', 'missing=' + show(getString(jo, 'missing')));
  rec('s19_jsonobject_get_string', 'obj=' + show(getString(jo, 'obj')));
  rec('s19_jsonobject_get_string', 'missingDef=' + show(getString(jo, 'missing', 'def')));
  rec('s19_jsonobject_get_string', 'boolDef=' + show(getString(jo, 'bool', 'def')));
  rec('s19_jsonobject_get_string', 'numDef=' + show(getString(jo, 'num', 'def')));
  rec('s20_jsonobject_get_int', 'num=' + getInt(jo, 'num'));
  rec('s20_jsonobject_get_int', 'rate=' + getInt(jo, 'rate'));
  rec('s20_jsonobject_get_int', 'num9=' + getInt(jo, 'num', 9));
  rec('s20_jsonobject_get_int', 'strnum=' + getInt(jo, 'strnum'));
  rec('s20_jsonobject_get_int', 'missing9=' + getInt(jo, 'missing', 9));
  rec('s20_jsonobject_get_int', 'bool7=' + getInt(jo, 'bool', 7));
  rec('s20_jsonobject_get_int', 'nil3=' + getInt(jo, 'nil', 3));
  rec('s21_jsonobject_get_float', 'num=' + floatBits(getFloat(jo, 'num')));
  rec('s21_jsonobject_get_float', 'rate=' + floatBits(getFloat(jo, 'rate')));
  rec('s21_jsonobject_get_float', 'pi=' + floatBits(getFloat(jo, 'pi')));
  rec('s21_jsonobject_get_float', 'big=' + floatBits(getFloat(jo, 'big')));
  rec('s21_jsonobject_get_float', 'missing=' + floatBits(getFloat(jo, 'missing')));
  rec('s21_jsonobject_get_float', 'missingDef=' + floatBits(getFloat(jo, 'missing', 2.5)));
  rec('s21_jsonobject_get_float', 'strnum=' + floatBits(getFloat(jo, 'strnum')));
  rec('s22_jsonobject_get_boolean', 'bool=' + boolStr(getBoolean(jo, 'bool')));
  rec('s22_jsonobject_get_boolean', 'num=' + boolStr(getBoolean(jo, 'num')));
  rec('s22_jsonobject_get_boolean', 'missing=' + boolStr(getBoolean(jo, 'missing')));
  rec('s22_jsonobject_get_boolean', 'missingTrue=' + boolStr(getBoolean(jo, 'missing', true)));
  rec('s22_jsonobject_get_boolean', 'nilTrue=' + boolStr(getBoolean(jo, 'nil', true)));
  rec('s22_jsonobject_get_boolean', 'str=' + boolStr(getBoolean(jo, 'str')));
}
// ---------------- InfoMap ----------------
{
  CACHE.cacheStore.clear();
  CACHE.cacheLog.length = 0;
  CACHE.cacheStore.set('infoMap_https://a', '{"k":"v","n":1,"b":true,"o":{"x":"y"},"arr":[1,2]}');
  const im1 = new InfoMap('https://a');
  rec('s23_infomap_load', 'a size=' + im1.size() + ' needSave=' + boolStr(im1.needSave) + ' log=' + CACHE.cacheLog.join(','));
  im1.getMap().forEach((v: any, k: string) => {
    rec('s23_infomap_load', 'a entry ' + k + '=' + (v === null || v === undefined ? '<null>' : String(v)));
  });
  CACHE.cacheStore.clear();
  CACHE.cacheLog.length = 0;
  const im2 = new InfoMap('missing');
  rec('s23_infomap_load', 'missing size=' + im2.size() + ' isEmpty=' + boolStr(im2.isEmpty()) + ' log=' + CACHE.cacheLog.join(','));
  CACHE.cacheStore.clear();
  CACHE.cacheLog.length = 0;
  CACHE.cacheStore.set('infoMap_bad', '{bad');
  const im3 = new InfoMap('bad');
  rec('s23_infomap_load', 'bad size=' + im3.size() + ' isEmpty=' + boolStr(im3.isEmpty()));
  CACHE.cacheStore.clear();
  CACHE.cacheLog.length = 0;
  CACHE.cacheStore.set('infoMap_arr', '[1,2]');
  const im4 = new InfoMap('arr');
  rec('s23_infomap_load', 'arr size=' + im4.size() + ' isEmpty=' + boolStr(im4.isEmpty()));
  CACHE.cacheStore.clear();
  CACHE.cacheLog.length = 0;
  CACHE.cacheStore.set('infoMap_null', 'null');
  const im5 = new InfoMap('null');
  rec('s23_infomap_load', 'null size=' + im5.size() + ' isEmpty=' + boolStr(im5.isEmpty()));

  CACHE.cacheStore.clear();
  CACHE.cacheLog.length = 0;
  const im = new InfoMap('https://m');
  rec('s24_infomap_mutations', 'c01 isEmpty=' + boolStr(im.isEmpty()) + ' size=' + im.size());
  rec('s24_infomap_mutations', 'c02 putA=' + show(im.put('a', '1')));
  rec('s24_infomap_mutations', 'c03 putA2=' + show(im.put('a', '2')));
  rec('s24_infomap_mutations', 'c04 getA=' + show(im.get('a')) + ' getZ=' + show(im.get('z')));
  rec('s24_infomap_mutations', 'c05 hasA=' + boolStr(im.containsKey('a')) + ' hasZ=' + boolStr(im.containsKey('z')));
  rec('s24_infomap_mutations', 'c06 hasVal2=' + boolStr(im.containsValue('2')) + ' hasVal9=' + boolStr(im.containsValue('9')));
  im.putAll(new Map<string, string>([['x', '1'], ['y', '2']]));
  rec('s24_infomap_mutations', 'c07 size=' + im.size() + ' keys=' + im.keys().join(',') + ' values=' + im.values().join(','));
  rec('s24_infomap_mutations', 'c08 entries=' + im.entries().map((e: any) => e.key + '=' + e.value).join(','));
  im.set(new Map<string, string>([['m', 'z']]));
  rec('s24_infomap_mutations', 'c09 size=' + im.size() + ' m=' + show(im.get('m')) + ' a=' + show(im.get('a')));
  const srcMap = new Map<string, string>([['q', 'w']]);
  im.set(srcMap);
  srcMap.set('q', 'changed');
  rec('s24_infomap_mutations', 'c10 q=' + show(im.get('q')));
  rec('s24_infomap_mutations', 'c11 removeM=' + show(im.remove('m')) + ' removeAgain=' + show(im.remove('m')));
  im.clear();
  rec('s24_infomap_mutations', 'c12 isEmpty=' + boolStr(im.isEmpty()) + ' size=' + im.size());

  CACHE.cacheStore.clear();
  CACHE.cacheLog.length = 0;
  CACHE.cacheStore.set('infoMap_https://s', '{"a":"1","b":"two"}');
  const ims = new InfoMap('https://s');
  ims.save(30, true);
  rec('s25_infomap_save', 'c01 needSave=' + boolStr(ims.needSave));
  ims.saveNow();
  rec('s25_infomap_save', 'c02 needSave=' + boolStr(ims.needSave) + ' log=' + CACHE.cacheLog.join(' || '));
  CACHE.cacheStore.clear();
  CACHE.cacheLog.length = 0;
  const ims2 = new InfoMap('https://s2');
  ims2.put('k', 'v');
  ims2.save();
  rec('s25_infomap_save', 'c03 needSave=' + boolStr(ims2.needSave));
  ims2.saveNow();
  rec('s25_infomap_save', 'c04 needSave=' + boolStr(ims2.needSave) + ' log=' + CACHE.cacheLog.join(' || '));
  ims2.save(0, false);
  rec('s25_infomap_save', 'c05 needSave=' + boolStr(ims2.needSave));
  ims2.saveNow();
  rec('s25_infomap_save', 'c06 needSave=' + boolStr(ims2.needSave) + ' log=' + CACHE.cacheLog.join(' || '));
}

// ---------------- JsoupExtensions ----------------
{
  function arrDisp(arr: string[]): string {
    return arr.length.toString() + ':' + arr.map((s) => show(s)).join(',');
  }
  function dn(type: string, name: string, data = '', attribs: Record<string, string> = {}): any {
    return { type, name, data, attribs, children: [], parent: null, xmlMode: undefined };
  }
  function txt(s: string): any {
    return dn('text', '#text', s);
  }
  function cd(s: string): any {
    return dn('cdata', '#cdata', s);
  }
  function attach(parent: any, child: any): any {
    child.parent = parent;
    parent.children.push(child);
    return parent;
  }
  function en(name: string, children: any[] = [], attribs: Record<string, string> = {}): any {
    const e = dn('tag', name, '', attribs);
    for (const c of children) attach(e, c);
    return e;
  }
  function rt(xmlMode: boolean, children: any[]): any {
    const r = dn('root', '#root');
    r.xmlMode = xmlMode;
    for (const c of children) attach(r, c);
    return r;
  }

  const span = en('span', [txt(' c ')]);
  const pNode = en('p', [txt(' e '), en('b', [txt('f')]), txt(' g ')]);
  const divNode = en('div', [txt('  a   b  '), span, txt('  '), en('br'), en('br'), txt('d'), pNode]);
  const root26 = rt(false, [divNode, txt('h')]);
  rec('s26_textarray_html', 'doc=' + arrDisp(textArray(root26)));
  rec('s26_textarray_html', 'div=' + arrDisp(textArray(divNode)));

  const xb = en('b', [txt('world')]);
  const xbr = en('br');
  const xdiv = en('div', [txt('block')]);
  const xp = en('p', [txt('para '), en('i', [txt('it')]), txt(' end')]);
  const xroot = rt(true, [txt('Hello '), xb, xbr, txt('line2'), xdiv, xp]);
  rec('s27_textarray_xml', 'doc=' + arrDisp(textArray(xroot)));

  const hpre = en('pre', [txt(' a  b ')]);
  const hta = en('textarea', [txt(' x ')]);
  const hti = en('title', [txt(' t ')]);
  const hroot = rt(false, [hpre, hta, hti]);
  rec('s28_preserve_whitespace', 'html=' + arrDisp(textArray(hroot)));
  const xpre = en('pre', [txt(' a  b ')]);
  const xcd = cd(' c  d ');
  const xp2 = en('p', [txt(' e '), cd(' f '), txt(' g')]);
  const xroot2 = rt(true, [xpre, xcd, xp2]);
  rec('s28_preserve_whitespace', 'xml=' + arrDisp(textArray(xroot2)));

  const dresp = en('d:response', [en('d:href', [txt('/a')])]);
  const xresp = en('x:response', [txt('other')]);
  const bother = en('d:other', [], { 'xmlns:y': 'DAV:' });
  const plain = en('response', [], { 'xmlns': 'DAV:' });
  const nsroot = en('d:multistatus', [dresp, xresp, bother, plain]);
  rec('s29_find_ns', 'd=' + findNS(nsroot, 'response', new Set<string>(['d'])).map((n: any) => n.name).join(','));
  rec('s29_find_ns', 'dx=' + findNS(nsroot, 'response', new Set<string>(['d', 'x'])).map((n: any) => n.name).join(','));
  rec('s29_find_ns', 'DAV=' + String(findNS(nsroot, 'response', new Set<string>(['DAV'])).length));
  rec('s29_find_ns', 'href=' + findNS(nsroot, 'href', new Set<string>(['d'])).map((n: any) => n.name).join(','));
  rec('s29_find_ns', 'self=' + findNS(dresp, 'response', new Set<string>(['d'])).map((n: any) => n.name).join(','));
  rec('s29_find_ns', 'none=' + String(findNS(nsroot, 'missing', new Set<string>(['d'])).length));
  const nstree = en('d:multistatus',
    [en('d:response'), en('child', [], { 'xmlns:y': 'DAV:', 'xmlns:z': 'urn:q' }), en('root2', [], { 'xmlns': 'DAV:' })],
    { 'xmlns:d': 'DAV:', 'xmlns:x': 'urn:x' });
  rec('s29_find_ns_prefix', 'dav=' + Array.from(findNSPrefix(nstree, 'DAV:')).sort().join(','));
  rec('s29_find_ns_prefix', 'urnx=' + Array.from(findNSPrefix(nstree, 'urn:x')).sort().join(','));
  rec('s29_find_ns_prefix', 'urnnone=' + Array.from(findNSPrefix(nstree, 'urn:none')).sort().join(','));
  const bugtree = en('root3', [], { 'xmlns:d': 'DAV:', 'id': 'DAV:' });
  let bugOut: string;
  try {
    bugOut = Array.from(findNSPrefix(bugtree, 'DAV:')).sort().join(',');
  } catch (e) {
    bugOut = 'throws';
  }
  rec('s29_find_ns_prefix', 'bug=' + bugOut);

  const listEls = [en('a'), en('b')];
  const els = toElements(listEls);
  rec('s30_to_elements', 'c01 size=' + els.length + ' tags=' + els.map((e: any) => e.name).join(',') + ' sameFirst=' + boolStr(els[0] === listEls[0]));
}

// ---------------- ImageUtils ----------------
{
  const bsrc: any = new ENT.BookSource();
  bsrc.bookSourceUrl = 'https://src';
  bsrc.bookSourceName = 'srcname';
  bsrc.coverDecodeJs = 'hex:6869';
  bsrc.ruleContent = { imageDecode: 'hex:000102ff' };
  const rss: any = new ENT.RssSource();
  rss.sourceUrl = 'https://rss';
  rss.sourceName = 'rssname';
  rss.coverDecodeJs = 'hex:aa';
  const bookObj: any = new ENT.Book('b1');

  function bindingsRow(): string {
    const c = EV.evalCalls[EV.evalCalls.length - 1];
    if (c === undefined) return 'nobind';
    const extra = c.extraJson ? JSON.parse(c.extraJson) : {};
    const keys: string[] = [];
    for (const k of ['book', 'result', 'src']) {
      if (Object.prototype.hasOwnProperty.call(extra, k)) keys.push(k);
    }
    keys.sort();
    const src = typeof extra.src === 'string' ? extra.src : null;
    const resultHex = Array.isArray(extra.result) ? hexBytes(extra.result) : 'none';
    let bookName: string | null = null;
    if (extra.book !== null && extra.book !== undefined && typeof extra.book === 'object') {
      bookName = typeof extra.book.name === 'string' ? extra.book.name : null;
    }
    return 'keys=' + keys.join(',') + ' src=' + show(src) + ' result=' + resultHex + ' book=' + show(bookName);
  }

  function decodeBytesRow(bytes: number[], isCover: boolean, source: any, book: any, src: string): string {
    EV.evalCalls.length = 0;
    LOG.appLogs.length = 0;
    const out = ImageUtils.decodeBytes(src, new Uint8Array(bytes), isCover, source, book);
    const outDisp = out === null || out === undefined ? '<null>' : bytesDisp(out);
    return 'out=' + outDisp + ' calls=' + EV.evalCalls.length + ' logs=' + LOG.appLogs.length + ' ' + bindingsRow();
  }

  const b1: number[] = [1, 2];
  rec('s31_decode_bytes', 'c01 ' + decodeBytesRow(b1, true, bsrc, bookObj, 'cover.jpg'));
  rec('s31_decode_bytes', 'c02 ' + decodeBytesRow(b1, false, bsrc, null, 'body.jpg'));
  rec('s31_decode_bytes', 'c03 ' + decodeBytesRow(b1, false, rss, null, 'rss.jpg'));
  rec('s31_decode_bytes', 'c04 ' + decodeBytesRow(b1, true, rss, null, 'rss-cover.jpg'));
  const bsBlank: any = new ENT.BookSource();
  bsBlank.bookSourceUrl = 'https://blank';
  bsBlank.bookSourceName = 'blank';
  rec('s31_decode_bytes', 'c05 ' + decodeBytesRow(b1, true, bsBlank, null, 'a.jpg'));
  bsrc.coverDecodeJs = '';
  rec('s31_decode_bytes', 'c06 ' + decodeBytesRow(b1, true, bsrc, null, 'a.jpg'));
  bsrc.coverDecodeJs = 'hex:6869';
  rec('s31_decode_bytes', 'c07 ' + decodeBytesRow(b1, true, null, null, 'a.jpg'));
  bsrc.coverDecodeJs = 'echo-result';
  rec('s31_decode_bytes', 'c08 ' + decodeBytesRow([1, 2], true, bsrc, bookObj, 'e.jpg'));
  bsrc.coverDecodeJs = 'reverse-result';
  rec('s31_decode_bytes', 'c09 ' + decodeBytesRow([1, 2, 3], true, bsrc, null, 'r.jpg'));
  bsrc.coverDecodeJs = 'throw';
  rec('s31_decode_bytes', 'c10 ' + decodeBytesRow(b1, true, bsrc, null, 't.jpg'));
  bsrc.coverDecodeJs = 'return-null';
  rec('s31_decode_bytes', 'c11 ' + decodeBytesRow(b1, true, bsrc, null, 'n.jpg'));
  bsrc.coverDecodeJs = 'return-string';
  rec('s31_decode_bytes', 'c12 ' + decodeBytesRow(b1, true, bsrc, null, 's.jpg'));
  bsrc.coverDecodeJs = 'hex:';
  rec('s31_decode_bytes', 'c13 ' + decodeBytesRow(b1, true, bsrc, null, 'empty.jpg'));
  bsrc.coverDecodeJs = 'hex:6869';

  function streamRow(inputBytes: number[], isCover: boolean, source: any, book: any, src: string): string {
    EV.evalCalls.length = 0;
    LOG.appLogs.length = 0;
    const input = new BytesInputStream(new Uint8Array(inputBytes));
    const out = ImageUtils.decodeStream(src, input, isCover, source, book);
    let outHex: string;
    if (out === null || out === undefined) {
      outHex = '<null>';
    } else {
      const h = hexBytes(readAllStream(out));
      outHex = h.length === 0 ? '<empty>' : h;
    }
    return 'out=' + outHex + ' same=' + boolStr(out === input) + ' calls=' + EV.evalCalls.length + ' logs=' + LOG.appLogs.length + ' ' + bindingsRow();
  }

  rec('s32_decode_stream', 'c01 ' + streamRow([1, 2], true, bsrc, bookObj, 'stream.jpg'));
  rec('s32_decode_stream', 'c02 ' + streamRow([1, 2], true, bsBlank, null, 's2.jpg'));
  rec('s32_decode_stream', 'c03 ' + streamRow([1, 2], true, null, null, 's3.jpg'));
  bsrc.coverDecodeJs = 'hex:';
  rec('s32_decode_stream', 'c04 ' + streamRow([1, 2], true, bsrc, null, 's4.jpg'));
  bsrc.coverDecodeJs = 'throw';
  rec('s32_decode_stream', 'c05 ' + streamRow([1, 2], true, bsrc, null, 's5.jpg'));
  bsrc.coverDecodeJs = 'hex:6869';
  rec('s32_decode_stream', 'c06 ' + streamRow([1, 2], true, bsrc, null, 's6.jpg'));
  rec('s32_decode_stream', 'c07 ' + streamRow([1, 2], false, bsrc, null, 's7.jpg'));
  rec('s32_decode_stream', 'c08 ' + streamRow([1, 2], true, rss, null, 's8.jpg'));

  const bsSkip: any = new ENT.BookSource();
  rec('s33_skip_decode', 'c01=' + boolStr(ImageUtils.skipDecode(bsSkip, true)));
  rec('s33_skip_decode', 'c02=' + boolStr(ImageUtils.skipDecode(bsSkip, false)));
  bsSkip.coverDecodeJs = '';
  rec('s33_skip_decode', 'c03=' + boolStr(ImageUtils.skipDecode(bsSkip, true)));
  bsSkip.coverDecodeJs = 'x';
  rec('s33_skip_decode', 'c04=' + boolStr(ImageUtils.skipDecode(bsSkip, true)));
  rec('s33_skip_decode', 'c05=' + boolStr(ImageUtils.skipDecode(bsSkip, false)));
  bsSkip.ruleContent = { imageDecode: '   ' };
  rec('s33_skip_decode', 'c06=' + boolStr(ImageUtils.skipDecode(bsSkip, false)));
  bsSkip.ruleContent = { imageDecode: 'y' };
  rec('s33_skip_decode', 'c07=' + boolStr(ImageUtils.skipDecode(bsSkip, false)));
  const rsSkip: any = new ENT.RssSource();
  rsSkip.coverDecodeJs = 'z';
  rec('s33_skip_decode', 'c08=' + boolStr(ImageUtils.skipDecode(rsSkip, true)));
  rsSkip.coverDecodeJs = null;
  rec('s33_skip_decode', 'c09=' + boolStr(ImageUtils.skipDecode(rsSkip, true)));
  rec('s33_skip_decode', 'c10=' + boolStr(ImageUtils.skipDecode(null, true)));
}
// ---------------- UrlUtil ----------------
{
  const responses = new Map<string, Map<string, string>>();
  const reqLog: string[] = [];
  let recordLogFlag = false;
  registerUrlRecordLogProvider(() => recordLogFlag);
  registerUrlHeadProvider({
    head(url: string, requestHeaders: Map<string, string> | null): Map<string, string> | null {
      if (requestHeaders !== null && requestHeaders !== undefined) {
        requestHeaders.forEach((v: string, k: string) => {
          reqLog.push(k + '=' + v);
        });
      }
      const m = responses.get(url);
      return m === undefined ? new Map<string, string>() : m;
    },
  });
  function registerMock(url: string, pairs: [string, string][]): void {
    const m = new Map<string, string>();
    for (const [k, v] of pairs) m.set(k, v);
    responses.set(url, m);
  }
  function suffixRow(s: string, d: string | null): string {
    LOG.appLogs.length = 0;
    const out = UrlUtil.getSuffix(s, d);
    return show(out) + ' logs=' + LOG.appLogs.length;
  }
  function fnRowMaybe(url: string, headers: Map<string, string> | null, recordLog: boolean): string {
    recordLogFlag = recordLog;
    reqLog.length = 0;
    LOG.appLogs.length = 0;
    const out = UrlUtil.getFileName(url, headers);
    return show(out) + ' logs=' + LOG.appLogs.length + ' req=' + reqLog.slice().sort().join(',');
  }

  const rrcInputs = ['a b', 'a/b?c=d&e#f', '%20+(),:;<>@\\|', '中文 名.json', '', 'abcXYZ012'];
  rrcInputs.forEach((t, i) => {
    rec('s34_replace_reserved_char', label(i) + ' in=' + show(t) + ' out=' + show(UrlUtil.replaceReservedChar(t)));
  });
  const suffixInputs: [string, string | null][] = [
    ['http://a.com/file.txt', null],
    ['http://a.com/file.TXT', null],
    ['http://a.com/download.php', null],
    ['http://a.com/path/noext', null],
    ['http://a.com/path/noext', ''],
    ['http://a.com/path/noext', 'bin'],
    ['http://a/b.txt?x=1', null],
    ['http://a/b.txt#frag', null],
    ['http://a/b.txt,{"k":1}', null],
    ['http://a/archive.tar.gz', null],
    ['http://a/file.', null],
    ['http://a/file.a-b', null],
    ['http://a/file.pdf?x=1#y', null],
    ['no slash.txt', null],
    ['http://a/123', null],
    ['http://a/file.toolongext', null],
    ['http://a/.hidden', null],
    ['http://a/name.abcde', null],
  ];
  suffixInputs.forEach((pair, i) => {
    const s = pair[0];
    const d = pair[1];
    rec('s35_get_suffix', label(i) + ' d=' + show(d) + ' ' + suffixRow(s, d));
  });
  const pathInputs = [
    'http://a.com/file.txt',
    'http://a.com/dir/sub/file.txt',
    'http://a.com/file.TXT',
    'http://a.com/file.txt?x=1',
    'http://a.com/file.txt#f',
    'http://a.com/%E4%B8%AD.txt',
    'ftp://host/file.pdf',
    'not a url',
  ];
  pathInputs.forEach((u, i) => {
    rec('s36_get_filename_path', label(i) + ' ' + fnRowMaybe(u, null, false));
  });

  registerMock('http://u5.test/download.php', [['Content-Disposition', 'attachment; filename="book.txt"']]);
  registerMock('http://u5.test/plain.php', [['Content-Disposition', 'attachment; filename=plain.epub']]);
  registerMock('http://u5.test/star.php', [['Content-Disposition', "attachment; filename*=UTF-8''%E4%B8%AD%E6%96%87.txt"]]);
  registerMock('http://u5.test/both.php', [['Content-Disposition', "attachment; filename=\"fallback.epub\"; filename*=UTF-8''%E4%B8%AD.epub"]]);
  registerMock('http://u5.test/nofn.php', [['Content-Disposition', 'attachment; size=12']]);
  registerMock('http://u5.test/emptycd.php', [['Content-Disposition', '']]);
  registerMock('http://u5.test/badstar.php', [['Content-Disposition', "attachment; filename*=UTF-8'badtxt"]]);
  registerMock('http://u5.test/spaced.php', [['Content-Disposition', 'attachment; filename = "x.txt" ']]);
  registerMock('http://u5.test/loc.php', [['Location', 'http://u5.test/real/file.pdf']]);
  registerMock('http://u5.test/locenc.php', [['Location', 'http://u5.test/real/%E4%B8%AD%E6%96%87.pdf']]);
  registerMock('http://u5.test/locbad.php', [['Location', 'http://u5.test/real/page.php']]);
  registerMock('http://u5.test/both2.php', [['Content-Disposition', 'attachment; filename="raw.txt"'], ['Location', 'http://u5.test/loc.php']]);
  registerMock('http://u5.test/noheaders.php', []);
  const headInputs = [
    'http://u5.test/download.php',
    'http://u5.test/plain.php',
    'http://u5.test/star.php',
    'http://u5.test/both.php',
    'http://u5.test/nofn.php',
    'http://u5.test/emptycd.php',
    'http://u5.test/badstar.php',
    'http://u5.test/spaced.php',
    'http://u5.test/loc.php',
    'http://u5.test/locenc.php',
    'http://u5.test/locbad.php',
    'http://u5.test/both2.php',
    'http://u5.test/noheaders.php',
  ];
  headInputs.forEach((u, i) => {
    rec('s37_get_filename_head', label(i) + ' ' + fnRowMaybe(u, null, false));
  });
  rec('s37_get_filename_head', 'hdr=' + fnRowMaybe('http://u5.test/download.php', new Map<string, string>([['X-Test', 'abc'], ['User-Agent', 'ua']]), false));
  rec('s37_get_filename_head', 'logon=' + fnRowMaybe('http://u5.test/download.php', null, true));

  function auRow(u: string, h: Map<string, string> | null): string {
    LOG.appLogs.length = 0;
    reqLog.length = 0;
    const out = UrlUtil.getFileNameFromAnalyzeUrl({ url: u, headerMap: h });
    return show(out) + ' logs=' + LOG.appLogs.length + ' req=' + reqLog.slice().sort().join(',');
  }
  rec('s38_get_filename_analyze_url', 'c01=' + auRow('http://a.com/x.epub', new Map<string, string>([['K', 'V']])));
  rec('s38_get_filename_analyze_url', 'c02=' + auRow('http://u5.test/download.php', new Map<string, string>([['X-A', '1']])));
}

const target = join(REPO, 'out', 'case', 'utils-u5-json-xml-image-url', 'actual.json');
mkdirSync(dirname(target), { recursive: true });
writeFileSync(target, JSON.stringify(scenarios, null, 2) + '\n');
process.stdout.write(JSON.stringify({
  ok: true,
  scenarios: scenarios.length,
  pages: scenarios.reduce((n: number, s: { scenario: string; pages: { text: string }[] }): number => n + s.pages.length, 0),
  target,
}) + '\n');
