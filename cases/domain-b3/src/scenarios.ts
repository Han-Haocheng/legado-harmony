// cases/domain-b3/src/scenarios.ts —— stages[1]：9 场景重放（domain 批 3 的 8 个网关声明 + BookDictionary）。
// 驱动逻辑与 cases/domain-b3/harness/Main.kt 逐场景同构；被测面只在 .tmp/tree 下的产品真身 .ts
// （prepare.mjs 从 entry/src/main/ets/** 原样复制，只改 import 后缀）。
// 8 个网关是纯 interface（strip-types 擦除后无运行时值），声明面从源码解析；BookDictionary 运行时驱动。
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const REPO = resolve(CASE_DIR, '../..');
const TREE = resolve(CASE_DIR, '.tmp/tree');
const GATEWAY_DIR = join(TREE, 'entry/src/main/ets/domain/gateway');
const MODEL_DIR = join(TREE, 'entry/src/main/ets/domain/model');

const scenarios: { scenario: string; pages: { text: string }[] }[] = [];

function rec(scenario: string, row: string): void {
  let box = scenarios.find((s) => s.scenario === scenario);
  if (box === undefined) {
    box = { scenario, pages: [] };
    scenarios.push(box);
  }
  box.pages.push({ text: row });
}

function stripComments(text: string): string {
  return text.replace(/\/\*[\s\S]*?\*\//g, '').replace(/\/\/[^\n]*/g, '');
}

function interfaceBody(source: string, name: string): string {
  const clean = stripComments(source);
  const re = new RegExp('export\\s+interface\\s+' + name + '\\b[^{]*\\{');
  const m = re.exec(clean);
  if (m === null) return '';
  const start = m.index + m[0].length;
  let i = start;
  let depth = 1;
  while (i < clean.length && depth > 0) {
    const ch = clean[i];
    if (ch === '{') depth++;
    else if (ch === '}') depth--;
    i++;
  }
  return depth === 0 ? clean.slice(start, i - 1) : '';
}

function parseMember(piece: string): { name: string; arity: number } {
  const prop = /^readonly\s+(\w+)\s*:/.exec(piece);
  if (prop !== null) return { name: prop[1], arity: 0 };
  const m = /^(?:readonly\s+)?(\w+)\s*(?:<[^>]*>)?\s*\(/.exec(piece);
  if (m === null) throw new Error('无法解析成员：' + piece);
  const open = piece.indexOf('(');
  let depth = 0;
  let close = -1;
  let commas = 0;
  for (let i = open; i < piece.length; i++) {
    const ch = piece[i];
    if (ch === '(') depth++;
    else if (ch === ')') {
      depth--;
      if (depth === 0) { close = i; break; }
    } else if (ch === ',' && depth === 1) {
      commas++;
    }
  }
  if (close < 0) throw new Error('括号不闭合：' + piece);
  const inner = piece.slice(open + 1, close).trim();
  return { name: m[1], arity: inner.length === 0 ? 0 : commas + 1 };
}

function parseMembers(body: string): { name: string; arity: number }[] {
  const raw: string[] = [];
  let depth = 0;
  let start = 0;
  for (let i = 0; i < body.length; i++) {
    const ch = body[i];
    if (ch === '(' || ch === '{' || ch === '[') depth++;
    else if (ch === ')' || ch === '}' || ch === ']') depth--;
    else if (ch === ';' && depth === 0) {
      const piece = body.slice(start, i).trim();
      start = i + 1;
      if (piece.length > 0) raw.push(piece);
    }
  }
  const tail = body.slice(start).trim();
  if (tail.length > 0) raw.push(tail);
  const members = raw.map((piece) => parseMember(piece));
  members.sort((a, b) => (a.name < b.name ? -1 : (a.name > b.name ? 1 : 0)));
  return members;
}

function interfaceSummary(source: string, name: string): { members: string; count: number } {
  const body = interfaceBody(source, name);
  if (body.length === 0) throw new Error('未找到接口：' + name);
  const members = parseMembers(body);
  return {
    members: members.map((m) => m.name + ':' + m.arity).join(','),
    count: members.length,
  };
}

async function main(): Promise<void> {
  const GATEWAYS: [string, string, string][] = [
    ['s01_book_search_gateway', 'BookSearchGateway.ts', 'BookSearchGateway'],
    ['s02_chapter_speech_gateway', 'ChapterSpeechGateway.ts', 'ChapterSpeechGateway'],
    ['s03_dictionary_gateway', 'DictionaryGateway.ts', 'DictionaryGateway'],
    ['s04_explore_books_gateway', 'ExploreBooksGateway.ts', 'ExploreBooksGateway'],
    ['s05_manga_reader_session_factory', 'MangaReaderSessionFactory.ts', 'MangaReaderSessionFactory'],
    ['s06_read_aloud_voice_gateway', 'ReadAloudVoiceGateway.ts', 'ReadAloudVoiceGateway'],
    ['s07_webdav_backup_gateway', 'WebDavBackupGateway.ts', 'WebDavBackupGateway'],
    ['s08_translation_cache_gateway', 'TranslationCacheGateway.ts', 'TranslationCacheGateway'],
  ];
  for (const [scenario, file, iface] of GATEWAYS) {
    const source = readFileSync(join(GATEWAY_DIR, file), 'utf8');
    const summary = interfaceSummary(source, iface);
    rec(scenario, iface + '.members=' + summary.members);
    rec(scenario, iface + '.count=' + summary.count);
  }

  const TM = await import(pathToFileURL(join(MODEL_DIR, 'TranslationModels.ts')).href);
  const BookDictionary = TM.BookDictionary;
  const DictPair = TM.DictPair;
  const defaults = new BookDictionary('u0');
  rec('s09_book_dictionary', 'defaults=' + defaults.bookUrl + '|' + defaults.pairs.length);
  const pairs = [new DictPair('a', '甲'), new DictPair('b', '乙')];
  const dict = new BookDictionary('u1', pairs, 123);
  rec('s09_book_dictionary', 'fields=' + dict.bookUrl + '|'
    + dict.pairs.map((p: { original: string; translation: string }): string => p.original + '->' + p.translation).join(',')
    + '|' + dict.updatedAt);
  const copied = dict.copy([new DictPair('c', '丙')], 456);
  rec('s09_book_dictionary', 'copy=' + copied.bookUrl + '|'
    + copied.pairs.map((p: { original: string; translation: string }): string => p.original + '->' + p.translation).join(',')
    + '|' + copied.updatedAt);
  rec('s09_book_dictionary', 'originalAfterCopy=' + dict.pairs.length + '|' + dict.updatedAt);

  const target = join(REPO, 'out', 'case', 'domain-b3', 'actual.json');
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
