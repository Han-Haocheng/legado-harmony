// cases/lib-a1-selectitem/src/scenarios.ts —— lib 批 A1（#712）：SelectItem 纯数据类重放。
// 与 harness/Main.kt 逐场景同构；被测逻辑 = .tmp/tree 下的产品 .ets 真身（转 .ts）。
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const REPO = resolve(CASE_DIR, '../..');
const TREE = resolve(CASE_DIR, '.tmp/tree');

const mod: Record<string, any> = await import(pathToFileURL(join(TREE, 'entry/src/main/ets/lib/dialogs/SelectItem.ts')).href);
const SelectItem: any = mod.SelectItem;

type Scenario = { scenario: string; pages: { text: string }[] };
const scenarios: Scenario[] = [];

function rec(name: string, text: string): void {
  let box: Scenario | undefined = undefined;
  for (const item of scenarios) {
    if (item.scenario === name) box = item;
  }
  if (box === undefined) {
    box = { scenario: name, pages: [] };
    scenarios.push(box);
  }
  box.pages.push({ text: text });
}

function hex4(code: number): string {
  return code.toString(16).padStart(4, '0');
}

function esc(s: string): string {
  let out: string = '';
  for (let i: number = 0; i < s.length; i++) {
    const code: number = s.charCodeAt(i);
    if (code === 0x5c) out += '\\\\';
    else if (code === 0x22) out += '\\"';
    else if (code < 0x20 || code >= 0x7f) out += '\\u' + hex4(code);
    else out += s[i];
  }
  return out;
}

function show(s: string): string {
  return '[' + esc(s) + ']';
}

function fieldsOf(obj: Record<string, any>): string[] {
  return Object.keys(obj);
}

function jsonValue(v: any): string {
  if (v === null || v === undefined) return 'null';
  if (typeof v === 'string') return '"' + esc(v) + '"';
  if (typeof v === 'number' || typeof v === 'boolean') return String(v);
  return '"' + esc(String(v)) + '"';
}

function fieldNames(obj: Record<string, any>): string {
  return fieldsOf(obj).join(',');
}

function jsonShape(obj: Record<string, any>): string {
  const parts: string[] = fieldsOf(obj).map((key: string) => '"' + esc(key) + '":' + jsonValue(obj[key]));
  return '{' + parts.join(',') + '}';
}

function describe(item: any): string {
  return 'fields=' + fieldNames(item) + '|title=' + show(item.title) +
    '|value=' + jsonValue(item.value) + '|toString=' + show(item.toString()) +
    '|template=' + show(`${item}`);
}

