// cases/repoimpl-wave1/src/scenarios.ts —— stages[1]：45 场景重放（上游语义硬断言载体）。
// 读 prepare.mjs 产出的 .tmp/tree 语料（被测 8 Impl + 2 小件的真身复制），产出
// out/case/repoimpl-wave1/actual.json（apk2hap golden 格式 [{scenario,pages:[{text}]}]）。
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
  const RAT = {
    ...(await import('file://' + TREE + '/entry/src/main/ets/model/audio/ReadAloudTypes.ts')),
    ...(await import('file://' + TREE + '/entry/src/main/ets/domain/model/readaloud/ReadAloudSpeechModels.ts')),
    ...(await import('file://' + TREE + '/entry/src/main/ets/domain/model/readaloud/HttpTtsCatalogDraft.ts')),
  };
  const SyncUC = await import('file://' + TREE + '/entry/src/main/ets/domain/usecase/SyncHttpTtsCatalogUseCase.ts');
  const BM = await import(base + 'BookmarkRepositoryImpl.ts');
  const TOC = await import(base + 'TxtTocRuleRepositoryImpl.ts');
  const RR = await import(base + 'ReplaceRuleRepositoryImpl.ts');
  const TG = await import(base + 'TagGroupRuleRepositoryImpl.ts');
  const DR = await import(base + 'DictRuleRepositoryImpl.ts');
  const RS = await import(base + 'RuleSubscriptionRepositoryImpl.ts');
  const RAV = await import(base + 'ReadAloudVoiceRepositoryImpl.ts');
  const HTT = await import(base + 'HttpTtsRepositoryImpl.ts');
  const HTTPORT = await import(base + 'HttpTtsRepository.ts');
  const W2BG = await import(base + 'BookGroupRepositoryImpl.ts');
  const W2BS = await import(base + 'BookshelfRepositoryImpl.ts');
  const W2RA = await import(base + 'RssArticleRepositoryImpl.ts');
  const W2RF = await import(base + 'RssFavoriteRepositoryImpl.ts');
  const W2RR = await import(base + 'RssReadRecordRepositoryImpl.ts');
  const W2HT = await import(base + 'HighlightTagRuleRepositoryImpl.ts');
  const W2CS = await import(base + 'ChapterSpeechRepositoryImpl.ts');
  const W2CSPORT = await import(base + 'ChapterSpeechRepository.ts');
  const W2HM = await import(base + 'HomepageModulesRepositoryImpl.ts');
  const W2DM = await import(base + 'DatabaseMaintenanceRepositoryImpl.ts');
  const W2APP = await import('file://' + TREE + '/entry/src/main/ets/data/AppDatabase.ts');
  const out: Scenario[] = [];

  // ============ BookmarkRepositoryImpl（上游 BookmarkRepository.kt:12-53） ============
  {
    const log: string[] = [];
    const rows: Record<string, unknown>[] = [];
    const dao = fakeDao(log, {
      flowAll: async () => rows.slice(),
      getByBook: async (n: string, a: string) => rows.filter((r) => r.bookName === n && r.bookAuthor === a)
        .sort((x, y) => (x.chapterIndex as number) - (y.chapterIndex as number)),
      getByChapterRange: async (n: string, a: string, ci: number, s: number, e: number) =>
        rows.filter((r) => r.bookName === n && r.bookAuthor === a && r.chapterIndex === ci && (r.chapterPos as number) >= s && (r.chapterPos as number) < e),
      insert: async (b: unknown) => { rows.push(b); },
      delete: async (t: number) => { const i = rows.findIndex((r) => r.time === t); if (i >= 0) rows.splice(i, 1); },
    });
    const repo = new BM.BookmarkRepositoryImpl(dao);
    const mk = (time: number, name: string, author: string, ci: number, pos: number) => ({ time, bookName: name, bookAuthor: author, bookUrl: 'u' + time, chapterIndex: ci, chapterPos: pos, chapterName: 'c' + ci, bookText: '', content: 'x' });
    await repo.save(mk(100, '甲', '作者A', 1, 10));
    await repo.save(mk(200, '甲', '作者A', 0, 5));
    await repo.save(mk(300, '乙', '作者B', 2, 0));
    const byBook = await repo.flowByBook('甲', '作者A'); // 上游 :14 flowByBook 按书名+作者
    const range = await repo.getByChapterRange('甲', '作者A', 1, 5, 15);
    const rangeMiss = await repo.getByChapterRange('甲', '作者A', 1, 11, 20);
    const all = await repo.getAll();
    await repo.deleteAll([all[0]]); // 上游 :42 deleteAll(bookmarks) 逐条删
    const after = await repo.getAll();
    out.push(
      { scenario: '01 Bookmark flowByBook 按书名+作者', pages: [{ text: byBook.map((b) => b.bookName + ':' + b.chapterIndex).join(',') }] },
      { scenario: '02 Bookmark getByChapterRange 含头不含尾', pages: [{ text: range.length + '/' + rangeMiss.length }] },
      { scenario: '03 Bookmark getAll 全量', pages: [{ text: String(all.length) }] },
      { scenario: '04 Bookmark deleteAll 逐条删', pages: [{ text: after.length + ';calls=' + log.filter((c) => c.startsWith('delete(')).length }] },
      { scenario: '05 Bookmark saveAll 转发 insert', pages: [{ text: log.filter((c) => c.startsWith('insert(')).length >= 3 ? '3+' : 'under' }] },
    );
  }

  // ============ TxtTocRuleRepositoryImpl（上游 TxtTocRuleRepository.kt:9-56） ============
  {
    const rows: Record<string, unknown>[] = [];
    const dao = fakeDao([], {
      flowAll: async () => rows.slice().sort((x, y) => (x.serialNumber as number) - (y.serialNumber as number)),
      flowSearch: async (k: string) => rows.filter((r) => (r.name as string).includes(k)),
      get: async (id: number) => rows.find((r) => r.id === id) ?? null,
      insert: async (r: unknown) => { rows.push(r); },
      update: async (r: unknown) => { const i = rows.findIndex((x) => x.id === (r as { id: number }).id); if (i >= 0) rows[i] = { ...(r as Record<string, unknown>) }; },
      count: async () => rows.length,
      setEnabled: async (id: number, en: boolean) => { const r = rows.find((x) => x.id === id); if (r) r.enable = en; },
      delete: async (id: number) => { const i = rows.findIndex((x) => x.id === id); if (i >= 0) rows.splice(i, 1); },
    });
    const repo = new TOC.TxtTocRuleRepositoryImpl(dao);
    const mk = (id: number, name: string, sn: number, enable: boolean) => ({ id, name, chapterRule: 'r' + id, volumeRule: '', example: null, serialNumber: sn, enable });
    await repo.insert([mk(1, '序章甲', 2, true), mk(2, '卷乙', 1, true), mk(3, '番丙', 3, false)]);
    const searched = await repo.flowSearch('卷');
    const hit = await repo.findById(2);
    const miss = await repo.findById(99);
    await repo.saveOrder([mk(3, '番丙', 9, false), mk(1, '序章甲', 9, true), mk(2, '卷乙', 9, true)]); // 上游 :44 serialNumber=下标+1
    const afterOrder = await repo.all();
    await repo.enableByIds([1], false); // 上游 :50 enableByIds
    const enabled = await repo.enabled();
    const count = await repo.count(); // 上游 :54 count
    out.push(
      { scenario: '06 TxtTocRule flowSearch 名称 like', pages: [{ text: searched.map((r) => r.name).join(',') }] },
      { scenario: '07 TxtTocRule findById 命中与未命中', pages: [{ text: (hit !== null ? hit.name : 'null') + '/' + (miss === null ? 'null' : 'hit') }] },
      { scenario: '08 TxtTocRule saveOrder serialNumber=下标+1', pages: [{ text: afterOrder.map((r) => r.id + ':' + r.serialNumber).join(',') }] },
      { scenario: '09 TxtTocRule enableByIds 定点开关', pages: [{ text: enabled.map((r) => r.id).join(',') }] },
      { scenario: '10 TxtTocRule count SQL 计数', pages: [{ text: String(count) }] },
      { scenario: '11 TxtTocRule flowAll 按 serialNumber 排序', pages: [{ text: (await repo.flowAll()).map((r) => r.id).join(',') }] },
    );
  }

  // ============ ReplaceRuleRepositoryImpl（上游 ReplaceRuleRepository.kt:16-239） ============
  {
    const rows: Record<string, unknown>[] = [];
    const dao = fakeDao([], {
      getAll: async () => rows.map((r) => ({ ...r })),
      flowNoGroup: async () => rows.filter((r) => r.group === null || (r.group as string).trim() === ''),
      flowGroupSearch: async (k: string) => rows.filter((r) => r.group !== null && (r.group as string).includes(k)),
      flowSearch: async (k: string) => rows.filter((r) => (r.name as string).includes(k)),
      flowGroups: async () => {
        const seen: string[] = [];
        for (const r of rows) if (r.group) for (const g of (r.group as string).split(',')) if (g && !seen.includes(g)) seen.push(g);
        return seen;
      },
      findById: async (id: number) => rows.find((r) => r.id === id) ?? null,
      getByIds: async (ids: Set<number>) => rows.filter((r) => ids.has(r.id as number)),
      insert: async (r: unknown) => { rows.push({ ...(r as Record<string, unknown>) }); },
      update: async (r: unknown) => { const i = rows.findIndex((x) => x.id === (r as { id: number }).id); if (i >= 0) rows[i] = { ...(r as Record<string, unknown>) }; },
      delete: async (id: number) => { const i = rows.findIndex((x) => x.id === id); if (i >= 0) rows.splice(i, 1); },
      setEnabled: async (id: number, en: boolean) => { const r = rows.find((x) => x.id === id); if (r) r.isEnabled = en; },
      updateEnabled: async (ids: number[], en: boolean) => { for (const r of rows) if (ids.includes(r.id as number)) r.isEnabled = en; },
      clearGroups: async (gs: string[]) => { for (const r of rows) if (r.group !== null && gs.includes(r.group as string)) r.group = null; },
      maxOrder: async () => rows.length === 0 ? 0 : Math.max(...rows.map((r) => r.order as number)),
      minOrder: async () => rows.length === 0 ? 0 : Math.min(...rows.map((r) => r.order as number)),
    });
    const repo = new RR.ReplaceRuleRepositoryImpl(dao);
    const mk = (id: number, name: string, order: number, group: string | null) => ({ id, name, group, pattern: 'p', replacement: 'q', scope: null, scopeTitle: false, scopeContent: true, excludeScope: null, isEnabled: true, isRegex: false, timeoutMillisecond: 180000, order });
    await repo.insert([mk(1, '甲', 10, 'G1'), mk(2, '乙', 20, null), mk(3, '丙', 30, 'G1,G2')]);
    const next = await repo.getNextOrder(); // 上游 :41 getNextOrder = maxOrder + 1
    await repo.toTop(mk(2, '乙', 20, null)); // 上游 :57 toTop: order = minOrder - 1
    const minAfterTop = (await repo.findById(2))?.order;
    await repo.upOrder(); // 上游 :78 非负 order 从 1 起重编号
    const afterUp = await repo.flowAll();
    await repo.addGroup('新组'); // 上游 :89 空组挂到该组
    const grouped = (await repo.findById(2))?.group;
    await repo.upGroup('G1', 'G9'); // 上游 :95 组改名合并
    const g3 = (await repo.findById(3))?.group;
    await repo.moveReplaceRule(1, 3, true); // 上游 :207 拖到锚点后整体重排 1 基
    const afterMove = await repo.flowAll();
    await repo.deleteByIds(new Set([2])); // 上游 :188 先查再删
    const count = (await repo.flowAll()).length;
    out.push(
      { scenario: '12 ReplaceRule getNextOrder=max+1', pages: [{ text: String(next) }] },
      { scenario: '13 ReplaceRule toTop order=min-1', pages: [{ text: String(minAfterTop) }] },
      { scenario: '14 ReplaceRule upOrder 非负从 1 重编号', pages: [{ text: afterUp.map((r) => r.id + ':' + r.order).join(',') }] },
      { scenario: '15 ReplaceRule addGroup 未分组挂组', pages: [{ text: String(grouped) }] },
      { scenario: '16 ReplaceRule upGroup 组改名合并', pages: [{ text: String(g3) }] },
      { scenario: '17 ReplaceRule moveReplaceRule 重排 1 基', pages: [{ text: afterMove.map((r) => r.id + ':' + r.order).join(',') }] },
      { scenario: '18 ReplaceRule deleteByIds 先查再删', pages: [{ text: String(count) }] },
      { scenario: '19 ReplaceRule flowGroups 去重展开', pages: [{ text: (await repo.flowGroups()).join(',') }] },
    );
  }

  // ============ TagGroupRuleRepositoryImpl（上游 TagGroupRuleRepository.kt:8-67） ============
  {
    const rows: Record<string, unknown>[] = [];
    const dao = fakeDao([], {
      flowAll: async () => rows.slice(),
      getAll: async () => rows.map((r) => ({ ...r })),
      insert: async (rs: unknown[]) => { for (const r of rs) rows.push({ ...(r as Record<string, unknown>) }); },
      update: async (rs: unknown[]) => { for (const r of rs) { const i = rows.findIndex((x) => x.id === (r as { id: number }).id); if (i >= 0) rows[i] = { ...(r as Record<string, unknown>) }; } },
      delete: async (rs: unknown[]) => { for (const r of rs) { const i = rows.findIndex((x) => x.id === (r as { id: number }).id); if (i >= 0) rows.splice(i, 1); } },
      getById: async (id: number) => rows.find((r) => r.id === id) ?? null,
      getByIds: async (ids: Set<number>) => rows.filter((r) => ids.has(r.id as number)),
      getByGroupName: async (n: string) => rows.find((r) => r.groupName === n) ?? null,
      maxOrder: async () => rows.length === 0 ? 0 : Math.max(...rows.map((r) => r.order as number)),
    });
    const repo = new TG.TagGroupRuleRepositoryImpl(dao);
    const mk = (id: number, pattern: string, group: string, order: number) => ({ id, pattern, groupName: group, order });
    await repo.insert([mk(1, '甲*', 'GrpA', 5), mk(2, '乙*', 'GrpB', 3)]);
    const empty = await repo.getByIds(new Set()); // 上游 :49 空集合提前返回
    const both = await repo.getByIds(new Set([1, 2]));
    await repo.moveOrder([...both].reverse()); // 上游 :58 moveOrder: order = 下标（0 基）
    const after = await repo.getAll();
    await repo.deleteByIds(new Set([1])); // 上游 :52 先取出再删
    const max = await repo.getMaxOrder();
    out.push(
      { scenario: '20 TagGroupRule getByIds 空集合提前返回', pages: [{ text: String(empty.length) }] },
      { scenario: '21 TagGroupRule getByIds 命中', pages: [{ text: String(both.length) }] },
      { scenario: '22 TagGroupRule moveOrder 0 基重排', pages: [{ text: after.map((r) => r.id + ':' + r.order).join(',') }] },
      { scenario: '23 TagGroupRule getMaxOrder', pages: [{ text: String(max) }] },
    );
  }

  // ============ DictRuleRepositoryImpl（上游 DictRuleRepository.kt:7-89） ============
  {
    const rows: Record<string, unknown>[] = [];
    const dao = fakeDao([], {
      flowAll: async () => rows.slice(),
      flowSearch: async (k: string) => rows.filter((r) => (r.name as string).includes(k)),
      all: async () => rows.map((r) => ({ ...r })),
      enabled: async () => rows.filter((r) => r.enabled),
      getByName: async (n: string) => rows.find((r) => r.name === n) ?? null,
      getByNames: async (ns: Set<string>) => rows.filter((r) => ns.has(r.name as string)),
      insert: async (rs: unknown[]) => { for (const r of rs) rows.push({ ...(r as Record<string, unknown>) }); },
      update: async (rs: unknown[]) => { for (const r of rs) { const i = rows.findIndex((x) => x.name === (r as { name: string }).name); if (i >= 0) rows[i] = { ...(r as Record<string, unknown>) }; } },
      delete: async (rs: unknown[]) => { for (const r of rs) { const i = rows.findIndex((x) => x.name === (r as { name: string }).name); if (i >= 0) rows.splice(i, 1); } },
      updateEnabled: async (ns: Set<string>, en: boolean) => { for (const r of rows) if (ns.has(r.name as string)) r.enabled = en; },
      deleteByIds: async (ns: Set<string>) => { for (let i = rows.length - 1; i >= 0; i--) if (ns.has(rows[i].name as string)) rows.splice(i, 1); },
      replacePrimaryKey: async (oldName: string, rule: unknown) => { const i = rows.findIndex((r) => r.name === oldName); if (i >= 0) rows.splice(i, 1); rows.push({ ...(rule as Record<string, unknown>) }); },
    });
    const repo = new DR.DictRuleRepositoryImpl(dao);
    const mk = (name: string, en: boolean, sn: number) => ({ name, urlRule: 'u', showRule: 's', enabled: en, sortNumber: sn });
    await repo.insert([mk('汉A', true, 2), mk('汉B', false, 1)]);
    const hit = await repo.findById('汉A'); // 上游 :49 findById = dao.getByName
    const miss = await repo.findById('无');
    await repo.moveOrder([mk('汉B', false, 0), mk('汉A', true, 0)]); // 上游 :85 sortNumber = index+1
    const after = await repo.getAll();
    await repo.enableByIds(new Set(['汉B'])); // 上游 :68 单语句开关
    const enabled = await repo.getEnabled();
    out.push(
      { scenario: '24 DictRule findById 走 getByName', pages: [{ text: (hit !== null ? hit.name : 'null') + '/' + (miss === null ? 'null' : 'hit') }] },
      { scenario: '25 DictRule moveOrder sortNumber=index+1', pages: [{ text: after.map((r) => r.name + ':' + r.sortNumber).join(',') }] },
      { scenario: '26 DictRule enableByIds 单语句开关', pages: [{ text: String(enabled.length) }] },
      { scenario: '27 DictRule getByNames 空集合不查库', pages: [{ text: String((await repo.getByNames([])).length) }] },
    );
  }

  // ============ RuleSubscriptionRepositoryImpl（上游 RuleSubscriptionRepository.kt:7-14） ============
  {
    const rows: Record<string, unknown>[] = [];
    const dao = fakeDao([], {
      flowAll: async () => rows.slice(),
      findByUrl: async (u: string) => rows.find((r) => r.url === u) ?? null,
      insert: async (r: unknown) => { rows.push({ ...(r as Record<string, unknown>) }); },
      delete: async (r: unknown) => { const i = rows.findIndex((x) => x.id === (r as { id: number }).id); if (i >= 0) rows.splice(i, 1); },
      update: async (r: unknown) => { const i = rows.findIndex((x) => x.id === (r as { id: number }).id); if (i >= 0) rows[i] = { ...(r as Record<string, unknown>) }; },
    });
    const repo = new RS.RuleSubscriptionRepositoryImpl(dao);
    const mk = (id: number, url: string, name: string) => ({ id, url, name, type: 0, customOrder: 0, autoUpdate: false, update: id });
    await repo.insert(mk(1, 'https://a', '甲'));
    await repo.insert(mk(2, 'https://b', '乙'));
    const hit = await repo.findByUrl('https://a');
    const miss = await repo.findByUrl('https://z');
    await repo.update([{ ...mk(2, 'https://b2', '乙2') }]);
    const after = await repo.all(); // 上游 all 与 flowAll 同源全量
    await repo.delete(mk(1, '', ''));
    const n = (await repo.all()).length;
    out.push(
      { scenario: '28 RuleSub findByUrl 命中与未命中', pages: [{ text: (hit !== null ? hit.name : 'null') + '/' + (miss === null ? 'null' : 'hit') }] },
      { scenario: '29 RuleSub update 单条整行', pages: [{ text: after.map((r) => r.url).join(',') }] },
      { scenario: '30 RuleSub delete 后余行', pages: [{ text: String(n) }] },
      { scenario: '31 RuleSub observeAll 同源全量', pages: [{ text: String((await repo.observeAll()).length) }] },
    );
  }

  // ============ ReadAloudVoiceRepositoryImpl（上游 ReadAloudVoiceRepository.kt:16-138） ============
  {
    const voices: Record<string, unknown>[] = [];
    const httpRows = [{ id: 7, name: '引擎七' }];
    const bindings: Record<string, unknown>[] = [];
    const dao = fakeDao([], {
      observeVoices: async () => voices.slice(),
      getVoices: async () => voices.slice(),
      getEnabledVoices: async () => voices.filter((v) => v.enabled && v.available && !v.excluded),
      countExcludedVoices: async () => voices.filter((v) => v.excluded).length,
      getVoice: async (id: string) => voices.find((v) => v.id === id) ?? null,
      upsertVoice: async (v: unknown) => { const i = voices.findIndex((x) => x.id === (v as { id: string }).id); if (i >= 0) voices[i] = { ...(v as Record<string, unknown>) }; else voices.push({ ...(v as Record<string, unknown>) }); },
      deleteVoice: async (v: unknown) => { const i = voices.findIndex((x) => x.id === (v as { id: string }).id); if (i >= 0) voices.splice(i, 1); },
      getHttpEmotionCatalog: async () => null,
      deleteHttpVoices: async (eid: string) => { for (let i = voices.length - 1; i >= 0; i--) if (voices[i].engineId === eid) voices.splice(i, 1); },
      deleteOrphanedHttpVoices: async () => { for (let i = voices.length - 1; i >= 0; i--) { const v = voices[i]; if (v.engineType === 'http' && !httpRows.some((h) => String(h.id) === v.engineId)) voices.splice(i, 1); } },
      upsertVoices: async (vs: unknown[]) => { for (const v of vs) { const i = voices.findIndex((x) => x.id === (v as { id: string }).id); if (i >= 0) voices[i] = { ...(v as Record<string, unknown>) }; else voices.push({ ...(v as Record<string, unknown>) }); } },
      observeBindings: async (u: string) => bindings.filter((b) => b.bookUrl === u),
      getBindings: async (u: string) => bindings.filter((b) => b.bookUrl === u),
      getBinding: async (u: string, st: string, si: string) => bindings.find((b) => b.bookUrl === u && b.subjectType === st && b.subjectId === si) ?? null,
      upsertBinding: async (b: unknown) => { const i = bindings.findIndex((x) => x.bookUrl === (b as { bookUrl: string }).bookUrl && x.subjectType === (b as { subjectType: string }).subjectType && x.subjectId === (b as { subjectId: string }).subjectId); if (i >= 0) bindings[i] = { ...(b as Record<string, unknown>) }; else bindings.push({ ...(b as Record<string, unknown>) }); },
      deleteBinding: async (b: unknown) => { const i = bindings.findIndex((x) => x.bookUrl === (b as { bookUrl: string }).bookUrl && x.subjectType === (b as { subjectType: string }).subjectType && x.subjectId === (b as { subjectId: string }).subjectId); if (i >= 0) bindings.splice(i, 1); },
    });
    const httpDao = fakeDao([], { get: async (id: number) => httpRows.find((h) => h.id === id) ?? null });
    const repo = new RAV.ReadAloudVoiceRepositoryImpl(dao, httpDao);
    const mkVoice = (id: string, engineType: string, engineId: string, speaker: string, managed: string) => {
      const v = new RAT.ReadAloudVoice();
      v.id = id; v.engineType = engineType; v.engineId = engineId; v.speakerId = speaker;
      v.displayName = speaker; v.traitsJson = '[]'; v.emotionCatalogJson = '[]';
      v.managedBy = managed; v.enabled = true; v.available = true; v.excluded = false;
      v.revision = 0; v.createdAt = 1; v.updatedAt = 1;
      return v;
    };
    await repo.upsertVoice(mkVoice('v1', 'http', '7', '音一', 'http_source_catalog'));
    await repo.upsertVoice(mkVoice('v2', 'http', '999', '孤儿', 'http_source_catalog')); // 上游 :42 孤儿守卫 → 跳过
    await repo.upsertVoice(mkVoice('v3', 'system', '', '系三', 'user'));
    const all = await repo.getVoices();
    const enabled = await repo.getEnabledVoices();
    const b = { bookUrl: 'u1', subjectType: 'chapter', subjectId: 'c1', voiceId: 'v1', locked: false, source: 'auto', confidence: 0.9, createdAt: 1, updatedAt: 1 };
    await repo.upsertBinding(b);
    await repo.upsertBinding({ ...b, voiceId: 'v3' });
    const got = await repo.getBinding('u1', 'chapter', 'c1');
    const excluded = await repo.countExcludedVoices();
    await repo.deleteBinding(b);
    const afterDel = await repo.getBindings('u1');
    out.push(
      { scenario: '32 RAV upsertVoice 孤儿守卫拦截', pages: [{ text: all.map((v) => v.id).join(',') }] },
      { scenario: '33 RAV getEnabledVoices 过滤', pages: [{ text: String(enabled.length) }] },
      { scenario: '34 RAV upsertBinding 同键覆盖', pages: [{ text: (got !== null ? got.voiceId : 'null') }] },
      { scenario: '35 RAV countExcludedVoices', pages: [{ text: String(excluded) }] },
      { scenario: '36 RAV deleteBinding 后空', pages: [{ text: String(afterDel.length) }] },
    );
  }

  // ============ HttpTtsRepositoryImpl（上游 HttpTtsRepository.kt:14-102） ============
  {
    const ttsRows: Record<string, unknown>[] = [];
    const voices: Record<string, unknown>[] = [];
    const dao = fakeDao([], {
      all: async () => ttsRows.slice(),
      getAllSources: async () => ttsRows.slice(),
      get: async (id: number) => ttsRows.find((t) => t.id === id) ?? null,
      getName: async (id: number) => { const hit = ttsRows.find((t) => t.id === id); return hit ? hit.name : null; },
      insert: async (ts: unknown[]) => { for (const t of ts) { const i = ttsRows.findIndex((x) => x.id === (t as { id: number }).id); if (i >= 0) ttsRows[i] = { ...(t as Record<string, unknown>) }; else ttsRows.push({ ...(t as Record<string, unknown>) }); } },
      delete: async (ts: unknown[]) => { for (const t of ts) { const i = ttsRows.findIndex((x) => x.id === (t as { id: number }).id); if (i >= 0) ttsRows.splice(i, 1); } },
    });
    const vdao = fakeDao([], {
      getVoices: async () => voices.slice(),
      getHttpEmotionCatalog: async () => null,
      deleteHttpVoices: async (eid: string) => { for (let i = voices.length - 1; i >= 0; i--) if (voices[i].engineId === eid) voices.splice(i, 1); },
      deleteOrphanedHttpVoices: async () => { for (let i = voices.length - 1; i >= 0; i--) if (!ttsRows.some((t) => String(t.id) === voices[i].engineId)) voices.splice(i, 1); },
      upsertVoices: async (vs: unknown[]) => { for (const v of vs) { const i = voices.findIndex((x) => x.id === (v as { id: string }).id); if (i >= 0) voices[i] = { ...(v as Record<string, unknown>) }; else voices.push({ ...(v as Record<string, unknown>) }); } },
    });
    const syncRead = {
      invoke: async (entries: unknown[]) => {
        let inserted = 0, updated = 0;
        for (const e of entries as Array<{ engineId: string; speakerId: string; engineType: string; displayName: string; traitsJson: string; emotionCatalogJson: string; managedBy: string; sourceRevision: number }>) {
          const id = 'http-' + e.engineId + '-' + e.speakerId;
          const i = voices.findIndex((v) => v.id === id);
          const row = { id, engineType: e.engineType, engineId: e.engineId, speakerId: e.speakerId, displayName: e.displayName, traitsJson: e.traitsJson, emotionCatalogJson: e.emotionCatalogJson, managedBy: e.managedBy, enabled: true, available: true, excluded: false, revision: e.sourceRevision, createdAt: 1, updatedAt: 1 };
          if (i >= 0) { voices[i] = row; updated++; } else { voices.push(row); inserted++; }
        }
        for (let i = voices.length - 1; i >= 0; i--) {
          const v = voices[i] as { managedBy: string; speakerId: string };
          if (v.managedBy === 'http_source_catalog' && !entries.some((e) => e.speakerId === v.speakerId)) voices.splice(i, 1);
        }
        return { inserted, updated, unavailable: 0 };
      },
    };
    const uc = new SyncUC.SyncHttpTtsCatalogUseCase(syncRead);
    const repo = new HTT.HttpTtsRepositoryImpl(dao, vdao, uc);
    const mkTts = (id: number, name: string) => ({ id, name, url: 'u' + id, contentType: null, concurrentRate: '0', loginUrl: null, loginUi: null, header: null, jsLib: null, enabledCookieJar: false, loginCheckJs: null, speed: null, synthesisThreadCount: 1, lastUpdateTime: 1 });
    const draft = new RAT.HttpTtsCatalogDraft();
    const sp1 = new RAT.HttpTtsSpeakerDraft(); sp1.speakerName = '音一'; sp1.toneID = 't1'; sp1.tags = ['女'];
    const sp2 = new RAT.HttpTtsSpeakerDraft(); sp2.speakerName = '音二'; sp2.toneID = 't2'; sp2.tags = [];
    draft.speakers = [sp1, sp2];
    await repo.importWithCatalogs([new HTTPORT.HttpTtsSourceCatalogEntry(mkTts(7, '引擎七'), draft)]); // 上游 :50 同一事务
    const all = await repo.getAll();
    const syncAll = repo.getAllSync(); // C 类：写后快照
    const syncName = repo.getNameSync(7);
    const catalogVoices = voices.filter((v) => v.managedBy === 'http_source_catalog');
    const exported = await repo.exportJson(); // 上游 :62 只传目录
    const exportedHasSpeakers = exported.includes('speakersJson') && exported.includes('音一');
    const snap = await repo.backupSnapshot(); // 上游 :74 ENGINE_HTTP 过滤
    const draft2 = new RAT.HttpTtsCatalogDraft();
    const sp3 = new RAT.HttpTtsSpeakerDraft(); sp3.speakerName = '音三'; sp3.toneID = 't3'; sp3.tags = [];
    draft2.speakers = [sp3];
    await repo.restore([new HTTPORT.HttpTtsSourceCatalogEntry(mkTts(8, '引擎八'), draft2)], null); // 上游 :81
    const afterRestore = (await repo.getAll()).map((t) => t.id).join(',');
    await repo.deleteById(7); // 上游 :37 先删目录音色行再删源
    const voicesFor7 = voices.filter((v) => v.engineId === '7').length;
    out.push(
      { scenario: '37 HttpTts importWithCatalogs 事务导入', pages: [{ text: all.map((t) => t.id + ':' + t.name).join(',') }] },
      { scenario: '38 HttpTts getAllSync 写后快照（C 类）', pages: [{ text: syncAll.map((t) => t.id).join(',') + '/' + String(syncName) }] },
      { scenario: '39 HttpTts 目录同步按引擎落表', pages: [{ text: String(catalogVoices.length) }] },
      { scenario: '40 HttpTts exportJson 只传目录', pages: [{ text: String(exportedHasSpeakers) }] },
      { scenario: '41 HttpTts backupSnapshot ENGINE_HTTP 过滤', pages: [{ text: snap.sources.length + '/' + snap.voices.length }] },
      { scenario: '42 HttpTts restore 幂等重建', pages: [{ text: afterRestore }] },
      { scenario: '43 HttpTts deleteById 先删目录再删源', pages: [{ text: String(voicesFor7) }] },
    );
  }

  // ============ SyncHttpTtsCatalogUseCase（上游 domain/usecase/SyncHttpTtsCatalogUseCase.kt:30-55） ============
  {
    const seen: string[] = [];
    const syncRead = {
      invoke: async (entries: unknown[]) => { seen.push(entries.length + ':' + ((entries[0] as { managedBy: string }) ? (entries[0] as { managedBy: string }).managedBy : '-')); return { inserted: entries.length, updated: 0, unavailable: 0 }; },
    };
    const uc = new SyncUC.SyncHttpTtsCatalogUseCase(syncRead);
    const empty = new RAT.HttpTtsCatalogDraft();
    const r0 = await uc.invoke('9', empty, 0); // 上游 :38 speakers 空 → (0,0,0) 不清空
    const d = new RAT.HttpTtsCatalogDraft();
    const sp = new RAT.HttpTtsSpeakerDraft(); sp.speakerName = '音'; sp.toneID = 't'; sp.tags = ['a', 'b'];
    d.speakers = [sp]; d.emotions = [];
    await uc.invoke('9', d, 5);
    out.push(
      { scenario: '44 SyncHttpTtsCatalog 空目录不清空', pages: [{ text: r0.inserted + '/' + r0.updated + '/' + r0.unavailable }] },
      { scenario: '45 SyncHttpTtsCatalog tags JSON 化', pages: [{ text: seen.join('|') }] },
    );
  }


  // ============ 波 2：BookGroupRepositoryImpl（上游 BookGroupRepository.kt:9-56） ============
  {
    const rows: Record<string, unknown>[] = [];
    const dao = fakeDao([], {
      queryAll: async () => rows.slice(),
      querySelect: async () => rows.filter((r) => r.groupName !== '隐藏组'),
      queryShow: async () => rows.filter((r) => r.show),
      updateAll: async (rs: unknown[]) => { for (const r of rs) { const i = rows.findIndex((x) => x.groupId === (r as { groupId: number }).groupId); if (i >= 0) rows[i] = { ...(r as Record<string, unknown>) }; } },
      insertAll: async (rs: unknown[]) => { for (const r of rs) rows.push({ ...(r as Record<string, unknown>) }); },
      deleteRange: async (rs: unknown[]) => { for (const r of rs) { const i = rows.findIndex((x) => x.groupId === (r as { groupId: number }).groupId); if (i >= 0) rows.splice(i, 1); } },
      getUnusedId: async () => { const sum = rows.reduce((acc, r) => acc + (r.groupId as number), 0); let id = 1; while ((sum & id) !== 0) id <<= 1; return id; },
      maxOrder: async () => rows.length === 0 ? 0 : Math.max(...rows.map((r) => r.order as number)),
      getByID: async (id: number) => rows.find((r) => r.groupId === id) ?? null,
      idsSum: async () => rows.reduce((acc, r) => acc + (r.groupId as number), 0),
      getGroupNames: async (id: number) => rows.filter((r) => (r.groupId as number) > 0 && ((r.groupId as number) & id) > 0).map((r) => r.groupName as string),
      clearCover: async (gid: number) => { for (const r of rows) if (r.groupId === gid) r.cover = null; },
      isInRules: (id: number) => (id & 3) !== 0,
    });
    const repo = new W2BG.BookGroupRepositoryImpl(dao);
    const mk = (gid: number, name: string, order: number, show: boolean) => ({ groupId: gid, groupName: name, cover: 'x', order, enableRefresh: true, show, bookSort: -1, isPrivate: false });
    await repo.insert([mk(1, '全部书籍', 0, true), mk(2, '科幻', 1, true), mk(4, '隐藏组', 2, false)]);
    const unused = await repo.getUnusedId(); // 上游 DAO 默认方法 idsSum 位算法（sum=7 → 8）
    await repo.update([mk(1, '全部书籍', 0, true)]);
    await repo.clearCover(2);
    const hit = await repo.getByID(2);
    const miss = await repo.getByID(99);
    const names = await repo.getGroupNames(3);
    const inRules = repo.isInRules(1);
    const sel = await repo.flowSelect();
    const shown = await repo.flowShow();
    const maxOrder = await repo.getMaxOrder();
    const idsSum = await repo.getIdsSum();
    await repo.delete([mk(4, '隐藏组', 2, false)]);
    out.push(
      { scenario: '46 BookGroup flowAll/flowSelect/flowShow', pages: [{ text: (await repo.flowAll()).length + '/' + sel.length + '/' + shown.length }] },
      { scenario: '47 BookGroup getUnusedId 位算法', pages: [{ text: 'sum=7 -> ' + unused }] },
      { scenario: '48 BookGroup getByID 命中与未命中', pages: [{ text: (hit !== null ? hit.groupName : 'null') + '/' + (miss === null ? 'null' : 'hit') }] },
      { scenario: '49 BookGroup getGroupNames 位与命中', pages: [{ text: names.join(',') + ';' + String(inRules) }] },
      { scenario: '50 BookGroup getMaxOrder/getIdsSum/clearCover', pages: [{ text: maxOrder + '/' + idsSum + '/' + String((await repo.getByID(2)).cover === null) }] },
      { scenario: '51 BookGroup insert/update/delete 转发', pages: [{ text: String(rows.length) }] },
    );
  }

  // ============ 波 2：BookshelfRepositoryImpl（上游 BookshelfRepository.kt:8-51；纯排序计算） ============
  {
    const repo = new W2BS.BookshelfRepositoryImpl();
    const mkItem = (name: string, author: string, latest: number, dur: number, order: number) => ({ name, author, latestChapterTime: latest, durChapterTime: dur, order });
    const mkGroup = (bookSort: number) => ({ groupId: 1, groupName: 'g', cover: null, order: 0, enableRefresh: true, show: true, bookSort, isPrivate: false });
    const items = [
      mkItem('书甲', '作者A', 500, 100, 3),
      mkItem('书乙', '作者B', 900, 200, 1),
      mkItem('书丙', '作者C', 700, 300, 2),
    ];
    const byLatest = repo.sortBooks(items.map((i) => ({ ...i })), null, 1, 0).map((b) => b.name).join(',');
    const byLatestDesc = repo.sortBooks(items.map((i) => ({ ...i })), null, 1, 1).map((b) => b.name).join(',');
    const byCustom = repo.sortBooks(items.map((i) => ({ ...i })), null, 3, 0).map((b) => b.name).join(',');
    const byDualDesc = repo.sortBooks(items.map((i) => ({ ...i })), mkGroup(4), 0, 1).map((b) => b.name).join(',');
    const byGroupOverride = repo.sortBooks(items.map((i) => ({ ...i })), mkGroup(3), 1, 0).map((b) => b.name).join(',');
    out.push(
      { scenario: '52 Bookshelf sortBooks 最新章节时间（升降）', pages: [{ text: byLatest + ' | ' + byLatestDesc }] },
      { scenario: '53 Bookshelf sortBooks 自定义 order', pages: [{ text: byCustom }] },
      { scenario: '54 Bookshelf sortBooks 组覆盖 bookSort', pages: [{ text: byGroupOverride }] },
      { scenario: '55 Bookshelf sortBooks 双时间取大（降序）', pages: [{ text: byDualDesc }] },
    );
  }

  // ============ 波 2：RssArticleRepositoryImpl（上游 RssArticleRepository.kt:9-33） ============
  {
    const rows: Record<string, unknown>[] = [];
    const dao = fakeDao([], {
      getByLink: async (o: string, l: string) => rows.find((r) => r.origin === o && r.link === l) ?? null,
      insert: async (a: unknown) => { rows.push({ ...(a as Record<string, unknown>) }); },
      append: async (a: unknown) => { const r = a as { origin: string; link: string }; if (!rows.some((x) => x.origin === r.origin && x.link === r.link)) rows.push({ ...r }); },
      clearOld: async (o: string, s: string, order: number) => { for (let i = rows.length - 1; i >= 0; i--) if (rows[i].origin === o && rows[i].sort === s && (rows[i].order as number) < order) rows.splice(i, 1); },
      delete: async (o: string) => { for (let i = rows.length - 1; i >= 0; i--) if (rows[i].origin === o) rows.splice(i, 1); },
    });
    const repo = new W2RA.RssArticleRepositoryImpl(dao);
    const mk = (origin: string, link: string, sort: string, order: number) => ({ origin, link, sort, order, title: 't-' + link });
    await repo.insert([mk('o1', 'l1', 's', 10), mk('o1', 'l2', 's', 20)]);
    await repo.append([mk('o1', 'l1', 's', 10), mk('o1', 'l3', 's', 30)]); // IGNORE：l1 不重复
    const hit = await repo.findByLink('o1', 'l2');
    const miss = await repo.findByLink('o1', 'zz');
    await repo.clearOld('o1', 's', 20);
    const afterClear = rows.map((r) => r.link).join(',');
    await repo.deleteByOrigin('o1');
    out.push(
      { scenario: '56 RssArticle findByLink 命中与未命中', pages: [{ text: (hit !== null ? hit.link : 'null') + '/' + (miss === null ? 'null' : 'hit') }] },
      { scenario: '57 RssArticle insert/append REPLACE与IGNORE', pages: [{ text: String(rows.length) }] },
      { scenario: '58 RssArticle clearOld order 阈值', pages: [{ text: afterClear }] },
      { scenario: '59 RssArticle deleteByOrigin', pages: [{ text: String(rows.length) }] },
    );
  }

  // ============ 波 2：RssFavoriteRepositoryImpl（上游 RssFavoriteRepository.kt:8-21） ============
  {
    const rows: Record<string, unknown>[] = [];
    const dao = fakeDao([], {
      flowGroups: async () => { const seen: string[] = []; for (const r of rows) if (r.group && !seen.includes(r.group as string)) seen.push(r.group as string); return seen; },
      liveAll: async () => rows.slice(),
      flowByGroup: async (g: string) => rows.filter((r) => r.group === g),
      get: async (o: string, l: string) => rows.find((r) => r.origin === o && r.link === l) ?? null,
      insert: async (s: unknown) => { rows.push({ ...(s as Record<string, unknown>) }); },
      update: async (s: unknown) => { const i = rows.findIndex((x) => x.origin === (s as { origin: string }).origin && x.link === (s as { link: string }).link); if (i >= 0) rows[i] = { ...(s as Record<string, unknown>) }; },
      delete: async (o: string, l: string) => { const i = rows.findIndex((x) => x.origin === o && x.link === l); if (i >= 0) rows.splice(i, 1); },
      deleteByGroup: async (g: string) => { for (let i = rows.length - 1; i >= 0; i--) if (rows[i].group === g) rows.splice(i, 1); },
      deleteAll: async () => { rows.length = 0; },
    });
    const repo = new W2RF.RssFavoriteRepositoryImpl(dao);
    const mk = (origin: string, link: string, group: string) => ({ origin, link, group, title: 't' });
    await repo.insert(mk('o1', 'l1', 'G1'));
    await repo.insert(mk('o2', 'l2', 'G2'));
    const hit = await repo.find('o1', 'l1');
    const miss = await repo.find('o9', 'zz');
    await repo.update({ ...mk('o2', 'l2', 'G9') });
    const groups = await repo.observeGroups();
    const inG9 = await repo.observeGroup('G9');
    await repo.deleteGroup('G1');
    const after = await repo.observeAll();
    await repo.deleteAll();
    out.push(
      { scenario: '60 RssFavorite find 命中与未命中', pages: [{ text: (hit !== null ? hit.group : 'null') + '/' + (miss === null ? 'null' : 'hit') }] },
      { scenario: '61 RssFavorite observeGroups 去重', pages: [{ text: groups.join(',') }] },
      { scenario: '62 RssFavorite observeGroup/update 分组迁移', pages: [{ text: String(inG9.length) }] },
      { scenario: '63 RssFavorite deleteGroup/deleteAll', pages: [{ text: String((await repo.observeAll()).length) + ';' + String(after.length) }] },
    );
  }

  // ============ 波 2：RssReadRecordRepositoryImpl（上游 RssReadRecordRepository.kt:8-23） ============
  {
    const rows: Record<string, unknown>[] = [];
    const dao = fakeDao([], {
      insertRecord: async (r: unknown) => { const x = r as { origin: string; link: string; readTime: number }; if (!rows.some((y) => y.origin === x.origin && y.link === x.link && y.readTime === x.readTime)) rows.push({ ...x }); },
      getRecords: async () => rows.slice().sort((x, y) => (y.readTime as number) - (x.readTime as number)),
      count: async () => rows.length,
      deleteAllRecord: async () => { rows.length = 0; },
    });
    const repo = new W2RR.RssReadRecordRepositoryImpl(dao);
    const mk = (origin: string, link: string, t: number) => ({ origin, link, readTime: t });
    await repo.insert(mk('o1', 'l1', 300));
    await repo.insert(mk('o1', 'l2', 100));
    const all = await repo.getAll();
    const count = await repo.count(); // 本波 DAO 补面（上游 countRecords）收口
    await repo.deleteAll();
    out.push(
      { scenario: '64 RssReadRecord getAll 按时间倒序', pages: [{ text: all.map((r) => r.link).join(',') }] },
      { scenario: '65 RssReadRecord count 收口', pages: [{ text: String(count) }] },
      { scenario: '66 RssReadRecord insert IGNORE/deleteAll', pages: [{ text: String((await repo.getAll()).length) }] },
      { scenario: '67 RssReadRecord insert 后 count 再证', pages: [{ text: String(rows.length) }] },
    );
  }

  // ============ 波 2：HighlightTagRuleRepositoryImpl（上游 HighlightTagRuleRepository.kt:9-75） ============
  {
    const rows: Record<string, unknown>[] = [];
    const dao = fakeDao([], {
      flowAll: async () => rows.slice(),
      getEnabled: async () => rows.filter((r) => r.enabled),
      getById: async (id: number) => rows.find((r) => r.id === id) ?? null,
      getByIds: async (ids: Set<number>) => rows.filter((r) => ids.has(r.id as number)),
      insert: async (rs: unknown[]) => { for (const r of rs) rows.push({ ...(r as Record<string, unknown>) }); },
      update: async (rs: unknown[]) => { for (const r of rs) { const i = rows.findIndex((x) => x.id === (r as { id: number }).id); if (i >= 0) rows[i] = { ...(r as Record<string, unknown>) }; } },
      delete: async (rs: unknown[]) => { for (const r of rs) { const i = rows.findIndex((x) => x.id === (r as { id: number }).id); if (i >= 0) rows.splice(i, 1); } },
    });
    const repo = new W2HT.HighlightTagRuleRepositoryImpl(dao);
    const mk = (id: number, title: string, en: boolean, order: number) => ({ id, title, pattern: 'p' + id, enabled: en, order });
    await repo.insert([mk(1, '甲', true, 1), mk(2, '乙', false, 2), mk(3, '丙', true, 0)]);
    const hit = await repo.findById(2);
    const miss = await repo.findById(99);
    await repo.enableByIds(new Set([2])); // 上游：先查→copy(enabled=true)→update
    await repo.disableByIds(new Set([1]));
    const enabled = await repo.getEnabled();
    await repo.moveOrder([mk(3, '丙', true, 9), mk(2, '乙', true, 9), mk(1, '甲', true, 9)]); // 0 基
    const afterMove = await repo.flowAll();
    await repo.deleteByIds(new Set([3]));
    out.push(
      { scenario: '68 HighlightTagRule findById 命中与未命中', pages: [{ text: (hit !== null ? hit.title : 'null') + '/' + (miss === null ? 'null' : 'hit') }] },
      { scenario: '69 HighlightTagRule enable/disableByIds 先查再写', pages: [{ text: enabled.map((r) => r.title).join(',') }] },
      { scenario: '70 HighlightTagRule moveOrder 0 基', pages: [{ text: afterMove.map((r) => r.id + ':' + r.order).join(',') }] },
      { scenario: '71 HighlightTagRule deleteByIds 先查再删', pages: [{ text: String(rows.length) }] },
    );
  }

  // ============ 波 2：ChapterSpeechRepositoryImpl（上游 ChapterSpeechRepository.kt:16-130） ============
  {
    const analyses: Record<string, unknown>[] = [];
    const segments = new Map<string, Record<string, unknown>[]>();
    const dao = fakeDao([], {
      getAnalysis: async (u: string, ci: number, hash: string, rv: string) => analyses.find((a) => a.bookUrl === u && a.chapterIndex === ci && a.contentHash === hash && a.resolverVersion === rv) ?? null,
      upsertAnalysis: async (a: unknown) => { const i = analyses.findIndex((x) => x.id === (a as { id: string }).id); if (i >= 0) analyses[i] = { ...(a as Record<string, unknown>) }; else analyses.push({ ...(a as Record<string, unknown>) }); },
      saveAnalysis: async (a: unknown, es: unknown[]) => { const i = analyses.findIndex((x) => x.id === (a as { id: string }).id); if (i >= 0) analyses[i] = { ...(a as Record<string, unknown>) }; else analyses.push({ ...(a as Record<string, unknown>) }); segments.set((a as { id: string }).id, es.map((e) => ({ ...(e as Record<string, unknown>) }))); },
      getSegments: async (aid: string) => (segments.get(aid) ?? []).slice(),
      replaceSegments: async (aid: string, es: unknown[]) => { segments.set(aid, es.map((e) => ({ ...(e as Record<string, unknown>) }))); },
      deleteChapter: async (u: string, ci: number) => { for (let i = analyses.length - 1; i >= 0; i--) if (analyses[i].bookUrl === u && analyses[i].chapterIndex === ci) { segments.delete(analyses[i].id as string); analyses.splice(i, 1); } },
    });
    const repo = new W2CS.ChapterSpeechRepositoryImpl(dao);
    const mkA = (id: string, u: string, ci: number) => { const a = new RAT.ChapterSpeechAnalysis(); a.id = id; a.bookUrl = u; a.chapterIndex = ci; a.contentHash = 'h' + ci; a.resolverVersion = 'v1'; a.characterRevision = 'r1'; a.status = RAT.SpeechAnalysisStatus.Pending; a.error = ''; a.createdAt = 1; a.updatedAt = 1; return a; };
    const mkSeg = (id: string, aid: string, u: string, ci: number, pi: number) => { const s = new RAT.ChapterSpeechSegment(); s.id = id; s.analysisId = aid; s.bookUrl = u; s.chapterIndex = ci; s.paragraphIndex = pi; s.start = pi * 10; s.end = pi * 10 + 5; s.chapterPosition = pi; s.text = 't' + pi; s.roleType = RAT.SpeechRoleType.Narration; s.characterId = null; s.characterName = ''; s.emotion = ''; s.confidence = 0; s.source = RAT.SpeechResolutionSource.Rule; s.userLocked = false; s.createdAt = 1; s.updatedAt = 1; return s; };
    await repo.upsertAnalysis(mkA('a1', 'u1', 0));
    const got = await repo.getAnalysis('u1', 0, 'h0', 'v1');
    const miss = await repo.getAnalysis('u1', 9, 'h9', 'v1');
    await repo.saveAnalysis(mkA('a1', 'u1', 0), [mkSeg('s1', 'a1', 'u1', 0, 0)]);
    const badSave = await repo.saveAnalysis(mkA('a1', 'u1', 0), [mkSeg('sx', 'OTHER', 'u1', 0, 1)]).then(() => 'no-throw').catch(() => 'throw');
    const segs = await repo.getSegments('a1');
    await repo.replaceSegments('a1', [mkSeg('s2', 'a1', 'u1', 0, 0), mkSeg('s3', 'a1', 'u1', 0, 1)]);
    const afterReplace = (await repo.getSegments('a1')).length;
    await repo.deleteChapter('u1', 0);
    out.push(
      { scenario: '72 ChapterSpeech getAnalysis 命中与未命中', pages: [{ text: (got !== null ? got.id : 'null') + '/' + (miss === null ? 'null' : 'hit') }] },
      { scenario: '73 ChapterSpeech saveAnalysis 同 analysis 校验', pages: [{ text: segs.length + '/' + badSave }] },
      { scenario: '74 ChapterSpeech replaceSegments 整段替换', pages: [{ text: String(afterReplace) }] },
      { scenario: '75 ChapterSpeech deleteChapter 级联', pages: [{ text: String(analyses.length) }] },
    );
  }

  // ============ 波 2：HomepageModulesRepositoryImpl（上游 HomepageModulesRepository.kt:11-98） ============
  {
    const modules: Record<string, unknown>[] = [];
    const sets: Record<string, unknown>[] = [];
    const dao = fakeDao([], {
      flowEnabled: async () => modules.filter((m) => m.isEnabled),
      flowAll: async () => modules.slice(),
      flowBySource: async (u: string) => modules.filter((m) => m.sourceUrl === u),
      getById: async (id: string) => modules.find((m) => m.id === id) ?? null,
      upsertAll: async (es: unknown[]) => { for (const e of es) { const i = modules.findIndex((m) => m.id === (e as { id: string }).id); if (i >= 0) modules[i] = { ...(e as Record<string, unknown>) }; else modules.push({ ...(e as Record<string, unknown>) }); } },
      setEnabled: async (id: string, en: boolean) => { const m = modules.find((x) => x.id === id); if (m) m.isEnabled = en; },
      setSortOrder: async (id: string, o: number) => { const m = modules.find((x) => x.id === id); if (m) m.sortOrder = o; },
      batchSetSortOrders: async (orders: Map<string, number>) => { orders.forEach((o, id) => { const m = modules.find((x) => x.id === id); if (m) m.sortOrder = o; }); },
      setCustomSetId: async (id: string, sid: string | null) => { const m = modules.find((x) => x.id === id); if (m) m.customSetId = sid; },
      setCustomSetTitle: async (id: string, t: string | null) => { const m = modules.find((x) => x.id === id); if (m) m.customSetTitle = t; },
      delete: async (id: string) => { const i = modules.findIndex((m) => m.id === id); if (i >= 0) modules.splice(i, 1); },
      deleteStale: async (u: string, ids: string[]) => { for (let i = modules.length - 1; i >= 0; i--) if (modules[i].sourceUrl === u && !ids.includes(modules[i].id as string)) modules.splice(i, 1); },
      flowAll: async () => sets.slice(),
      getById: async (id: string) => sets.find((s) => s.id === id) ?? null,
      upsert: async (s: unknown) => { const i = sets.findIndex((x) => x.id === (s as { id: string }).id); if (i >= 0) sets[i] = { ...(s as Record<string, unknown>) }; else sets.push({ ...(s as Record<string, unknown>) }); },
      setSortOrder: async (id: string, o: number) => { const s = sets.find((x) => x.id === id); if (s) s.sortOrder = o; },
      rename: async (id: string, nm: string) => { const s = sets.find((x) => x.id === id); if (s) s.name = nm; },
      delete: async (id: string) => { const i = sets.findIndex((x) => x.id === id); if (i >= 0) sets.splice(i, 1); },
      deleteByCustomSetId: async (sid: string) => { for (let i = modules.length - 1; i >= 0; i--) if (modules[i].customSetId === sid) modules.splice(i, 1); },
    });
    const repo = new W2HM.HomepageModulesRepositoryImpl(dao, dao);
    const mkM = (id: string, u: string, en: boolean, so: number, sid: string | null) => ({ id, sourceUrl: u, moduleKey: 'k' + id, type: 0, title: 'T' + id, customTitle: '', customSetTitle: '', args: '', layoutConfig: '', url: '', isEnabled: en, customSetId: sid, isUserCreated: false, sortOrder: so, sourceJsonHash: '', syncedAt: 0 });
    await repo.upsertAll([mkM('m1', 'u1', true, 2, null), mkM('m2', 'u1', false, 1, null)]);
    const enabled = await repo.flowEnabled();
    const bySource = await repo.flowBySource('u1');
    await repo.setSortOrder('m1', 0);
    await repo.batchSetSortOrders(new Map([['m1', 5], ['m2', 6]]));
    const orders = (await repo.flowAll()).map((m) => m.sortOrder).join(',');
    const set = await repo.createCustomSet('我的集合');
    await repo.upsertCustomSet(set);
    await repo.renameCustomSet(set.id, '改名集合');
    await repo.setCustomSetId('m1', set.id);
    const setsAfter = await repo.flowCustomSets();
    await repo.deleteCustomSet(set.id); // 先删集合下模块再删集合
    out.push(
      { scenario: '76 HomepageModules flowEnabled 过滤', pages: [{ text: String(enabled.length) }] },
      { scenario: '77 HomepageModules flowBySource', pages: [{ text: String(bySource.length) }] },
      { scenario: '78 HomepageModules batchSetSortOrders', pages: [{ text: orders }] },
      { scenario: '79 HomepageModules create/rename customSet', pages: [{ text: setsAfter.map((s) => s.name).join(',') }] },
      { scenario: '80 HomepageModules deleteCustomSet 级联', pages: [{ text: String(modules.length) + '/' + String(sets.length) }] },
    );
  }

  // ============ 波 2：DatabaseMaintenanceRepositoryImpl（上游 DatabaseMaintenanceRepository.kt:6-12） ============
  {
    const repo = new W2DM.DatabaseMaintenanceRepositoryImpl();
    await repo.shrink();
    out.push(
      { scenario: '81 DatabaseMaintenance shrink VACUUM', pages: [{ text: W2APP.AppDatabase.executedSql.join(',') }] },
      { scenario: '82 DatabaseMaintenance gateway 双实现', pages: [{ text: String(typeof repo.shrink === 'function') }] },
    );
  }
  const target = join(REPO, 'out', 'case', 'repoimpl-wave1', 'actual.json');
  mkdirSync(join(REPO, 'out', 'case', 'repoimpl-wave1'), { recursive: true });
  writeFileSync(target, JSON.stringify(out, null, 2) + '\n');
  process.stdout.write(JSON.stringify({ ok: true, scenarios: out.length, target }) + '\n');
}

await main();
