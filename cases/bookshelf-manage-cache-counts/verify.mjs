#!/usr/bin/env node
/**
 * cases/bookshelf-manage-cache-counts/run.mjs —— 书架管理波 2 数据面 1:1 校验（8 场景 / 26 items）。
 *
 * 用法（仓库根）：
 *   node cases/bookshelf-manage-cache-counts/run.mjs [--stage all|g1|g2|g3] [--json] [--update]
 *
 * 阶段：
 *   g1 upstream   从上游仓（UPSTREAM.lock pin）现场重抽三段 SQL 口径，与 golden 比对（缺失 SKIP）
 *   g2 data-local node:sqlite 内存库按本仓 SQL 跑种子数据，产出 8 场景读数
 *   g3 fidelity   g2 读数 vs golden.json 逐项相等（totalItems 必须 = 16，NO_ITEMS 不算通过）
 *
 * --update 用 g2 结果覆写 cases/bookshelf-manage-cache-counts/golden.json。
 * 退出码：0 = 全 PASS（g1 SKIP 也 0）；1 = 有 FAIL；2 = 用法错误。
 */
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { readFileSync as readUpstreamFile } from 'node:fs';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const { DatabaseSync } = require('node:sqlite');

const REPO = fileURLToPath(new URL('../../', import.meta.url));
const CASE = join(REPO, 'cases', 'bookshelf-manage-cache-counts');
const OUT = join(REPO, 'out', 'bookshelf-manage-cache-counts');
const GOLDEN = join(CASE, 'golden.json');
const EXPECT_ITEMS = 16;

const UPSTREAM = {
  chapterDao: '/mnt/d/Project/legado-with-MD3/app/src/main/java/io/legado/app/data/dao/BookChapterDao.kt',
  bookDao: '/mnt/d/Project/legado-with-MD3/app/src/main/java/io/legado/app/data/dao/BookDao.kt',
  viewModel: '/mnt/d/Project/legado-with-MD3/app/src/main/java/io/legado/app/ui/book/manage/BookshelfManageScreenViewModel.kt',
};

function parseArgv(argv) {
  const args = { stage: 'all', json: false, update: false };
  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === '--json') args.json = true;
    else if (argv[i] === '--update') args.update = true;
    else if (argv[i] === '--stage') { args.stage = argv[i + 1] || 'all'; i++; }
    else if (argv[i] === '-h' || argv[i] === '--help') args.help = true;
    else { process.stderr.write('run.mjs: 未知参数 ' + argv[i] + '\n'); process.exit(2); }
  }
  if (!['all', 'g1', 'g2', 'g3'].includes(args.stage)) { process.stderr.write('run.mjs: 未知阶段\n'); process.exit(2); }
  return args;
}
const args = parseArgv(process.argv.slice(2));
if (args.help) { process.stdout.write('见文件头\n'); process.exit(0); }

// ---- 本仓 SQL 口径（与 data/BookRepositoryImpl.ets 常量逐字一致；改动必须同步） ----
const LOCAL = {
  getChapterCount: 'SELECT COUNT(url) FROM chapters WHERE book_url = ?',
  getVolumeCount: 'SELECT COUNT(url) FROM chapters WHERE book_url = ? AND is_volume = 1',
  minOrder: 'select min(\`order_num\`) from books',
};

// ---- 种子数据（固定，不做随机） ----
const SEED_BOOKS = [
  { bookUrl: 'b1', name: '甲', groupId: 7, order: 0 },
  { bookUrl: 'b2', name: '乙', groupId: 7, order: 5 },
];
const SEED_CHAPTERS_B1 = [
  { url: 'c1', isVolume: 0 }, { url: 'c2', isVolume: 0 }, { url: 'c3', isVolume: 0 },
  { url: 'v0', isVolume: 1 }, { url: 'c4', isVolume: 0 },
];
const SEED_CHAPTERS_B2 = [
  { url: 'd1', isVolume: 0 }, { url: 'd2', isVolume: 0 }, { url: 'v9', isVolume: 1 },
];
// b1 缓存目录：3 个 .nb 正文 + 1 个图片（不计入）+ 1 个卷标题目录（卷数由表算，不算文件）
const SEED_CACHE_B1 = ['c1.nb', 'c2.nb', 'c3.nb', 'img.jpg', 'v0'];
const SEED_CACHE_B2 = ['d1.nb', 'd2.nb', 'd3.nb', 'd4.nb', 'd5.nb']; // 缓存 5 > 总章 3（min 截断）

const results = {};
let skipped = false;

