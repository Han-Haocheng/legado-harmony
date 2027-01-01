// cases/utils-u1-pure-extensions/src/scenarios.ts —— stages[1]：11 场景重放（utils 批 U1 的 5 个纯函数文件）。
// 驱动逻辑与 cases/utils-u1-pure-extensions/harness/Main.kt 逐场景同构；
// 被测逻辑只在 .tmp/tree 下的产品真身 .ts（prepare.mjs 从 entry/src/main/ets/** 复制并只改 import 后缀）。
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const REPO = resolve(CASE_DIR, '../..');
const TREE = resolve(CASE_DIR, '.tmp/tree');
const UTILS = join(TREE, 'entry/src/main/ets/utils');

async function load(abs: string) {
  return import(pathToFileURL(abs).href);
}

const BOOK = await load(join(UTILS, 'BookChapterExtensions.ts'));
const BYTE = await load(join(UTILS, 'ByteArrayExtensions.ts'));
const COLL = await load(join(UTILS, 'CollectionExtensions.ts'));
const MAP = await load(join(UTILS, 'MapExtensions.ts'));
const SVG = await load(join(UTILS, 'SvgBitmapSizePolicy.ts'));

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
  return "0".repeat(4 - h.length) + h;
}

function esc(s: string): string {
  let out = "";
  for (let i = 0; i < s.length; i++) {
    const code = s.charCodeAt(i);
    if (code === 0x5c) out += "\\\\";
    else if (code === 0x22) out += "\\\"";
    else if (code < 0x20 || code >= 0x7f) out += "\\u" + hex4(code);
    else out += s.charAt(i);
  }
  return out;
}

function show(s: string | null): string {
  return s === null ? "<null>" : "[" + esc(s) + "]";
}

function attempt(fn: () => string): string {
  try {
    return fn();
  } catch (e) {
    if (e instanceof Error) return "err=" + e.name + ":" + e.message;
    return "err=" + String(e);
  }
}

const FLOAT_VIEW = new Float32Array(1);
const BITS_VIEW = new Uint32Array(FLOAT_VIEW.buffer);

function hex8(bits: number): string {
  const h = bits.toString(16);
  return "0".repeat(8 - h.length) + h;
}

function fbits(value: number): string {
  FLOAT_VIEW[0] = value;
  return hex8(BITS_VIEW[0]);
}

function floatFromBits(bits: number): number {
  BITS_VIEW[0] = bits;
  return FLOAT_VIEW[0];
}

function bytes(s: string): Uint8Array {
  return new TextEncoder().encode(s);
}

function keysOf<V>(map: Map<string, V>): string {
  if (map.size === 0) return "<empty>";
  const entries = Array.from(map.entries()).sort((a, b) => (a[0] < b[0] ? -1 : a[0] > b[0] ? 1 : 0));
  return entries.map((e) => e[0] + "=" + String(e[1])).join(",");
}

function sumBits(values: number[]): string {
  return "in=" + values.map((v: number): string => fbits(v)).join(",") + " bits=" + fbits(COLL.fastSum(values));
}

function compareNumbers(a: number, b: number): number {
  if (a < b) return -1;
  if (a > b) return 1;
  return 0;
}

function compareStrings(a: string, b: string): number {
  if (a < b) return -1;
  if (a > b) return 1;
  return 0;
}

function fit(w: number, h: number, mw: number | null, mh: number | null): string {
  const r = SVG.SvgBitmapSizePolicy.fitWithin(w, h, mw, mh);
  return r === null ? "null" : r.width + "x" + r.height;
}

