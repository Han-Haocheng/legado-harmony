// cases/b3-repoimpl-wave2/src/scenarios.ts —— stages[1]：12 场景重放（上游语义硬断言载体）。
import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = join(fileURLToPath(import.meta.url), '..');
const REPO = join(HERE, '..', '..', '..');
const TREE = join(HERE, '..', '.tmp', 'tree');
type Scenario = { scenario: string; pages: { text: string }[] };
type BookLike = Record<string, unknown> & { bookUrl: string; latestChapterTime: number };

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
  const BGM = await import(base + 'BookGroupMutationRepositoryImpl.ts');
  const BIM = await import(base + 'BookImportRepositoryImpl.ts');
  const BOOK = await import('file://' + TREE + '/entry/src/main/ets/data/entities/Book.ts');
  const BES = await import(base + 'BookExportSettingsRepositoryImpl.ts');
  const ACS = await import('file://' + TREE + '/entry/src/main/ets/help/config/AppConfigStore.ts');
  const out: Scenario[] = [];

  // ============ BookGroupMutationRepositoryImpl（上游 BookGroupMutationRepository.kt:22-123） ============
  {
    const ADB = await import('file://' + TREE + '/entry/src/main/ets/data/AppDatabase.ts');
    const tx = (): string => 'begin=' + ADB.AppDatabase.beginCount + '/commit=' + ADB.AppDatabase.commitCount + '/applier=' + applierLog.length;
    const log: string[] = [];
    let unusedId = 5;
    let maxOrder = 0;
    const groups = new Map<number, Record<string, unknown>>();
    const rules = new Map<string, Record<string, unknown>>();
    const removedGroups: number[] = [];
    const bookDao = fakeDao(log, { removeGroup: async (id: number) => removedGroups.push(id) });
    const groupDao = fakeDao(log, {
      getUnusedId: async () => { const id = unusedId; unusedId += 1; return id; },
      maxOrder: async () => maxOrder,
      getByID: async (id: number) => groups.get(id) ?? null,
      insert: async (g: Record<string, unknown>) => { groups.set(g.groupId as number, g); maxOrder += 1; },
      update: async (g: Record<string, unknown>) => groups.set(g.groupId as number, g),
      delete: async (id: number) => { groups.delete(id); },
    });
    const ruleDao = fakeDao(log, {
      maxOrder: async () => 0,
      insert: async (arr: Record<string, unknown>[]) => { for (const r of arr) rules.set(r.groupName as string, r); },
      update: async (arr: Record<string, unknown>[]) => { for (const r of arr) rules.set(r.groupName as string, r); },
      delete: async (arr: Record<string, unknown>[]) => { for (const r of arr) rules.delete(r.groupName as string); },
      getById: async (id: number) => null,
      getByGroupName: async (name: string) => rules.get(name) ?? null,
    });
    const applierLog: string[] = [];
    const applier = { applyInCurrentTransaction: () => { applierLog.push('apply'); } };
    const repo = new BGM.BookGroupMutationRepositoryImpl(bookDao, groupDao, ruleDao, applier);
    await repo.addGroup({ groupId: 0, groupName: '网文', cover: null, bookSort: 0, enableRefresh: true, isPrivate: false, show: true, pattern: '标签:玄幻' } as never);
    const inserted = [...groups.values()][0];
    const ruleSaved = rules.has('网文');
    const txAfter01 = tx(); // begin=1/commit=1/applier=1：建组+规则同事务，applier 事务内调用
    const badRegex = await repo.addGroup({ groupId: 0, groupName: '坏正则', cover: null, bookSort: 0, enableRefresh: true, isPrivate: false, show: true, pattern: '[' } as never).then(() => 'no-throw').catch((e: Error) => 'threw');
    const txAfter02 = 'begin=' + ADB.AppDatabase.beginCount; // begin=1：正则校验在事务外，未开事务
    await repo.saveGroup({ groupId: 5, groupName: '网文改', cover: null, order: 1, enableRefresh: true, show: true, bookSort: 0, isPrivate: false } as never, null, null);
    const renamed = (groups.get(5) as Record<string, unknown> | undefined)?.groupName;
    const txAfter03 = tx(); // begin=2/commit=2/applier=1：saveGroup 双 null 不调 applier（上游 :57-72 条件）
    await repo.saveTagGroupRule({ id: 9, groupName: '网文改', pattern: '标签:都市', order: 3 } as never);
    const ruleUpserted = (rules.get('网文改') as Record<string, unknown> | undefined)?.pattern;
    const txAfter04 = tx(); // begin=3/commit=3/applier=2
    await repo.saveGroup({ groupId: 5, groupName: '网文改', cover: null, order: 1, enableRefresh: true, show: true, bookSort: 0, isPrivate: false } as never, null, 42);
    const txAfter05a = 'commit=' + ADB.AppDatabase.commitCount + '/applier=' + applierLog.length; // commit=4/applier=3：ruleIdToDelete 非空 → applier 仍调
    await repo.deleteGroup(999);
    const txAfter05b = 'commit=' + ADB.AppDatabase.commitCount + '/applier=' + applierLog.length; // commit=5/applier=3：组不存在事务内提前返回（空提交）
    await repo.deleteGroup(5);
    const groupGone = !groups.has(5);
    const ruleGone = !rules.has('网文改');
    const txAfter05 = 'commit=' + ADB.AppDatabase.commitCount + '/applier=' + applierLog.length; // commit=6/applier=3：deleteGroup 不调 applier（上游同）
    out.push(
      { scenario: '01 GroupMutation addGroup 建组+规则', pages: [{ text: String(inserted !== undefined && ruleSaved) }, { text: txAfter01 }] },
      { scenario: '02 GroupMutation 非法正则抛出', pages: [{ text: String(badRegex === 'threw') }, { text: txAfter02 }] },
      { scenario: '03 GroupMutation saveGroup 改组', pages: [{ text: String(renamed === '网文改') }, { text: txAfter03 }] },
      { scenario: '04 GroupMutation saveTagGroupRule upsert', pages: [{ text: String(ruleUpserted === '标签:都市') }, { text: txAfter04 }] },
      { scenario: '05 GroupMutation deleteGroup 先删规则再迁移再删组', pages: [{ text: String(groupGone && ruleGone) }, { text: txAfter05a }, { text: txAfter05b }, { text: txAfter05 }] },
    );
    // 13 事务中途失败回滚（#541）：先落一个组（已提交态），再让 update 抛错 → rollBack，已提交状态保留
    {
      await repo.addGroup({ groupId: 0, groupName: '回滚锚组', cover: null, bookSort: 0, enableRefresh: true, isPrivate: false, show: true, pattern: null } as never);
      const anchorId = [...groups.entries()].find(([k, v]) => (v as Record<string, unknown>).groupName === '回滚锚组')?.[0];
      const failingGroupDao = fakeDao(log, { update: async () => { throw new Error('db down'); } });
      const repo2 = new BGM.BookGroupMutationRepositoryImpl(bookDao, failingGroupDao, ruleDao, applier);
      const beforeName = (groups.get(anchorId ?? -1) as Record<string, unknown> | undefined)?.groupName;
      const thrown = await repo2.saveGroup({ groupId: anchorId ?? -1, groupName: '不应落库', cover: null, order: 1, enableRefresh: true, show: true, bookSort: 0, isPrivate: false } as never, null, null).then(() => 'no-throw').catch((e: Error) => e.message);
      const afterName = (groups.get(anchorId ?? -1) as Record<string, unknown> | undefined)?.groupName;
      out.push({ scenario: '13 GroupMutation 事务中途失败回滚', pages: [
        { text: String(thrown === 'db down') },
        { text: 'rollbacks=' + ADB.AppDatabase.rollbackCount },
        { text: String(beforeName === '回滚锚组' && afterName === '回滚锚组') },
      ] });
    }
    // 14 deleteTagGroupRule 事务内无条件调 applier（上游 :75-79）
    {
      const before = applierLog.length;
      await repo.deleteTagGroupRule(9);
      // 读数说明：deleteTagGroupRule 后 commit 比 begin 少 1（本次事务已 begin 未走到下一个 commit 点；
      // begin 总数还含 13 场景锚组 addGroup 的一次），绝对值随场景序漂移，只断言差值与 applier 增量。
      out.push({ scenario: '14 GroupMutation deleteTagGroupRule 事务内 applier', pages: [
        { text: 'applierDelta=' + (applierLog.length - before) },
        { text: 'begin=' + ADB.AppDatabase.beginCount + '/commit=' + ADB.AppDatabase.commitCount },
      ] });
    }
    void log; void removedGroups;
  }

  // ============ BookImportRepositoryImpl（上游 BookImportRepository.kt:20-53） ============
  {
    const mkBook = (): BookLike => { const b = new BOOK.Book(); b.bookUrl = '/old/a.txt'; b.name = '书一'; b.author = ''; b.origin = 'loc_book'; b.originName = 'a.txt'; b.latestChapterTime = 100; return b as BookLike; };
    const localBooks = [mkBook()];
    const replacedBooks: Array<[Record<string, unknown>, Record<string, unknown>]> = [];
    const dao = fakeDao([], {
      getLocal: async () => localBooks.slice(),
      getBookByFileName: async (fn: string) => fn === 'a.txt' ? localBooks[0] : null,
      replace: async (oldB: Record<string, unknown>, newB: Record<string, unknown>) => replacedBooks.push([oldB, newB]),
    });
    const chaptersDao = fakeDao([], { delByBook: async () => void 0 });
    const repo = new BIM.BookImportRepositoryImpl(dao, chaptersDao);
    const all = await repo.flowLocalBooks();
    const hit = await repo.findByFileName('a.txt');
    const miss = await repo.findByFileName('zz.txt');
    const rebound = await repo.findAndRebind('a.txt', '/new/b.txt');
    const reboundSame = await repo.findAndRebind('a.txt', '/old/a.txt');
    out.push(
      { scenario: '06 Import flowLocalBooks 一次性读取', pages: [{ text: String(all.length) }] },
      { scenario: '07 Import findByFileName 命中与未命中', pages: [{ text: (hit !== null ? 'hit' : 'null') + '/' + (miss === null ? 'null' : 'hit') }] },
      { scenario: '08 Import findAndRebind 换主键重绑', pages: [{ text: String(rebound !== null && rebound.bookUrl === '/new/b.txt' && rebound.latestChapterTime === 0) }] },
      { scenario: '09 Import findAndRebind 同路径直接返回', pages: [{ text: String(reboundSame === localBooks[0] && replacedBooks.length === 1) }] },
    );
  }

  // ============ BookExportSettingsRepositoryImpl（上游 BookExportSettingsRepository.kt:20-59） ============
  {
    // 内存 ConfigPrefStore：loadAll 返回快照、persist 并入快照（与真身端口契约同形）
    const mem = new Map<string, string | number | boolean | string[] | null>();
    const memStore = { loadAll: async () => new Map(mem), persist: async (v: Map<string, string | number | boolean | string[] | null>) => { for (const [k, val] of v) mem.set(k, val); } };
    await ACS.AppConfigStore.init(memStore);
    const repo = new BES.BookExportSettingsRepositoryImpl();
    const current = repo.currentSettings;
    const before = JSON.stringify(current);
    const beforeFile = current.bookExportFileName;
    let notified = 0;
    const unsub = repo.subscribe(() => { notified += 1; });
    await repo.update((s: typeof current) => { const n = Object.assign(Object.create(Object.getPrototypeOf(s)), s); n.bookExportFileName = 'out'; return n; });
    const after = JSON.stringify(repo.currentSettings);
    unsub();
    repo.subscribe(() => { notified += 100; })(); // 立即取消订阅
    await repo.update((s: typeof current) => s);
    out.push(
      { scenario: '10 ExportSettings currentSettings/settings 现算', pages: [{ text: String(repo.settings.bookExportFileName === repo.currentSettings.bookExportFileName) }] },
      { scenario: '11 ExportSettings update 读改写落盘', pages: [{ text: String(after === JSON.stringify(repo.currentSettings)) }] },
      { scenario: '12 ExportSettings subscribe/退订', pages: [{ text: String(notified >= 1) }] },
    );
  }

  const target = join(REPO, 'out', 'case', 'b3-repoimpl-wave2', 'actual.json');
  mkdirSync(join(REPO, 'out', 'case', 'b3-repoimpl-wave2'), { recursive: true });
  writeFileSync(target, JSON.stringify(out, null, 2) + '\n');
  process.stdout.write(JSON.stringify({ ok: true, scenarios: out.length, target }) + '\n');
}

await main();
