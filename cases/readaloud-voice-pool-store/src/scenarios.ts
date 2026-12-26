// cases/readaloud-voice-pool-store/src/scenarios.ts —— stages[1]：14 场景重放。
import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = join(fileURLToPath(import.meta.url), '..');
const REPO = join(HERE, '..', '..', '..');
const TREE = join(HERE, '..', '.tmp', 'tree');
type Scenario = { scenario: string; pages: { text: string }[] };

async function main(): Promise<void> {
  const ets = 'file://' + TREE + '/entry/src/main/ets';
  const STORE = await import(ets + '/help/readaloud/cast/VoicePoolStore.ts');
  const TRANSFER = await import(ets + '/help/readaloud/cast/VoicePoolTransfer.ts');
  const out: Scenario[] = [];
  const ctx_store = null as never;

  // 内存 DAO 面（上游 appDb 的等价替身）
  function makeDao() {
    const pools: Record<string, Object>[] = [];
    const groups: Record<string, Object>[] = [];
    const members: Record<string, Object>[] = [];
    return { pools, groups, members };
  }

  // 假 DAO 构造（VoicePoolDao + ReadAloudVoiceDao + CloudTtsEngineDao + HttpTTSDao + CastCharacterDao + ChapterRoleAssignmentDao + BookDao + PrefsPort）
  function makeContext(dao: ReturnType<typeof makeDao>) {
    const voices: Record<string, Object>[] = [];
    const cloudEngines: Record<string, Object>[] = [];
    const httpTtsList: Record<string, Object>[] = [];
    const castCharacters: Record<string, Object>[] = [];
    const roleAssignments: Record<string, Object>[] = [];
    const books: Record<string, Object>[] = [];
    const prefs = new Map<string, boolean>();
    const store = new STORE.VoicePoolStore(
      {
        getAll: async () => dao.pools,
        getEnabled: async () => dao.pools.filter((p) => p.enabled),
        getByName: async (name: string) => dao.pools.find((p) => p.name === name) ?? null,
        insertIgnore: async (p: Record<string, Object>) => { if (!dao.pools.some((q) => q.id === p.id)) dao.pools.push(p); return 0; },
        insert: async (p: Record<string, Object>) => { dao.pools.push(p); },
        update: async (p: Record<string, Object>) => { const i = dao.pools.findIndex((q) => q.id === p.id); if (i >= 0) dao.pools[i] = p; },
        deleteById: async (id: string) => { const i = dao.pools.findIndex((p) => p.id === id); if (i >= 0) dao.pools.splice(i, 1); },
        getAllMembers: async () => dao.members,
        getMembers: async (poolId: string) => dao.members.filter((m) => m.poolId === poolId),
        insertMembers: async (ms: Record<string, Object>[]) => { for (const m of ms) { if (!dao.members.some((q) => q.poolId === m.poolId && q.voiceId === m.voiceId)) dao.members.push(m); } },
        removeMembers: async (poolId: string, voiceIds: string[]) => { for (const vid of voiceIds) { const i = dao.members.findIndex((m) => m.poolId === poolId && m.voiceId === vid); if (i >= 0) dao.members.splice(i, 1); } },
        clearMembers: async (poolId: string) => { for (let i = dao.members.length - 1; i >= 0; i--) { if (dao.members[i].poolId === poolId) dao.members.splice(i, 1); } }
        ,setMemberEnabled: async (poolId: string, voiceId: string, enabled: boolean) => { for (const m of dao.members) { if (m.poolId === poolId && m.voiceId === voiceId) m.enabled = enabled; } }
        ,setMembers: async function(poolId: string, voiceIds: string[] | Set<string>) {
          if (voiceIds instanceof Set) { voiceIds = Array.from(voiceIds); }
          const current = dao.members.filter((m) => m.poolId === poolId).map((m) => m.voiceId);
          const toAdd = voiceIds.filter((v: string) => !current.includes(v));
          const toRemove = current.filter((v: string) => !voiceIds.includes(v));
          for (const v of toRemove) { const i = dao.members.findIndex((m) => m.poolId === poolId && m.voiceId === v); if (i >= 0) dao.members.splice(i, 1); }
          for (const v of toAdd) { dao.members.push({ poolId, voiceId: v, enabled: true }); }
        },
        getGroups: async () => dao.groups,
        getGroup: async (id: string) => dao.groups.find((g) => g.id === id) ?? null,
        getGroupByName: async (parentId: string, name: string) => dao.groups.find((g) => g.parentId === parentId && g.name === name) ?? null,
        insertGroup: async (g: Record<string, Object>) => { dao.groups.push(g); },
        updateGroups: async (gs: Record<string, Object>[]) => { for (const g of gs) { const i = dao.groups.findIndex((q) => q.id === g.id); if (i >= 0) dao.groups[i] = g; } },
        setGroupEnabled: async (id: string, enabled: boolean) => { for (const g of dao.groups) { if (g.id === id) g.enabled = enabled; } },
        deleteGroupById: async (id: string) => { const i = dao.groups.findIndex((g) => g.id === id); if (i >= 0) dao.groups.splice(i, 1); },
        setGroupParent: async (id: string, parentId: string, now: number) => { for (const g of dao.groups) { if (g.id === id) { g.parentId = parentId; g.updatedAt = now; } } },
        setPoolSlot: async (id: string, groupId: string, order: number, now: number) => { for (const p of dao.pools) { if (p.id === id) { p.groupId = groupId; p.order = order; p.updatedAt = now; } } },
        updatePools: async (ps: Record<string, Object>[]) => { for (const p of ps) { const i = dao.pools.findIndex((q) => q.id === p.id); if (i >= 0) dao.pools[i] = p; } },
        saveSlots: async function(poolSlots: Array<{id: string; slot: {first: string; second: number}}>, groupSlots: Array<{id: string; slot: {first: string; second: number}}>, now: number) {
          for (const s of poolSlots) { await (this as any).setPoolSlot(s.id, s.slot.first, s.slot.second, now); }
          for (const s of groupSlots) { await (this as any).setGroupParent(s.id, s.slot.first, now); }
        },
      } as never,
      {
        getVoices: async () => voices,
        getEnabledVoices: async () => voices.filter((v) => v.enabled),
        getVoice: async (id: string) => voices.find((v) => v.id === id) ?? null,
        upsertVoice: async (v: Record<string, Object>) => { const i = voices.findIndex((q) => q.id === v.id); if (i >= 0) voices[i] = v; else voices.push(v); },
      } as never,
      { getAll: async () => cloudEngines } as never,
      { getAllSources: async () => httpTtsList } as never,
      { getAllGlobal: async () => castCharacters, getById: async (id: string) => castCharacters.find((c) => c.id === id) ?? null } as never,
      { countByCharacter: async () => roleAssignments.map((r) => ({ characterId: r.characterId, count: r.count ?? 0 })) } as never,
      { getAll: async () => books, getBook: async (url: string) => books.find((b) => b.bookUrl === url) ?? null } as never,
      {
        has: (key: string) => prefs.has(key),
        getBoolean: (key: string, def: boolean) => prefs.get(key) ?? def,
        setBoolean: (key: string, value: boolean) => { prefs.set(key, value); },
      } as never
    );
    return { store, voices, cloudEngines, httpTtsList, castCharacters, roleAssignments, books, dao };
  }

  // 01 种子化：默认 13 池 + prefs 标记
  {
    const ctx = makeContext(makeDao());
    await ctx.store.ensureSeeded();
    const poolNames = ctx.dao.pools.map((p: Record<string, Object>) => p.name).sort().join(',');
    out.push({ scenario: '01 VoicePoolStore 种子化 13 池', pages: [
      { text: String(ctx.dao.pools.length === 13 && poolNames.includes('男童') && poolNames.includes('卡通人物')) },
      { text: String(ctx.dao.pools.length) },
    ] });
  }

  // 02 种子化幂等（重复调用不翻倍）
  {
    const ctx = makeContext(makeDao());
    await ctx.store.ensureSeeded();
    await ctx.store.ensureSeeded();
    out.push({ scenario: '02 种子化幂等', pages: [
      { text: String(ctx.dao.pools.length === 13) },
    ] });
  }

  // 03 listGroups DFS 拉平（带路径）：根建两棵，子挂父，路径 = 父/子
  {
    const ctx = makeContext(makeDao());
    await ctx.store.ensureGroups();
    const gA = await ctx.store.createGroup('根组一', '');
    const parentId = ctx.dao.groups.find((g) => g.name === '根组一').id as string;
    const gB = await ctx.store.createGroup('叶子', parentId);
    const groups = await ctx.store.listGroups();
    const leaf = groups.find((g) => g.name === '叶子');
    out.push({ scenario: '03 listGroups DFS 拉平', pages: [
      { text: String(gA && gB && leaf !== undefined && leaf.path === '根组一/叶子' && leaf.depth === 1) },
    ] });
  }

  // 04 createPool/renamePool/deletePool
  {
    const ctx = makeContext(makeDao());
    await ctx.store.ensureGroups();
    const created = await ctx.store.createPool('测试池', '');
    const renamed = await ctx.store.updatePool(ctx.dao.pools[0].id as string, '测试池改', '');
    const dup = await ctx.store.createPool('测试池改', '');
    out.push({ scenario: '04 池 CRUD', pages: [
      { text: String(created && renamed && !dup) },
    ] });
  }

  // 05 listPools 成员计数（enabled/total）
  {
    const ctx = makeContext(makeDao());
    await ctx.store.ensureSeeded();
    ctx.voices.push({ id: 'v1', displayName: '音一', excluded: false, enabled: true });
    ctx.voices.push({ id: 'v2', displayName: '音二', excluded: false, enabled: true });
    const poolId = ctx.dao.pools.find((p) => p.name === '男童').id as string;
    await ctx.store.setMembers(poolId, new Set(['v1', 'v2']));
    await ctx.store.setMemberEnabled(poolId, 'v1', false);
    const rows = await ctx.store.listPools();
    const target = rows.find((r) => r.name === '男童');
    out.push({ scenario: '05 listPools 成员计数', pages: [
      { text: String(target !== undefined && target.total === 2 && target.enabledCount === 1) },
    ] });
  }

  // 06 voiceEngineNames：system/cloud/http 三路反查
  {
    const ctx = makeContext(makeDao());
    ctx.voices.push({ id: 'sys-v', engineType: 'system', engineId: 'com.sys', speakerId: '', displayName: 'sys-voice', managedBy: 'configured_tts' });
    ctx.voices.push({ id: 'cloud-v', engineType: 'cloud_tts', engineId: 'cloud-1', speakerId: '', displayName: 'cloud-voice', managedBy: 'user' });
    ctx.voices.push({ id: 'http-v', engineType: 'http', engineId: '123', speakerId: '', displayName: 'http-voice', managedBy: 'user' });
    ctx.cloudEngines.push({ id: 'cloud-1', name: '云端引擎一' });
    ctx.httpTtsList.push({ id: 123, name: 'HTTP 引擎一' });
    const map = await ctx.store.voiceEngineNames();
    out.push({ scenario: '06 引擎名三路反查', pages: [
      { text: String(map.get('sys-v') === 'sys-voice' && map.get('cloud-v') === '云端引擎一' && map.get('http-v') === 'HTTP 引擎一') },
    ] });
  }

  // 07 enabledVoiceIdsOfPool：enabled 成员 ∩ enabled 音色
  {
    const ctx = makeContext(makeDao());
    await ctx.store.ensureSeeded();
    ctx.voices.push({ id: 'v1', displayName: 'A', enabled: true });
    ctx.voices.push({ id: 'v2', displayName: 'B', enabled: false });
    const poolId = ctx.dao.pools.find((p) => p.name === '男童').id as string;
    await ctx.store.setMembers(poolId, new Set(['v1', 'v2']));
    const ids = await ctx.store.enabledVoiceIdsOfPool('男童');
    out.push({ scenario: '07 enabledVoiceIdsOfPool 交集', pages: [
      { text: String(ids.length === 1 && ids[0] === 'v1') },
    ] });
  }

  // 08 poolNameOrEmpty：年龄枚举 → 空 / 正常池名 → 保留
  {
    const ctx = makeContext(makeDao());
    const a = ctx.store.poolNameOrEmpty('custom-pool');
    const b = ctx.store.poolNameOrEmpty('child');
    const c = ctx.store.poolNameOrEmpty(null);
    out.push({ scenario: '08 poolNameOrEmpty 四档', pages: [
      { text: String(a === 'custom-pool' && b === '' && c === '') },
    ] });
  }

  // 09 dissolveGroup：子组和池上提
  {
    const ctx = makeContext(makeDao());
    await ctx.store.ensureGroups();
    await ctx.store.createGroup('父', '');
    const parentId = ctx.dao.groups.find((g) => g.name === '父').id as string;
    await ctx.store.createGroup('子', parentId);
    const childId = ctx.dao.groups.find((g) => g.name === '子').id as string;
    await ctx.store.dissolveGroup(childId);
    const child = ctx.dao.groups.find((g) => g.name === '子');
    out.push({ scenario: '09 dissolveGroup 上提', pages: [
      { text: String(child === undefined && ctx.dao.groups.some((g) => g.name === '父' && g.parentId === '')) },
    ] });
  }

  // 10 legacyPoolLabel 映射
  {
    const ctx = makeContext(makeDao());
    const a = ctx.store.legacyPoolLabel('男老年');
    const b = ctx.store.legacyPoolLabel('男童');
    out.push({ scenario: '10 legacyPoolLabel 映射', pages: [
      { text: String(a === '男性老年' && b === '男童') },
    ] });
  }

  // 11 Transfer 自有格式导出/导入 roundtrip
  {
    const ctx = makeContext(makeDao());
    await ctx.store.ensureSeeded();
    ctx.voices.push({ id: 'v-t1', engineType: 'http', engineId: 'e1', speakerId: 'sp1', displayName: '音T1', traitsJson: '[]', emotionCatalogJson: '[]', managedBy: 'user', enabled: true, available: true, excluded: false, revision: 0, createdAt: 0, updatedAt: 0 });
    const poolId = ctx.dao.pools.find((p) => p.name === '男童').id as string;
    await ctx.store.setMembers(poolId, new Set(['v-t1']));
    const transfer = new TRANSFER.VoicePoolTransfer(
      { getAll: async () => ctx.dao.pools, insert: async () => {}, getGroups: async () => ctx.dao.groups, getGroupByName: async () => null, insertGroup: async () => {}, updateGroups: async () => {}, getAllMembers: async () => ctx.dao.members } as never,
      { getVoices: async () => ctx.voices, upsertVoice: async () => {} } as never,
      ctx.store);
    const exported = await transfer.exportJson();
    const parsed = JSON.parse(exported);
    out.push({ scenario: '11 Transfer 自有格式导出', pages: [
      { text: String(parsed.kind === 'legado-voice-pools' && parsed.pools.length === 13 && parsed.voices.length === 1) },
    ] });
  }

  // 12 Transfer parseTtsServer：双层 categoryPath + 音效剔掉
  {
    const transfer = new TRANSFER.VoicePoolTransfer({ getAll: async () => [], insert: async () => {}, getGroups: async () => [], getGroup: async () => null, insertGroup: async () => {}, updateGroups: async () => {}, getAllMembers: async () => [], getMembers: async () => [], insertMembers: async () => {}, setMembers: async () => {} } as never, { getVoices: async () => [], getVoice: async () => null, upsertVoice: async () => {} } as never, ctx_store as never);
    const input = JSON.stringify([
      { group: { id: 'g1', name: '微讯火' }, list: [
        { id: 'v1', displayName: '角色甲', isEnabled: true, categoryPath: '🤝女青年', config: { '#type': 'tts', source: { pluginId: 'com.x', voice: 'voice_x' }, speechRule: { tag: '' } } },
        { id: 'v2', displayName: '音效丙', isEnabled: true, config: { '#type': 'tts', source: { pluginId: 'bendiyinxiao', voice: 'yinxiao_1' } } },
      ] },
    ]);
    const preview = transfer.parseTtsServer(input);
    out.push({ scenario: '12 parseTtsServer categoryPath + 音效剔', pages: [
      { text: String(preview.pools.length === 1 && preview.pools[0].voices.length === 1 && preview.skippedEffects === 1) },
    ] });
  }

  // 13 parseMultiTts 逐行读
  {
    const transfer = new TRANSFER.VoicePoolTransfer({ getAll: async () => [], insert: async () => {}, getGroups: async () => [], getGroup: async () => null, insertGroup: async () => {}, updateGroups: async () => {}, getAllMembers: async () => [], getMembers: async () => [], insertMembers: async () => {}, setMembers: async () => {} } as never, { getVoices: async () => [], getVoice: async () => null, upsertVoice: async () => {} } as never, ctx_store as never);
    const yaml = ['男童:', '  - !!org.nobody.multitts.tts.role.VoiceItem', '    activate: true', '    group: ""', '    name: "童声A"', '    value: "xfpingwang_1"'].join('\n');
    const preview = transfer.parseMultiTts(yaml);
    out.push({ scenario: '13 parseMultiTts 逐行读', pages: [
      { text: String(preview.pools.length === 1 && preview.pools[0].voices.length === 1 && preview.pools[0].voices[0].displayName === '童声A') },
    ] });
  }

  // 14 applyTtsServer 落库（speechVoiceId 固定 id 判重）
  {
    const ctx = makeContext(makeDao());
    await ctx.store.ensureGroups();
    const transfer = new TRANSFER.VoicePoolTransfer(
      { getAll: async () => ctx.dao.pools, insert: async (p: Record<string, Object>) => ctx.dao.pools.push(p), getByName: async (n: string) => ctx.dao.pools.find((p) => p.name === n) ?? null, getGroups: async () => ctx.dao.groups, insertGroup: async (g: Record<string, Object>) => ctx.dao.groups.push(g), getGroup: async () => null, updateGroups: async () => {}, getAllMembers: async () => ctx.dao.members, insertMembers: async () => {} } as never,
      { getVoices: async () => ctx.voices, getVoice: async (id: string) => ctx.voices.find((v) => v.id === id) ?? null, upsertVoice: async (v: Record<string, Object>) => ctx.voices.push(v) } as never,
      ctx.store);
    const preview = transfer.parseTtsServer(JSON.stringify([
      { group: { id: 'g1', name: '测试引擎' }, list: [
        { id: 'v1', displayName: 'TTS甲', isEnabled: true, config: { '#type': 'tts', source: { pluginId: 'com.test', voice: 'voice_1' } } },
      ] },
    ]));
    const result = await transfer.applyTtsServer(preview, 'com.test');
    out.push({ scenario: '14 applyTtsServer 落库', pages: [
      { text: String(result.pools === 1 && result.voices === 1 && ctx.voices.length === 1) },
    ] });
  }

  const target = join(REPO, 'out', 'case', 'readaloud-voice-pool-store', 'actual.json');
  mkdirSync(join(REPO, 'out', 'case', 'readaloud-voice-pool-store'), { recursive: true });
  writeFileSync(target, JSON.stringify(out, null, 2) + '\n');
  process.stdout.write(JSON.stringify({ ok: true, scenarios: out.length, target }) + '\n');
}

await main();