async function main(): Promise<void> {
  // s01 BookChapter.internString
  {
    const c1 = { title: "第1章 开始", bookUrl: "https://example.com/book/1" };
    BOOK.internString(c1);
    rec("s01_book_chapter_intern", "c01=" + show(c1.title) + "|" + show(c1.bookUrl));
    const c2 = { title: "abc", bookUrl: "abc" };
    BOOK.internString(c2);
    rec("s01_book_chapter_intern", "c02=" + show(c2.title) + "|" + show(c2.bookUrl));
    const c3 = { title: "", bookUrl: "" };
    BOOK.internString(c3);
    rec("s01_book_chapter_intern", "c03=" + show(c3.title) + "|" + show(c3.bookUrl));
    const c4 = { title: "same-title", bookUrl: "same-title" };
    BOOK.internString(c4);
    BOOK.internString(c4);
    rec("s01_book_chapter_intern", "c04=" + show(c4.title) + "|" + show(c4.bookUrl));
    const c5 = { title: "A📖B", bookUrl: "u" };
    BOOK.internString(c5);
    rec("s01_book_chapter_intern", "c05=" + show(c5.title) + "|" + show(c5.bookUrl));
    const c6 = { title: "  padded title  ", bookUrl: "https://e.com/p?q=1#frag" };
    BOOK.internString(c6);
    rec("s01_book_chapter_intern", "c06=" + show(c6.title) + "|" + show(c6.bookUrl));
  }
  // s02 ByteArray.indexOf 基础
  {
    const d = bytes("hello world");
    rec("s02_byte_array_index_of", "c01=" + BYTE.indexOf(d, bytes("world")));
    rec("s02_byte_array_index_of", "c02=" + BYTE.indexOf(d, bytes("o")));
    rec("s02_byte_array_index_of", "c03=" + BYTE.indexOf(d, bytes("xyz")));
    rec("s02_byte_array_index_of", "c04=" + BYTE.indexOf(d, bytes("hello")));
    rec("s02_byte_array_index_of", "c05=" + BYTE.indexOf(d, bytes("world!")));
    rec("s02_byte_array_index_of", "c06=" + BYTE.indexOf(bytes(""), bytes("a")));
    rec("s02_byte_array_index_of", "c07=" + BYTE.indexOf(d, bytes(""), 5, 5));
    rec("s02_byte_array_index_of", "c08=" + BYTE.indexOf(bytes("aaaaa"), bytes("aa")));
    rec("s02_byte_array_index_of", "c09=" + BYTE.indexOf(bytes("aaaaa"), bytes("aaaaaa")));
    rec("s02_byte_array_index_of", "c10=" + BYTE.indexOf(bytes("abababc"), bytes("ababc")));
    rec("s02_byte_array_index_of", "c11=" + BYTE.indexOf(bytes("aabaaab"), bytes("aaab")));
    rec("s02_byte_array_index_of", "c12=" + BYTE.indexOf(bytes("ABCABCABD"), bytes("ABCABD")));
    rec("s02_byte_array_index_of", "c13=" + BYTE.indexOf(bytes("mississippi"), bytes("issi")));
    rec("s02_byte_array_index_of", "c14=" + BYTE.indexOf(bytes("mississippi"), bytes("issip")));
    const raw = new Uint8Array([0, 1, 2, 0, 1, 2]);
    rec("s02_byte_array_index_of", "c15=" + BYTE.indexOf(raw, new Uint8Array([0, 1, 2])));
    rec("s02_byte_array_index_of", "c16=" + BYTE.indexOf(raw, new Uint8Array([0, 1, 2]), 1));
  }
  // s03 ByteArray.indexOf start/stop 窗口
  {
    const d = bytes("hello world");
    rec("s03_byte_array_index_of_windows", "c01=" + BYTE.indexOf(d, bytes("o")));
    rec("s03_byte_array_index_of_windows", "c02=" + BYTE.indexOf(d, bytes("o"), 5));
    rec("s03_byte_array_index_of_windows", "c03=" + BYTE.indexOf(d, bytes("o"), 8));
    rec("s03_byte_array_index_of_windows", "c04=" + BYTE.indexOf(d, bytes("o"), 12));
    rec("s03_byte_array_index_of_windows", "c05=" + BYTE.indexOf(d, bytes("o"), 0, 4));
    rec("s03_byte_array_index_of_windows", "c06=" + BYTE.indexOf(d, bytes("o"), 0, 5));
    const h = bytes("hello");
    rec("s03_byte_array_index_of_windows", "c07=" + BYTE.indexOf(h, bytes("l"), 0, 3));
    rec("s03_byte_array_index_of_windows", "c08=" + BYTE.indexOf(h, bytes("l"), 0, 2));
    rec("s03_byte_array_index_of_windows", "c09=" + BYTE.indexOf(h, bytes("ll"), 1, 4));
    rec("s03_byte_array_index_of_windows", "c10=" + BYTE.indexOf(h, bytes("ll"), 2, 4));
    const a = bytes("abcabc");
    rec("s03_byte_array_index_of_windows", "c11=" + BYTE.indexOf(a, bytes("cab"), 2));
    rec("s03_byte_array_index_of_windows", "c12=" + BYTE.indexOf(a, bytes("cab"), 3));
    rec("s03_byte_array_index_of_windows", "c13=" + BYTE.indexOf(a, bytes("abc"), 0, 3));
    rec("s03_byte_array_index_of_windows", "c14=" + BYTE.indexOf(a, bytes("abc"), 1));
    rec("s03_byte_array_index_of_windows", "c15=" + BYTE.indexOf(a, bytes("abc"), 10, 5));
    rec("s03_byte_array_index_of_windows", "c16=" + BYTE.indexOf(a, bytes("abc"), 2, 2));
    rec("s03_byte_array_index_of_windows", "c17=" + BYTE.indexOf(a, bytes("abc"), 0, 0));
    rec("s03_byte_array_index_of_windows", "c18=" + BYTE.indexOf(a, bytes("c"), 1, 5));
    rec("s03_byte_array_index_of_windows", "c19=" + BYTE.indexOf(a, bytes("c"), 0, 2));
    rec("s03_byte_array_index_of_windows", "c20=" + BYTE.indexOf(a, bytes("bc"), 2, 5));
    rec("s03_byte_array_index_of_windows", "c21=" + BYTE.indexOf(a, bytes("bc"), 1, 6));
  }
  // s04 CollectionExtensions.fastSum（Float32 位模式）
  {
    rec("s04_collection_fast_sum", "c01 " + sumBits([]));
    rec("s04_collection_fast_sum", "c02 " + sumBits([1.0]));
    rec("s04_collection_fast_sum", "c03 " + sumBits([1.5, 2.25]));
    rec("s04_collection_fast_sum", "c04 " + sumBits([0.1, 0.2]));
    rec("s04_collection_fast_sum", "c05 " + sumBits([0.1, 0.2, 0.3]));
    rec("s04_collection_fast_sum", "c06 " + sumBits([1.0, 1.0e-8, -1.0]));
    const fmax = floatFromBits(0x7f7fffff);
    rec("s04_collection_fast_sum", "c07 " + sumBits([fmax, fmax]));
    rec("s04_collection_fast_sum", "c08 " + sumBits([floatFromBits(1)]));
    rec("s04_collection_fast_sum", "c09 " + sumBits([-0.0]));
    rec("s04_collection_fast_sum", "c10 " + sumBits([1.0e7, 1.0, -1.0e7]));
    rec("s04_collection_fast_sum", "c11 " + sumBits([fmax, -fmax, 1.0]));
    rec("s04_collection_fast_sum", "c12 " + sumBits([1.0e7, -1.0e7, 1.0]));
  }
  // s05 CollectionExtensions.fastBinarySearch
  {
    const ints = [1, 3, 5, 7, 9, 11];
    rec("s05_collection_binary_search", "c01=" + COLL.fastBinarySearch(ints, undefined, undefined, (v: number): number => compareNumbers(v, 1)));
    rec("s05_collection_binary_search", "c02=" + COLL.fastBinarySearch(ints, undefined, undefined, (v: number): number => compareNumbers(v, 11)));
    rec("s05_collection_binary_search", "c03=" + COLL.fastBinarySearch(ints, undefined, undefined, (v: number): number => compareNumbers(v, 7)));
    rec("s05_collection_binary_search", "c04=" + COLL.fastBinarySearch(ints, undefined, undefined, (v: number): number => compareNumbers(v, 6)));
    rec("s05_collection_binary_search", "c05=" + COLL.fastBinarySearch(ints, undefined, undefined, (v: number): number => compareNumbers(v, 0)));
    rec("s05_collection_binary_search", "c06=" + COLL.fastBinarySearch(ints, undefined, undefined, (v: number): number => compareNumbers(v, 2)));
    rec("s05_collection_binary_search", "c07=" + COLL.fastBinarySearch(ints, undefined, undefined, (v: number): number => compareNumbers(v, 12)));
    const seq = [0, 1, 2, 3, 4];
    rec("s05_collection_binary_search", "c08=" + COLL.fastBinarySearch(seq, 2, 4, (v: number): number => compareNumbers(v, 3)));
    rec("s05_collection_binary_search", "c09=" + COLL.fastBinarySearch(seq, 1, 5, (v: number): number => compareNumbers(v, 0)));
    rec("s05_collection_binary_search", "c10=" + COLL.fastBinarySearch(seq, 2, 2, (v: number): number => compareNumbers(v, 2)));
    rec("s05_collection_binary_search", "c11=" + COLL.fastBinarySearch(ints, 0, 6, (v: number): number => compareNumbers(v, 5)));
    rec("s05_collection_binary_search", "c12=" + COLL.fastBinarySearch(seq, 0, 4, (v: number): number => compareNumbers(v, 4)));
    const words = ["a", "c", "e", "g"];
    rec("s05_collection_binary_search", "c13=" + COLL.fastBinarySearch(words, undefined, undefined, (v: string): number => compareStrings(v, "c")));
    rec("s05_collection_binary_search", "c14=" + COLL.fastBinarySearch(words, undefined, undefined, (v: string): number => compareStrings(v, "d")));
    rec("s05_collection_binary_search", "c15=" + COLL.fastBinarySearch(words, undefined, undefined, (v: string): number => compareStrings(v, "z")));
    const dup3 = [2, 2, 2];
    const dup4 = [2, 2, 2, 2];
    rec("s05_collection_binary_search", "c16=" + COLL.fastBinarySearch(dup3, undefined, undefined, (v: number): number => compareNumbers(v, 2)));
    rec("s05_collection_binary_search", "c17=" + COLL.fastBinarySearch(dup4, undefined, undefined, (v: number): number => compareNumbers(v, 2)));
    rec("s05_collection_binary_search", "c18=" + attempt(() => String(COLL.fastBinarySearch(ints, 2, 1, (v: number): number => compareNumbers(v, 5)))));
    const three = [1, 2, 3];
    rec("s05_collection_binary_search", "c19=" + attempt(() => String(COLL.fastBinarySearch(three, -1, 3, (v: number): number => compareNumbers(v, 2)))));
    rec("s05_collection_binary_search", "c20=" + attempt(() => String(COLL.fastBinarySearch(three, 0, 4, (v: number): number => compareNumbers(v, 2)))));
    rec("s05_collection_binary_search", "c21=" + attempt(() => String(COLL.fastBinarySearch(three, -1, -2, (v: number): number => compareNumbers(v, 2)))));
    rec("s05_collection_binary_search", "c22=" + COLL.fastBinarySearch(three, 3, 3, (v: number): number => compareNumbers(v, 2)));
  }
  // s06 CollectionExtensions.fastBinarySearchBy
  {
    const rows = [{ id: "b", score: null }, { id: "a", score: 1 }, { id: "c", score: 3 }];
    rec("s06_collection_binary_search_by", "c01=" + COLL.fastBinarySearchBy(rows, 1, undefined, undefined, (r) => r.score));
    rec("s06_collection_binary_search_by", "c02=" + COLL.fastBinarySearchBy(rows, null, undefined, undefined, (r) => r.score));
    rec("s06_collection_binary_search_by", "c03=" + COLL.fastBinarySearchBy(rows, 3, undefined, undefined, (r) => r.score));
    rec("s06_collection_binary_search_by", "c04=" + COLL.fastBinarySearchBy(rows, 2, undefined, undefined, (r) => r.score));
    rec("s06_collection_binary_search_by", "c05=" + COLL.fastBinarySearchBy(rows, 0, undefined, undefined, (r) => r.score));
    rec("s06_collection_binary_search_by", "c06=" + COLL.fastBinarySearchBy(rows, 4, undefined, undefined, (r) => r.score));
    const words = ["alpha", "beta", "gamma"];
    rec("s06_collection_binary_search_by", "c07=" + COLL.fastBinarySearchBy(words, "beta", undefined, undefined, (w) => w));
    rec("s06_collection_binary_search_by", "c08=" + COLL.fastBinarySearchBy(words, "delta", undefined, undefined, (w) => w));
    rec("s06_collection_binary_search_by", "c09=" + COLL.fastBinarySearchBy(words, "alpha", undefined, undefined, (w) => w));
    rec("s06_collection_binary_search_by", "c10=" + COLL.fastBinarySearchBy(words, "zzz", undefined, undefined, (w) => w));
    rec("s06_collection_binary_search_by", "c11=" + COLL.fastBinarySearchBy(words, null, undefined, undefined, (w) => w));
    rec("s06_collection_binary_search_by", "c12=" + attempt(() => String(COLL.fastBinarySearchBy(rows, 1, 2, 1, (r) => r.score))));
    rec("s06_collection_binary_search_by", "c13=" + COLL.fastBinarySearchBy(rows, 1, 1, 2, (r) => r.score));
    rec("s06_collection_binary_search_by", "c14=" + COLL.fastBinarySearchBy(rows, 1, 2, 3, (r) => r.score));
    rec("s06_collection_binary_search_by", "c15=" + COLL.fastBinarySearchBy(rows, 1, 0, 0, (r) => r.score));
    const nullRows = [{ id: "x", score: null }, { id: "y", score: null }];
    rec("s06_collection_binary_search_by", "c16=" + COLL.fastBinarySearchBy(nullRows, null, undefined, undefined, (r) => r.score));
  }
  // s07 CollectionExtensions.removeLastElement / move
  {
    const l1 = [1, 2, 3];
    const r1 = COLL.removeLastElement(l1);
    rec("s07_collection_remove_move", "c01=" + r1 + "|" + l1.join(","));
    const l2 = ["only"];
    const r2 = COLL.removeLastElement(l2);
    rec("s07_collection_remove_move", "c02=" + r2 + "|" + l2.join(","));
    const l3: number[] = [];
    rec("s07_collection_remove_move", "c03=" + attempt(() => String(COLL.removeLastElement(l3))));
    const l4 = ["a", "b", "c", "d"];
    COLL.move(l4, 0, 2);
    rec("s07_collection_remove_move", "c04=" + l4.join(","));
    const l5 = ["a", "b", "c", "d"];
    COLL.move(l5, 3, 0);
    rec("s07_collection_remove_move", "c05=" + l5.join(","));
    const l6 = ["a", "b", "c", "d"];
    COLL.move(l6, 1, 1);
    rec("s07_collection_remove_move", "c06=" + l6.join(","));
    const l7 = ["a", "b"];
    COLL.move(l7, 0, 1);
    rec("s07_collection_remove_move", "c07=" + l7.join(","));
    const l8 = ["a", "b", "c"];
    COLL.move(l8, 2, 1);
    rec("s07_collection_remove_move", "c08=" + l8.join(","));
    const l9 = ["a"];
    COLL.move(l9, 0, 0);
    rec("s07_collection_remove_move", "c09=" + l9.join(","));
    const l10 = ["a", "b", "c"];
    COLL.move(l10, 0, 2);
    rec("s07_collection_remove_move", "c10=" + l10.join(","));
    const l11 = ["a", "b", "c", "d"];
    COLL.move(l11, 1, 3);
    rec("s07_collection_remove_move", "c11=" + l11.join(","));
  }
  // s08 MapExtensions.has / get
  {
    const m = new Map<string, string>([["bookUrl", "u1"], ["name", "N"]]);
    rec("s08_map_has_get", "c01=" + MAP.has(m, "bookUrl"));
    rec("s08_map_has_get", "c02=" + MAP.has(m, "BOOKURL"));
    rec("s08_map_has_get", "c03=" + MAP.has(m, "BOOKURL", true));
    rec("s08_map_has_get", "c04=" + MAP.has(m, "BookUrl", true));
    rec("s08_map_has_get", "c05=" + MAP.has(m, "missing", true));
    rec("s08_map_has_get", "c06=" + show(MAP.get(m, "name")));
    rec("s08_map_has_get", "c07=" + show(MAP.get(m, "NAME")));
    rec("s08_map_has_get", "c08=" + show(MAP.get(m, "NAME", true)));
    rec("s08_map_has_get", "c09=" + show(MAP.get(m, "missing", true)));
    const empty = new Map<string, string>();
    rec("s08_map_has_get", "c10=" + MAP.has(empty, "a", true));
    rec("s08_map_has_get", "c11=" + show(MAP.get(empty, "a", true)));
    const counts = new Map<string, number>([["count", 42]]);
    rec("s08_map_has_get", "c12=" + show(String(MAP.get(counts, "count"))));
    const lower = new Map<string, string>([["a", "lower"]]);
    rec("s08_map_has_get", "c13=" + MAP.has(lower, "A", true));
    const upper = new Map<string, string>([["A", "upper"]]);
    rec("s08_map_has_get", "c14=" + show(MAP.get(upper, "a", true)));
    const accent = new Map<string, string>([["\u00c9", "acc"]]);
    rec("s08_map_has_get", "c15=" + MAP.has(accent, "\u00e9", true));
    rec("s08_map_has_get", "c16=" + show(MAP.get(accent, "\u00e9", true)));
    rec("s08_map_has_get", "c17=" + MAP.has(accent, "\u00e9"));
    rec("s08_map_has_get", "c18=" + show(MAP.get(accent, "\u00c9")));
  }
  // s09 MapExtensions.getOrPutLimit
  {
    const map = new Map<string, number>();
    let calls = 0;
    const v1 = MAP.getOrPutLimit(map, "a", 2, (): number => { calls++; return 1; });
    rec("s09_map_get_or_put_limit", "c01=" + v1 + " calls=" + calls + " keys=" + keysOf(map));
    const v2 = MAP.getOrPutLimit(map, "a", 2, (): number => { calls++; return 2; });
    rec("s09_map_get_or_put_limit", "c02=" + v2 + " calls=" + calls + " keys=" + keysOf(map));
    const v3 = MAP.getOrPutLimit(map, "b", 2, (): number => { calls++; return 2; });
    rec("s09_map_get_or_put_limit", "c03=" + v3 + " calls=" + calls + " keys=" + keysOf(map));
    const v4 = MAP.getOrPutLimit(map, "c", 2, (): number => { calls++; return 3; });
    rec("s09_map_get_or_put_limit", "c04=" + v4 + " calls=" + calls + " keys=" + keysOf(map));
    const v5 = MAP.getOrPutLimit(map, "b", 2, (): number => { calls++; return 9; });
    rec("s09_map_get_or_put_limit", "c05=" + v5 + " calls=" + calls + " keys=" + keysOf(map));
    const map6 = new Map<string, number>();
    let c6 = 0;
    const v6 = MAP.getOrPutLimit(map6, "x", 0, (): number => { c6++; return 7; });
    rec("s09_map_get_or_put_limit", "c06=" + v6 + " calls=" + c6 + " keys=" + keysOf(map6));
    const map7 = new Map<string, number>();
    let c7 = 0;
    const v7a = MAP.getOrPutLimit(map7, "p", 1, (): number => { c7++; return 10; });
    const v7b = MAP.getOrPutLimit(map7, "q", 1, (): number => { c7++; return 20; });
    rec("s09_map_get_or_put_limit", "c07=v1=" + v7a + " v2=" + v7b + " calls=" + c7 + " keys=" + keysOf(map7));
    const map8 = new Map<string, number>();
    let c8 = 0;
    const v8a = MAP.getOrPutLimit(map8, "p", 1, (): number => { c8++; return 10; });
    const v8b = MAP.getOrPutLimit(map8, "p", 1, (): number => { c8++; return 99; });
    rec("s09_map_get_or_put_limit", "c08=v1=" + v8a + " v2=" + v8b + " calls=" + c8 + " keys=" + keysOf(map8));
    const nm9 = new Map<string, string | null>();
    nm9.set("n", null);
    let c9 = 0;
    const v9 = MAP.getOrPutLimit(nm9, "n", 2, (): string | null => { c9++; return "z"; });
    rec("s09_map_get_or_put_limit", "c09=" + show(v9) + " calls=" + c9 + " keys=" + keysOf(nm9));
    const nm10 = new Map<string, string | null>();
    let c10 = 0;
    const v10 = MAP.getOrPutLimit(nm10, "k", 2, (): string | null => { c10++; return "v"; });
    rec("s09_map_get_or_put_limit", "c10=" + show(v10) + " calls=" + c10 + " keys=" + keysOf(nm10));
    const map11 = new Map<string, number>();
    let c11 = 0;
    const v11a = MAP.getOrPutLimit(map11, "a", 2, (): number => { c11++; return 1; });
    const v11b = MAP.getOrPutLimit(map11, "b", 2, (): number => { c11++; return 2; });
    const v11c = MAP.getOrPutLimit(map11, "c", 2, (): number => { c11++; return 3; });
    const v11d = MAP.getOrPutLimit(map11, "c", 2, (): number => { c11++; return 4; });
    rec("s09_map_get_or_put_limit", "c11=v1=" + v11a + " v2=" + v11b + " v3=" + v11c + " v4=" + v11d + " calls=" + c11 + " keys=" + keysOf(map11));
    const map12 = new Map<string, number>();
    let c12 = 0;
    const v12 = MAP.getOrPutLimit(map12, "a", -1, (): number => { c12++; return 5; });
    rec("s09_map_get_or_put_limit", "c12=" + v12 + " calls=" + c12 + " keys=" + keysOf(map12));
  }
  // s10 SvgBitmapSizePolicy.fitWithin 基础
  {
    rec("s10_svg_bitmap_size", "c01=" + fit(100, 50, null, null));
    rec("s10_svg_bitmap_size", "c02=" + fit(100, 50, 50, 50));
    rec("s10_svg_bitmap_size", "c03=" + fit(100, 50, 25, null));
    rec("s10_svg_bitmap_size", "c04=" + fit(100, 50, null, 10));
    rec("s10_svg_bitmap_size", "c05=" + fit(100, 50, 200, 200));
    rec("s10_svg_bitmap_size", "c06=" + fit(10, 10, 5, 5));
    rec("s10_svg_bitmap_size", "c07=" + fit(64, 48, 32, 40));
    rec("s10_svg_bitmap_size", "c08=" + fit(300, 200, 150, 150));
    rec("s10_svg_bitmap_size", "c09=" + fit(1, 100, 100, 50));
    rec("s10_svg_bitmap_size", "c10=" + fit(9, 7, 2, 2));
  }
  // s11 SvgBitmapSizePolicy.fitWithin 边界
  {
    rec("s11_svg_bitmap_size_edges", "c01=" + fit(0, 10, 100, 100));
    rec("s11_svg_bitmap_size_edges", "c02=" + fit(-1, 10, 100, 100));
    rec("s11_svg_bitmap_size_edges", "c03=" + fit(10, 0, 100, 100));
    rec("s11_svg_bitmap_size_edges", "c04=" + fit(10, -5, 100, 100));
    rec("s11_svg_bitmap_size_edges", "c05=" + fit(0, 0, null, null));
    rec("s11_svg_bitmap_size_edges", "c06=" + fit(100, 50, 0, 10));
    rec("s11_svg_bitmap_size_edges", "c07=" + fit(100, 50, 25, 0));
    rec("s11_svg_bitmap_size_edges", "c08=" + fit(100, 50, -5, 25));
    rec("s11_svg_bitmap_size_edges", "c09=" + fit(100, 50, 25, -5));
    rec("s11_svg_bitmap_size_edges", "c10=" + fit(100, 100, 0, 0));
    rec("s11_svg_bitmap_size_edges", "c11=" + fit(1, 1, 0, 0));
    rec("s11_svg_bitmap_size_edges", "c12=" + fit(3, 7, 2, 2));
    rec("s11_svg_bitmap_size_edges", "c13=" + fit(1000, 500, 333, 333));
    rec("s11_svg_bitmap_size_edges", "c14=" + fit(2, 2, 1, 1));
    rec("s11_svg_bitmap_size_edges", "c15=" + fit(100000, 50000, 50000, 50000));
    rec("s11_svg_bitmap_size_edges", "c16=" + fit(1, 1, null, null));
    rec("s11_svg_bitmap_size_edges", "c17=" + fit(100, 50, null, 50));
    rec("s11_svg_bitmap_size_edges", "c18=" + fit(100, 50, 50, null));
    rec("s11_svg_bitmap_size_edges", "c19=" + fit(100, 50, 0, 0));
    rec("s11_svg_bitmap_size_edges", "c20=" + fit(100, 50, -1, -1));
  }

  const target = join(REPO, 'out', 'case', 'utils-u1-pure-extensions', 'actual.json');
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
