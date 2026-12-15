/**
 * cases/restore-transaction-injection/check.ts —— #29 判据的失败注入重放执行体。
 *
 * 判据原文（GitHub issue #29「[backup] 恢复包事务化：清表与写书不在同一事务」）：
 *   构造一次中途失败（如备份里某表字段非法），恢复后 book_groups 与 books 均保持恢复前状态。
 *
 * 注入点：Restore.applyStep 的 bookGroup.json 分支（entry/src/main/ets/help/storage/Restore.ets，
 * origin/main :1047-1054）——deleteEverything() 之后第 2 个分组 insert 抛错（stub DAO 故障位）。
 * 断言：①失败确实抛出（注入有效）；②DAO 调用序列证明失败发生在「书已写完、分组已清、
 * 第 1 组已插」之后；③books 与 book_groups 两表的行数与内容在失败后与注入前逐行一致。
 *
 * 退出码：0 = 全 PASS；1 = 有 FAIL（#29 未修时 a3-a6 红，即缺陷可复算证据）；2 = 加载失败。
 */
import { Restore, RestorePayload } from './Restore.ts';
import { AppModule, store, daoCalls, fault } from './stub-appmodule.ts';

type TRow = Record<string, unknown>;
type TableSnapshot = { books: TRow[]; book_groups: TRow[] };

const readTables = (): TableSnapshot => ({
  books: store.books.rows.map((r) => ({ ...r })),
  book_groups: store.book_groups.rows.map((r) => ({ ...r })),
});

const json = (v: unknown): string => JSON.stringify(v);

// 找两表快照的第一处差异行下标（长度或任一行内容不同都算）；-1 = 完全一致
const diffIndex = (b: TRow[], a: TRow[]): number => {
  for (let i = 0; i < Math.max(b.length, a.length); i++) {
    if (json(b[i]) !== json(a[i])) {
      return i;
    }
  }
  return -1;
};

let pass = 0;
let fail = 0;
const check = (name: string, ok: boolean, detail: string): void => {
  // 断言行走 stderr：失败路径下 cases/_shared/runner.mjs 只转发 stderr（900 字符），
  // stdout 会被丢弃——判据证据必须落在 stderr 才能出现在 replay 失败输出里。
  if (ok) {
    pass += 1;
    console.error('PASS ' + name + ' - ' + detail);
  } else {
    fail += 1;
    console.error('FAIL ' + name + ' - ' + detail);
  }
};

// ---- 注入前状态（判据两表 + bookmarks 作伴随观察）----
store.books.rows.push(
  { bookUrl: 'https://pre/book-a', name: '预置书甲', author: '预置作者' },
  { bookUrl: 'https://pre/book-b', name: '预置书乙', author: '预置作者' },
);
store.book_groups.rows.push(
  { groupId: 1, groupName: '预置分组一', cover: null, order: 0 },
  { groupId: 2, groupName: '预置分组二', cover: null, order: 1 },
);
store.bookmarks.rows.push({
  time: 1700000000000,
  bookName: '预置书甲',
  bookUrl: 'https://pre/book-a',
  content: '预置书签',
});

const before = readTables();
check('a0 预置状态', before.books.length === 2 && before.book_groups.length === 2,
  'books=' + before.books.length + '，book_groups=' + before.book_groups.length);

// ---- 备份载荷：3 本书 + 1 书签 + 2 分组；presentFiles 与真实 UI 恢复路径同形 ----
const payload = new RestorePayload();
payload.books = [
  { bookUrl: 'https://backup/book-1', name: '备份书一', author: '备份作者' },
  { bookUrl: 'https://backup/book-2', name: '备份书二', author: '备份作者' },
  { bookUrl: 'https://backup/book-3', name: '备份书三', author: '备份作者' },
];
payload.bookmarks = [{
  time: 1700000001000,
  bookName: '备份书一',
  bookUrl: 'https://backup/book-1',
  content: '备份书签',
}];
payload.groups = [
  { groupId: 11, groupName: '备份分组甲', cover: null, order: 0 },
  { groupId: 12, groupName: '备份分组乙', cover: null, order: 1 },
];
payload.presentFiles = new Set<string>(['bookshelf.json', 'bookmark.json', 'bookGroup.json']);

// 注入：bookGroup.json 步的第 2 个分组写入抛错（任务书「第二步写入抛错」；#29 卡面「备份里某表字段非法」同位）
fault.bookGroupsInsertThrowFor = '备份分组乙';

let threw: Error | null = null;
try {
  await Restore.apply(payload);
} catch (e) {
  threw = e as Error;
}

const after = readTables();

check('a1 中途失败确实抛出', threw !== null,
  threw === null ? 'apply 正常返回——注入无效，判据不可复算' : 'message=' + json(threw.message));

const expectedCalls = [
  'books.insert:https://backup/book-1',
  'books.insert:https://backup/book-2',
  'books.insert:https://backup/book-3',
  'bookmarks.insert:1700000001000',
  'bookGroups.deleteEverything',
  'bookGroups.insert:备份分组甲',
  'bookGroups.insert:备份分组乙 -> THROW',
];
check('a2 失败发生在 bookGroup 步中途（第 2 组写入抛错）', json(daoCalls) === json(expectedCalls),
  'daoCalls=' + daoCalls.join(' | '));

check('a3 books 行数保持注入前（判据）', after.books.length === before.books.length,
  'before=' + before.books.length + '，after=' + after.books.length);
const booksDiff = diffIndex(before.books, after.books);
check('a4 books 内容保持注入前（判据）', json(after.books) === json(before.books),
  booksDiff < 0 ? '内容逐行一致' : '首个差异行 idx=' + booksDiff + '，after=' + json(after.books[booksDiff]));
check('a5 book_groups 行数保持注入前（判据）', after.book_groups.length === before.book_groups.length,
  'before=' + before.book_groups.length + '，after=' + after.book_groups.length);
const groupsDiff = diffIndex(before.book_groups, after.book_groups);
check('a6 book_groups 内容保持注入前（判据）', json(after.book_groups) === json(before.book_groups),
  groupsDiff < 0 ? '内容逐行一致' : '首个差异行 idx=' + groupsDiff + '，after=' + json(after.book_groups[groupsDiff]));

console.log('readings: books ' + before.books.length + '->' + after.books.length
  + '，book_groups ' + before.book_groups.length + '->' + after.book_groups.length
  + '，daoCalls=' + daoCalls.length);
const summary = JSON.stringify({
  pass: fail === 0,
  counts: { pass, fail, skip: 0 },
  readings: {
    booksBefore: before.books.length,
    booksAfter: after.books.length,
    groupsBefore: before.book_groups.length,
    groupsAfter: after.book_groups.length,
  },
});
console.log(summary);
console.error(summary);
process.exit(fail === 0 ? 0 : 1);