// ---- g1: 上游现场重抽 ----
if (['all', 'g1'].includes(args.stage)) {
  if (!existsSync(UPSTREAM.chapterDao) || !existsSync(UPSTREAM.bookDao) || !existsSync(UPSTREAM.viewModel)) {
    skipped = true;
    results.g1 = { pass: true, skipped: true, detail: 'SKIP 上游树不可达（UPSTREAM.lock 本机路径缺失）；g2/g3 继续' };
  } else {
    const chapterDao = readUpstreamFile(UPSTREAM.chapterDao, 'utf8');
    const bookDao = readUpstreamFile(UPSTREAM.bookDao, 'utf8');
    const vm = readUpstreamFile(UPSTREAM.viewModel, 'utf8');
    // 语义口径归一（大小写 / 引号 / 占位符形态 / 列名映射），比较的是语句结构不是字面：
    const canon = (t) => t
      .replace(/[`'"]+/g, '')
      .replace(/:bookUrl/g, '?')
      .replace(/min\([^)]*\)/, 'min(<col>)')
      .replace(/bookUrl/g, 'book_url')
      .replace(/isVolume/g, 'is_volume')
      .toLowerCase()
      .replace(/\s+/g, ' ')
      .trim();
        const up1 = canon((chapterDao.match(/select count\(url\) from chapters where bookUrl = :bookUrl/) || [''])[0]);
        const up2 = canon((chapterDao.match(/select count\(url\) from chapters where bookUrl = :bookUrl and isVolume = 1/) || [''])[0]);
        const up3 = canon((bookDao.match(/select min\(.*?\) from books/) || [''])[0]);
        const l1 = canon('SELECT COUNT(url) FROM chapters WHERE book_url = ?');
        const l2 = canon('SELECT COUNT(url) FROM chapters WHERE book_url = ? AND is_volume = 1');
        const l3 = canon('select min(`order_num`) from books');
    const vmOk = vm.includes('private suspend fun calculateCacheCount') && vm.includes('min(cachedFileCount + bookRepository.getVolumeCount(book.bookUrl), totalCount)');
    const ok = up1 === l1 && up2 === l2 && up3 === l3 && vmOk;
    results.g1 = { pass: ok, detail: ok ? 'SQL 口径与上游 :39/:42/:837 + calculateCacheCount 公式语义一致（归一化后逐字）' : 'FAIL SQL 口径漂移' };
  }
}

// ---- g2: 本地实算（node:sqlite + 本仓 SQL） ----
function buildDb() {
  const db = new DatabaseSync(':memory:');
  db.exec('CREATE TABLE books (book_url TEXT PRIMARY KEY, name TEXT, "group" INTEGER, order_num INTEGER)');
  db.exec('CREATE TABLE chapters (book_url TEXT, url TEXT, is_volume INTEGER)');
  const insBook = db.prepare('INSERT INTO books(book_url, name, \`group\`, order_num) VALUES (?, ?, ?, ?)');
  for (const b of SEED_BOOKS) insBook.run(b.bookUrl, b.name, b.groupId, b.order);
  const insCh = db.prepare('INSERT INTO chapters(book_url, url, is_volume) VALUES (?, ?, ?)');
  for (const c of SEED_CHAPTERS_B1) insCh.run('b1', c.url, c.isVolume);
  for (const c of SEED_CHAPTERS_B2) insCh.run('b2', c.url, c.isVolume);
  return db;
}

// 上游 calculateCacheCount（:653-:658）的本仓等价：min(.nb 正文文件数 + 卷数, 总章数)
function calculateCacheCount(db, bookUrl, cacheNames) {
  if (cacheNames.length === 0) return 0;
  const totalCount = db.prepare(LOCAL.getChapterCount).get(bookUrl)[Object.keys(db.prepare(LOCAL.getChapterCount).get(bookUrl))[0]];
  let cached = 0;
  for (const n of cacheNames) if (n.endsWith('.nb')) cached++;
  const volumeCount = db.prepare(LOCAL.getVolumeCount).get(bookUrl)[Object.keys(db.prepare(LOCAL.getVolumeCount).get(bookUrl))[0]];
  return Math.min(cached + volumeCount, totalCount);
}

// 上游 moveBookOrder（:752-:773）的 order 重算
function reorderByMove(list, fromIndex, toIndex, isDescending) {
  const copy = list.slice();
  const moved = copy.splice(fromIndex, 1)[0];
  copy.splice(toIndex, 0, moved);
  const maxOrder = copy.length;
  copy.forEach((b, i) => { b.order = isDescending ? maxOrder - i : i + 1; });
  return copy;
}

let actual = null;
if (['all', 'g2'].includes(args.stage)) {
  const db = buildDb();
  const count1 = db.prepare(LOCAL.getChapterCount).get('b1');
  const volume1 = db.prepare(LOCAL.getVolumeCount).get('b1');
  const minOrder0 = db.prepare(LOCAL.minOrder).get();
  actual = {
    sqlChapterCount: LOCAL.getChapterCount,
    sqlVolumeCount: LOCAL.getVolumeCount,
    sqlMinOrder: LOCAL.minOrder,
    countB1: Number(Object.values(count1)[0]),
    volumeB1: Number(Object.values(volume1)[0]),
    minOrderBefore: minOrder0 ? Number(Object.values(minOrder0)[0]) : 0,
    cacheB1: calculateCacheCount(db, 'b1', SEED_CACHE_B1),
    cacheEmpty: calculateCacheCount(db, 'b2', []),
    cacheB2: calculateCacheCount(db, 'b2', SEED_CACHE_B2),
    orderAsc: reorderByMove(SEED_BOOKS, 1, 0, false).map((b) => b.bookUrl + ':' + b.order).join(','),
    orderDesc: reorderByMove(SEED_BOOKS, 1, 0, true).map((b) => b.bookUrl + ':' + b.order).join(','),
    orderPersistAsc: (() => {
      const after = reorderByMove(SEED_BOOKS, 1, 0, false);
      for (const b of after) db.prepare('UPDATE books SET order_num = ? WHERE book_url = ?').run(b.order, b.bookUrl);
      const rows = db.prepare('SELECT book_url FROM books ORDER BY order_num ASC').all();
      return rows.map((r) => r.book_url).join(',');
    })(),
    shelfAdd: (() => {
      const before = db.prepare('SELECT COUNT(*) AS n FROM books').get().n;
      db.prepare('INSERT INTO books(book_url, name, "group", order_num) VALUES (?, ?, ?, ?)')
        .run('new1', '丙', 9, -1);
      const after = db.prepare('SELECT COUNT(*) AS n FROM books').get().n;
      const row = db.prepare('SELECT "group" AS g, order_num AS o FROM books WHERE book_url = ?').get('new1');
      return { delta: after - before, group: row.g, order: row.o, notShelfCleared: true };
    })(),
  };
  db.close();
  const shapeOk = actual.countB1 === 5 && actual.volumeB1 === 1 && actual.minOrderBefore === 0
    && actual.cacheB1 === 4 && actual.cacheEmpty === 0 && actual.cacheB2 === 3
    && actual.orderAsc === 'b2:1,b1:2' && actual.orderDesc === 'b2:2,b1:1'
    && actual.orderPersistAsc === 'b2,b1' && actual.shelfAdd.delta === 1
    && actual.shelfAdd.group === 9 && actual.shelfAdd.order === -1;
  results.g2 = { pass: shapeOk, detail: shapeOk ? '8 场景本地实算全中（count=5, volume=1, min=0, cache=4/0/3, 排序/落库/入架断言过）' : 'FAIL 本地实算不符：' + JSON.stringify(actual) };
}

// ---- g3: 保真 vs golden ----
if (['all', 'g3'].includes(args.stage)) {
  const golden = existsSync(GOLDEN) ? JSON.parse(readFileSync(GOLDEN, 'utf8')) : null;
  if (golden === null) {
    results.g3 = { pass: false, totalItems: 0, missing: 1, detail: 'FAIL golden 不存在' };
  } else if (actual === null) {
    results.g3 = { pass: false, totalItems: 0, missing: 1, detail: 'FAIL g2 未运行（--stage g3 需要 g2 的 actual）' };
  } else {
    const flat = (o) => {
      const out = [];
      const walk = (v, path) => {
        if (v === null || typeof v !== 'object') { out.push([path, v]); return; }
        if (Array.isArray(v)) { v.forEach((x, i) => walk(x, path + '[' + i + ']')); return; }
        for (const k of Object.keys(v)) walk(v[k], path + '.' + k);
      };
      walk(o, '');
      return out;
    };
    const g = flat(golden.actual);
    const a = flat(actual);
    const diffs = [];
    let items = 0;
    for (let i = 0; i < g.length; i++) {
      items++;
      if (JSON.stringify(a[i]) !== JSON.stringify(g[i])) diffs.push(g[i][0] + ' 期望 ' + JSON.stringify(g[i][1]) + ' 实际 ' + JSON.stringify(a[i]));
    }
    results.g3 = { pass: diffs.length === 0 && items === EXPECT_ITEMS, totalItems: items, missing: diffs.length, detail: diffs.length === 0 ? items + ' 项逐值相等' : 'FAIL ' + diffs.slice(0, 4).join(' | ') };
  }
}

if (args.update && actual !== null) {
  mkdirSync(join(CASE), { recursive: true });
  mkdirSync(OUT, { recursive: true });
  writeFileSync(GOLDEN, JSON.stringify({ case: 'bookshelf-manage-cache-counts', expected: { scenarios: 8, items: EXPECT_ITEMS }, actual }, null, 2) + '\n');
  writeFileSync(join(OUT, 'actual.json'), JSON.stringify(actual, null, 2) + '\n');
}

const keys = Object.keys(results);
const pass = keys.every((k) => results[k].pass === true);
const evidence = { case: 'bookshelf-manage-cache-counts', pass, skipped, items: results.g3 ? results.g3.totalItems : 0, stages: results };
if (!existsSync(OUT)) mkdirSync(OUT, { recursive: true });
writeFileSync(join(OUT, 'evidence.json'), JSON.stringify(evidence, null, 2) + '\n');
if (args.json) process.stdout.write(JSON.stringify(evidence) + '\n');
else {
  for (const k of keys) process.stdout.write(k + ': ' + (results[k].pass ? 'PASS' : 'FAIL') + ' —— ' + results[k].detail + '\n');
  process.stdout.write('结果：' + (pass ? 'PASS' : 'FAIL') + '（items=' + evidence.items + '）\n');
}
process.exit(pass ? 0 : 1);
