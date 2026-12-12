// cases/b3-repoimpl-wave1/src/scenarios.ts —— stages[1]：17 场景重放（上游语义硬断言载体）。
// 读 prepare.mjs 产出的 .tmp/tree 语料（被测 4 Impl 真身复制），产出 out/case/b3-repoimpl-wave1/actual.json。
// Maintenance 的 fileIo 调用跑在内存文件系统替身上（README 证据边界）——编排逻辑是真身，磁盘是替身。
import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = join(fileURLToPath(import.meta.url), '..');
const REPO = join(HERE, '..', '..', '..');
const TREE = join(HERE, '..', '.tmp', 'tree');

type Scenario = { scenario: string; pages: { text: string }[] };

function fakeDao(log: string[], methods: Record<string, (...args: unknown[]) => unknown>) {
  const obj: Record<string, unknown> = {};
  for (const [name, impl] of Object.entries(methods)) {
    obj[name] = (...callArgs: unknown[]) => {
      log.push(name + '(' + callArgs.map((a) => Array.isArray(a) ? '[' + a.length + ']' : String(a)).join(',') + ')');
      return impl(...callArgs);
    };
  }
  return obj;
}

async function main(): Promise<void> {
  const base = 'file://' + TREE + '/entry/src/main/ets/data/repository/';
  const KIT = await import('file://' + TREE + '/entry/src/main/ets/stubs/KitCoreFileKit.ts');
  const BEXT = await import('file://' + TREE + '/entry/src/main/ets/help/book/BookExtensions.ts');
  const CCP = await import(base + 'BookCacheCleanupRepositoryImpl.ts');
  const CMG = await import(base + 'BookCacheManageRepositoryImpl.ts');
  const BCP = await import(base + 'BookContentProcessRepositoryImpl.ts');
  const BMT = await import(base + 'BookCacheMaintenanceRepositoryImpl.ts');
  const BMTPORT = await import(base + 'BookCacheMaintenanceRepository.ts');
  const out: Scenario[] = [];

  // ============ BookCacheCleanupRepositoryImpl（上游 BookCacheCleanupRepository.kt:8-20） ============
  {
    const root = '/files/book_cache';
    const books = [{ bookUrl: 'u1', name: '书甲', author: '' }];
    const dao = fakeDao([], { getBook: async (u: string) => books.find((x) => x.bookUrl === u) ?? null });
    const repo = new CCP.BookCacheCleanupRepositoryImpl(dao, root);
    const dirOf = (u: string) => root + '/' + BEXT.getBookFolderNameNoCache(books.find((x) => x.bookUrl === u)!);
    const write = (p: string, t: string) => { const f = KIT.fileIo.openSync(p, KIT.OpenMode.CREATE | KIT.OpenMode.READ_WRITE | KIT.OpenMode.TRUNC); KIT.fileIo.writeSync(f.fd, t); KIT.fileIo.closeSync(f.fd); };
    KIT.fileIo.mkdirSync(dirOf('u1'), true); KIT.fileIo.mkdirSync(root, true);
    write(dirOf('u1') + '/c1.nb', 'content1'); write(dirOf('u1') + '/c2.nb', 'content2');
    const miss = await repo.clear('zz'); // 上游：书不存在 → false
    const hit = await repo.clear('u1'); // 上游：书存在 → 删书目录返回 true
    const dirGone = !dirsHas(dirOf('u1'));
    await repo.clearAll(); // 上游：删整个根再重建
    const rootBack = dirsHas(root);
    out.push(
      { scenario: '01 Cleanup clear 书不存在返回 false', pages: [{ text: String(miss === false) }] },
      { scenario: '02 Cleanup clear 命中删书目录返回 true', pages: [{ text: String(hit === true && dirGone) }] },
      { scenario: '03 Cleanup clearAll 删根重建', pages: [{ text: String(rootBack) }] },
    );
    function filesHas(p: string): boolean { try { KIT.fileIo.accessSync(p); return true; } catch { return false; } }
    function dirsHas(p: string): boolean { try { KIT.fileIo.statSync(p); return true; } catch { return false; } }
    void filesHas;
  }

  // ============ BookCacheManageRepositoryImpl（上游 BookCacheManageRepository.kt:10-45） ============
  {
    const books = [{ bookUrl: 'b1', name: '书甲', author: '' }, { bookUrl: 'b2', name: '书乙', author: '' }];
    const groups = [{ groupId: 1, groupName: '全部书籍', cover: null, order: 0, enableRefresh: true, show: true, bookSort: -1, isPrivate: false }];
    const chapters = [{ bookUrl: 'b1', url: 'c1', isVolume: 0 }, { bookUrl: 'b1', url: 'c2', isVolume: 1 }];
    const dao = fakeDao([], {
      flowAll: async () => books.slice(),
      all: async () => books.slice(),
      getBook: async (u: string) => books.find((x) => x.bookUrl === u) ?? null,
      querySelect: async () => groups.slice(),
      getChapterCount: async (u: string) => chapters.filter((c) => c.bookUrl === u).length,
      getVolumeCount: async (u: string) => chapters.filter((c) => c.bookUrl === u && c.isVolume === 1).length,
      getChapterCacheInfoListForBook: async (u: string) => chapters.filter((c) => c.bookUrl === u).map((c) => ({ bookUrl: c.bookUrl, chapterUrl: c.url })),
    });
    const repo = new CMG.BookCacheManageRepositoryImpl(dao, dao, dao);
    const fb = await repo.flowBooks();
    const fg = await repo.flowSelectableGroups();
    const all = await repo.getAllBooks();
    const hit = await repo.getBook('b1');
    const miss = await repo.getBook('zz');
    const cc = await repo.getChapterCount('b1');
    const vc = await repo.getVolumeCount('b1');
    const info = await repo.getChapterCacheInfo('b1');
    out.push(
      { scenario: '04 Manage flowBooks/flowSelectableGroups', pages: [{ text: fb.length + '/' + fg.length }] },
      { scenario: '05 Manage getAllBooks/getBook 命中与未命中', pages: [{ text: all.length + '/' + (hit !== null ? hit.bookUrl : 'null') + '/' + (miss === null ? 'null' : 'hit') }] },
      { scenario: '06 Manage getChapterCount/getVolumeCount', pages: [{ text: cc + '/' + vc }] },
      { scenario: '07 Manage getChapterCacheInfo 逐书投影', pages: [{ text: String(info.length) }] },
    );
  }

  // ============ BookContentProcessRepositoryImpl（上游 BookContentProcessRepository.kt:14-50） ============
  {
    const rows: Record<string, unknown>[] = [];
    let seq = 0;
    const dao = fakeDao([], {
      getForChapter: async (u: string, ci: number) => rows.filter((r) => r.bookUrl === u && r.chapterIndex === ci && !r.deleted),
      flowForChapter: async (u: string, ci: number) => rows.filter((r) => r.bookUrl === u && r.chapterIndex === ci && !r.deleted),
      maxOrder: async (u: string) => rows.filter((r) => r.bookUrl === u).reduce((acc, r) => Math.max(acc, r.order as number), 0),
      upsert: async (p: unknown) => { const x = p as { id: string }; const i = rows.findIndex((r) => r.id === x.id); if (i >= 0) rows[i] = { ...x }; else { seq += 1; rows.push({ ...(x as Record<string, unknown>), id: x.id || 'p' + seq, order: 1 }); } },
      getById: async (id: string) => rows.find((r) => r.id === id) ?? null,
      setEnabled: async (id: string, en: boolean, t: number) => { const r = rows.find((x) => x.id === id); if (r) { r.isEnabled = en; r.updatedAt = t; } },
      markDeleted: async (id: string, t: number) => { const r = rows.find((x) => x.id === id); if (r) { r.deleted = true; r.updatedAt = t; } },
    });
    const repo = new BCP.BookContentProcessRepositoryImpl(dao);
    const mk = (id: string, u: string, ci: number) => ({ id, bookUrl: u, chapterIndex: ci, pattern: 'p', replacement: 'q', isEnabled: true, order: 0, updatedAt: 0, deleted: false });
    await repo.upsert(mk('p1', 'b1', 0));
    const forNull = await repo.getForChapter('b1', null); // 上游 Int? → 本端 -1 映射（TODO 登记）
    const next = await repo.nextOrder('b1');
    await repo.setEnabled('p1', false, 100);
    const after = await repo.getForChapter('b1', 0);
    await repo.upsert(mk('p1', 'b1', 0));
    await repo.delete('p1');
    const afterDel = await repo.getForChapter('b1', 0);
    out.push(
      { scenario: '08 ContentProcess getForChapter null 映射 -1', pages: [{ text: String(forNull.length) }] },
      { scenario: '09 ContentProcess nextOrder=max+1', pages: [{ text: String(next) }] },
      { scenario: '10 ContentProcess setEnabled 后 flowForChapter', pages: [{ text: String(after.length) }] },
      { scenario: '11 ContentProcess delete 软删后不可见', pages: [{ text: String(afterDel.length) }] },
    );
  }

  // ============ BookCacheMaintenanceRepositoryImpl（上游 BookCacheMaintenanceRepository.kt:99-248） ============
  {
    const root = '/files/book_cache';
    const books = [{ bookUrl: 'u1', name: '书甲', author: '', type: 8, origin: 'http://demo', originName: '', wordCount: '' },
      { bookUrl: 'u2', name: '书乙', author: '', type: 8, origin: 'http://demo', originName: '', wordCount: '123' }];
    // 上游 BookChapter.getFileName(suffix='nb') = %05d-md5(title).nb（fixture 预算好文件名，同签名）
    const mkChapter = (index: number, u: string, url: string, title: string, base: string) => ({
      bookUrl: u, url, title, isVolume: 0, index,
      getFileName: (suffix: string = 'nb') => base + '.' + suffix,
    });
    const u1chapters = [mkChapter(0, 'u1', 'c1', 'c1', '00000-a1'), mkChapter(1, 'u1', 'c2', 'c2', '00001-a2')];
    const u2chapters = [mkChapter(0, 'u2', 'd1', 'd1', '00000-b1')];
    const dao = fakeDao([], {
      getAll: async () => books.slice(),
      getBook: async (u: string) => books.find((x) => x.bookUrl === u) ?? null,
      all: async () => books.slice(),
      upWordCount: async (u: string, c: string, w: string) => { void u; void c; void w; },
      get: async (u: string, c: string) => u1chapters.find((x) => x.url === c && x.bookUrl === u) ?? null,
      getAllChapters: async (u: string) => u === 'u1' ? u1chapters.slice() : u2chapters.slice(),
      getChapterList: async (u: string) => (u === 'u1' ? u1chapters.slice() : u2chapters.slice()).map((c) => ({ ...c, wordCount: c.url === 'c1' ? '300' : null })),
    });
    const repo = new BMT.BookCacheMaintenanceRepositoryImpl(dao, dao, root);
    const folderOf = (u: string) => root + '/' + BEXT.getBookFolderNameNoCache(books.find((x) => x.bookUrl === u)!);
    const write = (p: string, t: string) => { const f = KIT.fileIo.openSync(p, KIT.OpenMode.CREATE | KIT.OpenMode.READ_WRITE | KIT.OpenMode.TRUNC); KIT.fileIo.writeSync(f.fd, t); KIT.fileIo.closeSync(f.fd); };
    KIT.fileIo.mkdirSync(folderOf('u1'), true); KIT.fileIo.mkdirSync(folderOf('u1') + '/images', true); KIT.fileIo.mkdirSync(folderOf('u2'), true); KIT.fileIo.mkdirSync(root, true);
    // 新布局：章节目录 <章节文件名去 .nb>/ 内放 <章节文件名>（BookHelp.kt:633-641）；
    // 孤儿 = 'orphan' 目录（上游行为注释 L335-338：subject 名才能回查到条目，orphan.nb 文件名会被丢弃——照抄不许修）；
    // images 目录恒豁免。u2 的 d1 章节目录在但目录内文件缺失 → countCachedChapters=0 的对照。
    KIT.fileIo.mkdirSync(folderOf('u1') + '/00000-a1', true); KIT.fileIo.mkdirSync(folderOf('u1') + '/00001-a2', true);
    write(folderOf('u1') + '/00000-a1/00000-a1.nb', '正文一'); write(folderOf('u1') + '/00001-a2/00001-a2.nb', '正文二'); KIT.fileIo.mkdirSync(folderOf('u1') + '/orphan', true); write(folderOf('u1') + '/orphan/gone.nb', '孤儿正文'); write(folderOf('u1') + '/images/x.png', 'img');
    KIT.fileIo.mkdirSync(folderOf('u2') + '/00000-b1', true);
    write(folderOf('u2') + '/00000-b1/00000-b1.nb', '正文乙');
    const groups = await repo.scanOrphanedChapters(); // 上游：孤儿按书分组；busyBookUrls 空 = 无忙碌书
    const u1Orphans = groups.filter((g) => g.bookUrl === 'u1');
    const del = await repo.deleteOrphanedChapters('u1', new Set(['orphan'])); // 上游：执行前按当前章节表重判（intersect 后只删此刻仍是孤儿的）
    const recountTargets = await repo.scanRecountTargets(); // u1 全字数空 → 2 章节可重算（c1 有已存字数排除 → 1）
    let gapThrown = 'no-throw';
    try { await repo.recountWordCounts(new Set(['u1']), undefined); } catch (e) { gapThrown = String((e as Error).message).includes('BMC-GAP-1') ? 'BMC-GAP-1' : 'other'; }
    const names = await repo.getCachedFileNames(books[0]);
    const counted = await repo.countCachedChapters(books[0]);
    out.push(
      { scenario: '12 Maintenance scanOrphanedChapters 分组', pages: [{ text: String(u1Orphans.length > 0 ? u1Orphans[0].entryNames.join(',') : 'none') }] },
      { scenario: '13 Maintenance deleteOrphanedChapters 重判后删', pages: [{ text: String(del.deletedEntries ?? 0) }] },
      { scenario: '14 Maintenance scanRecountTargets', pages: [{ text: String(recountTargets.length) + '/' + (recountTargets.length > 0 ? recountTargets[0].recountableChapters + '/' + recountTargets[0].unsolvedChapters : '0') }] },
      { scenario: '15 Maintenance recount 缺口显式抛错', pages: [{ text: gapThrown }] },
      { scenario: '16 Maintenance getCachedFileNames', pages: [{ text: names.filter((n) => n.endsWith('.nb')).join(',') }] },
      { scenario: '17 Maintenance countCachedChapters', pages: [{ text: String(counted) }] },
    );
  }


  const target = join(REPO, 'out', 'case', 'b3-repoimpl-wave1', 'actual.json');
  mkdirSync(join(REPO, 'out', 'case', 'b3-repoimpl-wave1'), { recursive: true });
  writeFileSync(target, JSON.stringify(out, null, 2) + '\n');
  process.stdout.write(JSON.stringify({ ok: true, scenarios: out.length, target }) + '\n');
}

await main();