// s01 String value：字段 / toString / 字符串模板
{
  const item: any = new SelectItem('引擎 A', 'engine-a');
  rec('s01_string_value', 'c01=' + describe(item));
  rec('s01_string_value', 'c02=json=' + jsonShape(item));
}
// s02 Int value
{
  const a: any = new SelectItem('音色 1', 42);
  rec('s02_int_value', 'c01=' + describe(a));
  rec('s02_int_value', 'c02=' + describe(new SelectItem('zero', 0)));
  rec('s02_int_value', 'c03=' + describe(new SelectItem('neg', -7)));
  rec('s02_int_value', 'c04=json=' + jsonShape(a));
}
// s03 可空 value
{
  const n: any = new SelectItem('无值', null);
  rec('s03_nullable_value', 'c01=' + describe(n));
  rec('s03_nullable_value', 'c02=json=' + jsonShape(n));
  rec('s03_nullable_value', 'c03=' + describe(new SelectItem('empty-str', '')));
}
// s04 title 边界：空串/空白/换行/制表/回车换行
{
  rec('s04_title_edges', 'c01=' + describe(new SelectItem('', 'v0')));
  rec('s04_title_edges', 'c02=' + describe(new SelectItem(' ', 'v1')));
  rec('s04_title_edges', 'c03=' + describe(new SelectItem('  padded  ', 'v2')));
  rec('s04_title_edges', 'c04=' + describe(new SelectItem('line\nbreak', 'v3')));
  rec('s04_title_edges', 'c05=' + describe(new SelectItem('tab\there', 'v4')));
  rec('s04_title_edges', 'c06=' + describe(new SelectItem('\r\n', 'v5')));
}
// s05 Unicode / 转义字符 title
{
  rec('s05_unicode_title', 'c01=' + describe(new SelectItem('中文标题', 'u1')));
  rec('s05_unicode_title', 'c02=' + describe(new SelectItem('emoji \uD83D\uDE00 title', 'u2')));
  rec('s05_unicode_title', 'c03=' + describe(new SelectItem('A\u0000B', 'u3')));
  rec('s05_unicode_title', 'c04=' + describe(new SelectItem('q"b\\s', 'u4')));
  rec('s05_unicode_title', 'c05=' + describe(new SelectItem('ascii-only', 'u5')));
}
// s06 JSON 形状（字段名 title/value 与声明序）
{
  rec('s06_json_shape', 'c01=' + jsonShape(new SelectItem('引擎 A', 'engine-a')));
  rec('s06_json_shape', 'c02=' + jsonShape(new SelectItem('音色 1', 42)));
  rec('s06_json_shape', 'c03=' + jsonShape(new SelectItem('无值', null)));
  rec('s06_json_shape', 'c04=' + jsonShape(new SelectItem('q"b\\s', 'line\nbreak')));
  rec('s06_json_shape', 'c05=' + jsonShape(new SelectItem('bool', true)));
  rec('s06_json_shape', 'c06=fields=' + fieldNames(new SelectItem('n', 'v')));
}
// s07 toString 在字符串转换中的行为
{
  const item: any = new SelectItem('标题', 'v');
  rec('s07_string_conversion', 'c01=eq=' + (item.toString() === item.title));
  rec('s07_string_conversion', 'c02=call=[' + esc(item.toString()) + ']');
  rec('s07_string_conversion', 'c03=template=[' + esc(`${item}`) + ']');
  rec('s07_string_conversion', 'c04=concat=[' + esc('prefix:' + item) + ']');
}
// s08 value 引用保持（泛型 T 原样保存，不做拷贝）
{
  const list: string[] = ['a', 'b'];
  const item: any = new SelectItem('list', list);
  rec('s08_value_identity', 'c01=identity=' + (item.value === list));
  rec('s08_value_identity', 'c02=lenBefore=' + item.value.length);
  list.push('c');
  rec('s08_value_identity', 'c03=lenAfter=' + item.value.length);
  rec('s08_value_identity', 'c04=titleAfter=[' + esc(item.toString()) + ']');
  rec('s08_value_identity', 'c05=valueLen=' + item.value.length);
}
// s09 实例独立性
{
  const a: any = new SelectItem('same', 'v');
  const b: any = new SelectItem('same', 'v');
  const c: any = new SelectItem('other', 'w');
  rec('s09_instances', 'c01=sameRef=' + (a === b));
  rec('s09_instances', 'c02=a=[' + esc(a.toString()) + ']|b=[' + esc(b.toString()) + ']|c=[' + esc(c.toString()) + ']');
  rec('s09_instances', 'c03=aTitle=[' + esc(a.title) + ']|aValue=[' + esc(a.value.toString()) + ']|cTitle=[' + esc(c.title) + ']|cValue=[' + esc(c.value.toString()) + ']');
}

const target = join(REPO, 'out', 'case', 'lib-a1-selectitem', 'actual.json');
mkdirSync(dirname(target), { recursive: true });
writeFileSync(target, JSON.stringify(scenarios, null, 2) + '\n');
process.stdout.write(JSON.stringify({
  ok: true,
  scenarios: scenarios.length,
  pages: scenarios.reduce((n: number, s: Scenario): number => n + s.pages.length, 0),
  target,
}) + '\n');
