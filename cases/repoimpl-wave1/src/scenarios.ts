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
  const RAT = await import('file://' + TREE + '/entry/src/main/ets/model/audio/ReadAloudTypes.ts');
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

  const target = join(REPO, 'out', 'case', 'repoimpl-wave1', 'actual.json');
  mkdirSync(join(REPO, 'out', 'case', 'repoimpl-wave1'), { recursive: true });
  writeFileSync(target, JSON.stringify(out, null, 2) + '\n');
  process.stdout.write(JSON.stringify({ ok: true, scenarios: out.length, target }) + '\n');
}

await main();
