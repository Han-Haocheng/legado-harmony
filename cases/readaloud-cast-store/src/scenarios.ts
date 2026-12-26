// cases/readaloud-cast-store/src/scenarios.ts —— stages[1]：18 场景重放（存储族行为矩阵）。
import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = join(fileURLToPath(import.meta.url), '..');
const REPO = join(HERE, '..', '..', '..');
const TREE = join(HERE, '..', '.tmp', 'tree');
type Scenario = { scenario: string; pages: { text: string }[] };

async function main(): Promise<void> {
  const ets = 'file://' + TREE + '/entry/src/main/ets';
  const MM = await import(ets + '/help/readaloud/cast/CastMemoryMirror.ts');
  const APS = await import(ets + '/help/readaloud/cast/AiCastPresetStore.ts');
  const PICKER = await import(ets + '/help/readaloud/cast/CastVoicePicker.ts');
  const PMIRROR = await import(ets + '/help/readaloud/cast/CastProfileMirror.ts');
  const VES = await import(ets + '/help/readaloud/effect/VoiceEffectStore.ts');
  const BCS = await import(ets + '/help/readaloud/cast/BookCastStore.ts');
  const CAS = await import(ets + '/help/readaloud/cast/CastAssignmentStore.ts');
  const VPS = await import(ets + '/help/readaloud/cast/VoicePoolStore.ts');
  const ENT = {
    Profile: (await import(ets + '/data/entities/BookCharacterProfile.ts')).BookCharacterProfile,
    Cast: (await import(ets + '/data/entities/CastCharacter.ts')).CastCharacter,
    Assignment: (await import(ets + '/data/entities/ChapterRoleAssignment.ts')).ChapterRoleAssignment,
    Memory: (await import(ets + '/data/entities/BookCastMemory.ts')).BookCastMemory,
    Preset: (await import(ets + '/data/entities/VoiceEffectPreset.ts')).VoiceEffectPreset,
  };
  const out: Scenario[] = [];

  // 内存 DAO 面 + Store 装配（与批 2 case 同构造）
  function makeFixture() {
    const profiles: Record<string, Object>[] = [];
    const castRows: Record<string, Object>[] = [];
    const assignments: Record<string, Object>[] = [];
    const memories: Record<string, Object>[] = [];
    const presets: Record<string, Object>[] = [];
    const voicePoolPools: Record<string, Object>[] = [];
    const voicePoolGroups: Record<string, Object>[] = [];
    const voicePoolMembers: Record<string, Object>[] = [];
    const voices: Record<string, Object>[] = [];
    const bindings: Record<string, Object>[] = [];
    const poolPrefs = new Map<string, boolean>();
    const castPrefs = new Map<string, string | number>();
    const profilesByKey = (bookUrl: string, id: string) => profiles.findIndex((p) => p.bookUrl === bookUrl && p.id === id);
    const bookKnowledgeDao = {
      getCharacterProfiles: async (bookUrl: string, _limit: number) => profiles.filter((p) => p.bookUrl === bookUrl),
      getCharacterProfile: async (bookUrl: string, idOrName: string) => profiles.find((p) => p.bookUrl === bookUrl && (p.id === idOrName || p.name === idOrName)) ?? null,
      upsertCharacterProfile: async (p: Record<string, Object>) => {
        const i = profiles.findIndex((q) => q.bookUrl === p.bookUrl && q.id === p.id);
        if (i >= 0) profiles[i] = p; else profiles.push(p);
      },
      deleteCharacterProfile: async (bookUrl: string, id: string) => {
        const i = profiles.findIndex((q) => q.bookUrl === bookUrl && q.id === id);
        if (i >= 0) profiles.splice(i, 1);
      },
      deleteRelationsForCharacter: async (_id: string) => {},
      deleteEventsForCharacter: async (_bookUrl: string, _id: string) => {},
    } as never;
    const bookCastMemoryDao = {
      get: async (bookUrl: string) => memories.find((m) => m.bookUrl === bookUrl) ?? null,
      upsert: async (m: Record<string, Object>) => {
        const i = memories.findIndex((q) => q.bookUrl === m.bookUrl);
        if (i >= 0) memories[i] = m; else memories.push(m);
      },
      delete: async (bookUrl: string) => { const i = memories.findIndex((m) => m.bookUrl === bookUrl); if (i >= 0) memories.splice(i, 1); },
    } as never;
    const castCharacterDao = {
      getByBook: async (bookUrl: string) => castRows.filter((c) => c.bookUrl === bookUrl),
      getById: async (id: string) => castRows.find((c) => c.id === id) ?? null,
      getByName: async (bookUrl: string, name: string) => castRows.filter((c) => c.bookUrl === bookUrl && c.name === name),
      getAllGlobal: async () => castRows.slice(),
      getByNameAndPool: async (bookUrl: string, name: string, poolLabel: string) => castRows.find((c) => c.bookUrl === bookUrl && c.name === name && c.poolLabel === poolLabel) ?? null,
      insertIgnore: async (c: Record<string, Object>) => { if (castRows.some((q) => q.id === c.id)) return 0; castRows.push(c); return 1; },
      update: async (c: Record<string, Object>) => { const i = castRows.findIndex((q) => q.id === c.id); if (i >= 0) castRows[i] = c; },
      setSortOrder: async (id: string, sortOrder: number) => { const c = castRows.find((q) => q.id === id); if (c) c.sortOrder = sortOrder; },
      delete: async (id: string) => { const i = castRows.findIndex((c) => c.id === id); if (i >= 0) castRows.splice(i, 1); },
    } as never;
    const assignmentRows = assignments;
    const chapterRoleAssignmentDao = {
      getForChapter: async (bookUrl: string, chapterIndex: number) => assignmentRows.filter((a) => a.bookUrl === bookUrl && a.chapterIndex === chapterIndex),
      getForBook: async (bookUrl: string) => assignmentRows.filter((a) => a.bookUrl === bookUrl),
      getOne: async (bookUrl: string, chapterIndex: number, ordinal: number) => assignmentRows.find((a) => a.bookUrl === bookUrl && a.chapterIndex === chapterIndex && a.quoteOrdinal === ordinal) ?? null,
      upsert: async (a: Record<string, Object>) => {
        const i = assignmentRows.findIndex((q) => q.bookUrl === a.bookUrl && q.chapterIndex === a.chapterIndex && q.quoteOrdinal === a.quoteOrdinal);
        if (i >= 0) assignmentRows[i] = a; else assignmentRows.push(a);
      },
      updateForCharacter: async (bookUrl: string, characterId: string, name: string, poolLabel: string, now: number) => {
        for (const a of assignmentRows) {
          if (a.bookUrl === bookUrl && a.characterId === characterId) { a.characterName = name; a.voicePoolLabel = poolLabel; a.updatedAt = now; }
        }
      },
      deleteChapter: async (bookUrl: string, chapterIndex: number) => { for (let i = assignmentRows.length - 1; i >= 0; i--) { if (assignmentRows[i].bookUrl === bookUrl && assignmentRows[i].chapterIndex === chapterIndex) assignmentRows.splice(i, 1); } },
      deleteOne: async (bookUrl: string, chapterIndex: number, ordinal: number) => { const i = assignmentRows.findIndex((a) => a.bookUrl === bookUrl && a.chapterIndex === chapterIndex && a.quoteOrdinal === ordinal); if (i >= 0) assignmentRows.splice(i, 1); },
      deleteForCharacter: async (bookUrl: string, characterId: string) => { for (let i = assignmentRows.length - 1; i >= 0; i--) { if (assignmentRows[i].bookUrl === bookUrl && assignmentRows[i].characterId === characterId) assignmentRows.splice(i, 1); } },
      getCastRefsForBook: async (bookUrl: string) => assignmentRows.filter((a) => a.bookUrl === bookUrl && a.characterId !== '').map((a) => ({ characterId: a.characterId, characterName: a.characterName })),
      getLastSeenBefore: async () => [],
      flowAssignedChapters: async (bookUrl: string) => Array.from(new Set(assignmentRows.filter((a) => a.bookUrl === bookUrl).map((a) => a.chapterIndex as number))),
      countByCharacter: async () => [],
    } as never;
    const readAloudVoiceDao = {
      getVoices: async () => voices,
      getEnabledVoices: async () => voices.filter((v) => v.enabled),
      getVoice: async (id: string) => voices.find((v) => v.id === id) ?? null,
      getBinding: async (bookUrl: string, subjectType: string, subjectId: string) => bindings.find((b) => b.bookUrl === bookUrl && b.subjectType === subjectType && b.subjectId === subjectId) ?? null,
      getBindings: async (bookUrl: string) => bindings.filter((b) => b.bookUrl === bookUrl),
      upsertBinding: async (b: Record<string, Object>) => {
        const i = bindings.findIndex((q) => q.bookUrl === b.bookUrl && q.subjectType === b.subjectType && q.subjectId === b.subjectId);
        if (i >= 0) bindings[i] = b; else bindings.push(b);
      },
      deleteBinding: async (b: Record<string, Object>) => { const i = bindings.findIndex((q) => q === b); if (i >= 0) bindings.splice(i, 1); },
    } as never;
    const bookChapterDao = { getChapterList: async () => [], getChapter: async () => null } as never;
    const bookDao = { getAll: async () => [], getBook: async () => null } as never;
    // VoicePoolStore（照批 2 假 DAO 面）
    const voicePoolDao = {
      getAll: async () => voicePoolPools,
      getByName: async (name: string) => voicePoolPools.find((p) => p.name === name) ?? null,
      insertIgnore: async (p: Record<string, Object>) => { if (!voicePoolPools.some((q) => q.id === p.id)) voicePoolPools.push(p); return 0; },
      insert: async (p: Record<string, Object>) => { voicePoolPools.push(p); },
      update: async () => {},
      getAllMembers: async () => voicePoolMembers,
      getMembers: async (poolId: string) => voicePoolMembers.filter((m) => m.poolId === poolId),
      insertMembers: async (ms: Record<string, Object>[]) => { for (const m of ms) { if (!voicePoolMembers.some((q) => q.poolId === m.poolId && q.voiceId === m.voiceId)) voicePoolMembers.push(m); } },
      setMembers: async function(poolId: string, voiceIds: string[] | Set<string>) { if (voiceIds instanceof Set) voiceIds = Array.from(voiceIds); const current = voicePoolMembers.filter((m) => m.poolId === poolId).map((m) => m.voiceId); const toAdd = voiceIds.filter((v: string) => !current.includes(v)); const toRemove = current.filter((v: string) => !voiceIds.includes(v)); for (const v of toRemove) { const i = voicePoolMembers.findIndex((m) => m.poolId === poolId && m.voiceId === v); if (i >= 0) voicePoolMembers.splice(i, 1); } for (const v of toAdd) { voicePoolMembers.push({ poolId, voiceId: v, enabled: true }); } },
      setMemberEnabled: async (poolId: string, voiceId: string, enabled: boolean) => { for (const m of voicePoolMembers) { if (m.poolId === poolId && m.voiceId === voiceId) m.enabled = enabled; } },
      getGroups: async () => voicePoolGroups,
      getGroup: async (id: string) => voicePoolGroups.find((g) => g.id === id) ?? null,
      insertGroup: async (g: Record<string, Object>) => { voicePoolGroups.push(g); },
      updateGroups: async () => {},
      setGroupParent: async () => {},
      setPoolSlot: async () => {},
      updatePools: async () => {},
      saveSlots: async () => {},
      deleteGroupById: async () => {},
      clearMembers: async () => {},
      deleteById: async () => {},
    } as never;
    const voicePoolStore = new VPS.VoicePoolStore(
      voicePoolDao,
      { getVoices: async () => voices, getEnabledVoices: async () => voices.filter((v) => v.enabled), getVoice: async (id: string) => voices.find((v) => v.id === id) ?? null, upsertVoice: async () => {} } as never,
      { getAll: async () => [] } as never,
      { getAllSources: async () => [] } as never,
      { getAllGlobal: async () => castRows, getById: async (id: string) => castRows.find((c) => c.id === id) ?? null } as never,
      { countByCharacter: async () => [] } as never,
      { getAll: async () => [] } as never,
      { has: (k: string) => poolPrefs.has(k), getBoolean: (k: string, d: boolean) => poolPrefs.get(k) ?? d, setBoolean: (k: string, v: boolean) => { poolPrefs.set(k, v); } } as never);
    const presetStore = new APS.AiCastPresetStore(
      bookCastMemoryDao as never,
      { getString: (k: string) => (castPrefs.get(k) as string) ?? null, getInt: (k: string, d: number) => (castPrefs.get(k) as number) ?? d, setString: (k: string, v: string | null) => { if (v === null) castPrefs.delete(k); else castPrefs.set(k, v); }, setInt: (k: string, v: number) => { castPrefs.set(k, v); } } as never);
    const picker = new PICKER.CastVoicePicker(
      castCharacterDao as never, readAloudVoiceDao as never, bookKnowledgeDao as never, voicePoolStore,
      { canAutoPick: () => true } as never);
    const profileMirror = new PMIRROR.CastProfileMirror(castCharacterDao as never, bookKnowledgeDao as never, voicePoolStore);
    const voiceEffectStore = new VES.VoiceEffectStore(
      { getAll: async () => presets, getOne: async (name: string) => presets.find((p) => p.name === name) ?? null, count: async () => presets.length, insertIgnore: async (p: Record<string, Object>) => { if (!presets.some((q) => q.name === p.name)) presets.push(p); return 0; }, insert: async (p: Record<string, Object>) => { const i = presets.findIndex((q) => q.name === p.name); if (i >= 0) presets[i] = p; else presets.push(p); }, update: async (p: Record<string, Object>) => { const i = presets.findIndex((q) => q.name === p.name); if (i >= 0) presets[i] = p; }, deleteByName: async (name: string) => { const i = presets.findIndex((p) => p.name === name); if (i >= 0) presets.splice(i, 1); } } as never,
      castCharacterDao as never);
    const memoryMirror = new MM.CastMemoryMirror(
      bookKnowledgeDao as never, bookCastMemoryDao as never, castCharacterDao as never,
      chapterRoleAssignmentDao as never, readAloudVoiceDao as never, voicePoolStore,
      null as never, presetStore);
    const assignmentStore = new CAS.CastAssignmentStore(
      castCharacterDao as never, chapterRoleAssignmentDao as never, readAloudVoiceDao as never,
      bookKnowledgeDao as never, bookChapterDao as never, bookDao as never, voicePoolStore,
      picker, profileMirror, voiceEffectStore, memoryMirror,
      { anchorParagraphs: (_b: string, _c: number) => null } as never);
    const bookCastStore = new BCS.BookCastStore(
      castCharacterDao as never, chapterRoleAssignmentDao as never, readAloudVoiceDao as never,
      bookKnowledgeDao as never, bookCastMemoryDao as never, voicePoolStore, picker, profileMirror,
      voiceEffectStore, assignmentStore, memoryMirror,
      { isCurrentBook: () => false, reloadCurrentChapter: () => {} } as never);
    return { profiles, castRows, assignments, memories, presets, voices, bindings, voicePoolMembers, voicePoolPools, store: voicePoolStore, presetStore, picker, profileMirror, voiceEffectStore, memoryMirror, assignmentStore, bookCastStore, Profile: ENT.Profile, Cast: ENT.Cast, Assignment: ENT.Assignment, Memory: ENT.Memory, Preset: ENT.Preset };
  }

  // ---------- Mirror 纯函数族 ----------

  // 01 parse/render roundtrip（全角/半角分隔符 + 别名拆分）
  {
    const ctx = makeFixture();
    const lines = ctx.memoryMirror.parse('星菲｜李星菲、菲菲｜女主角｜女青年\n路旁的野猪\n\n老三｜、｜陪衬');
    out.push({ scenario: '01 Mirror.parse 四行解析', pages: [
      { text: String(lines.length === 3 && lines[0].name === '星菲' && lines[0].aliases.length === 2 && lines[0].pool === '女青年' && lines[2].aliases.length === 0) },
    ] });
  }

  // 02 renameLinePool：主名换新 + 别名摘新名 + 池换新
  {
    const ctx = makeFixture();
    const next = ctx.memoryMirror.renameLinePool('星菲｜李星菲、菲菲｜女主｜女青年', '星菲', '李星菲', '男青年');
    out.push({ scenario: '02 renameLinePool 换名换池', pages: [
      { text: String(next === '李星菲｜菲菲｜女主｜男青年') },
    ] });
  }

  // 03 replaceLinePool：只换池栏；池相同返回 null
  {
    const ctx = makeFixture();
    const a = ctx.memoryMirror.replaceLinePool('星菲｜菲菲｜女主｜女青年', '星菲', '男青年');
    const b = ctx.memoryMirror.replaceLinePool('星菲｜菲菲｜女主｜女青年', '星菲', '女青年');
    const c = ctx.memoryMirror.replaceLinePool('星菲｜菲菲｜女主', '星菲', '女青年');
    out.push({ scenario: '03 replaceLinePool 三态', pages: [
      { text: String(a === '星菲｜菲菲｜女主｜男青年' && b === null && c === '星菲｜菲菲｜女主｜女青年') },
    ] });
  }

  // 04 diffUserEdits：指纹配对（换名/换池识别 + 行插入不误判）
  {
    const ctx = makeFixture();
    const before = '甲｜别名一｜女主｜池一\n乙｜别名二｜配角｜池二';
    const after = '甲改｜别名一｜女主｜池一\n乙｜别名二｜配角｜池改';
    const edits = ctx.memoryMirror.diffUserEdits(before, after);
    out.push({ scenario: '04 diffUserEdits 指纹配对', pages: [
      { text: String(edits.renames.length === 1 && edits.renames[0][0] === '甲' && edits.renames[0][1] === '甲改' && edits.poolChanges.length === 1 && edits.poolChanges[0][0] === '乙' && edits.poolChanges[0][1] === '池改') },
    ] });
  }

  // 05 isThrowawayExtra/dropThrowawayExtras：编号路人剔除 + 别名引用保留
  {
    const ctx = makeFixture();
    const drop = ctx.memoryMirror.dropThrowawayExtras('路人甲｜｜群杂\n星菲｜路人甲的邻居｜女主\n工作人员乙｜｜群杂\n老三｜｜配角');
    out.push({ scenario: '05 dropThrowawayExtras', pages: [
      { text: String(ctx.memoryMirror.isThrowawayExtra('路人甲') && ctx.memoryMirror.isThrowawayExtra('工作人员乙') && !ctx.memoryMirror.isThrowawayExtra('老三') && drop.split('\n').length === 3 && drop.includes('星菲') && !drop.includes('工作人员乙')) },
    ] });
  }

  // 06 mergeIdentity：记忆行落档案（AI 别名封顶 + 用户别名保留 + 简介归属）
  {
    const ctx = makeFixture();
    const parsed = ctx.memoryMirror.parse('星菲｜AI别名一、AI别名二、AI别名三、AI别名四、AI别名五｜女主角｜女青年');
    const merged = ctx.memoryMirror.mergeIdentity(parsed[0], ['用户别名'], '旧简介', null);
    out.push({ scenario: '06 mergeIdentity 封顶+归属', pages: [
      { text: String(merged.aliases.length === 5 && merged.aliases[0] === 'AI别名一' && merged.aliases.includes('用户别名') && merged.summary === '旧简介' && merged.aiSummary === '' && merged.aiAliases.length === 4) },
    ] });
  }

  // 07 AiCastPresetStore 非 AI 面：run state 读写 roundtrip
  {
    const ctx = makeFixture();
    const state = new APS.AiCastRunState();
    state.startChapter = 2; state.endChapter = 9; state.resumeChapter = 5; state.failedChapters = [7, 9];
    ctx.presetStore.saveCastRunState('book-1', state);
    const loaded = ctx.presetStore.loadCastRunState('book-1');
    out.push({ scenario: '07 runState 读写 roundtrip', pages: [
      { text: String(loaded.startChapter === 2 && loaded.endChapter === 9 && loaded.resumeChapter === 5 && loaded.failedChapters.length === 2 && loaded.failedChapters[0] === 7) },
    ] });
  }

  // 08 凭据账本：recordAiCreatedProfile + markProfileEdited 摘 AI 别名
  {
    const ctx = makeFixture();
    await ctx.presetStore.recordAiCreatedProfile('book-1', 'p1');
    const ledger1 = ctx.presetStore.identityOwnership('book-1');
    ctx.presetStore.markProfileEdited('book-1', 'p1', true);
    const owned2 = ctx.presetStore.identityOwnership('book-1').get('p1');
    out.push({ scenario: '08 凭据账本两态', pages: [
      { text: String(ledger1.get('p1') !== undefined && ledger1.get('p1').aiCreated === true && owned2 !== undefined && owned2.userEdited === true && owned2.aliases.length === 0 && owned2.aiCreated === true) },
    ] });
  }

  // 09 Picker.leastUsedVoices + ensureVoice 落库
  {
    const ctx = makeFixture();
    await ctx.store.ensureSeeded();
    ctx.voices.push({ id: 'v1', displayName: '音一', excluded: false, enabled: true });
    ctx.voices.push({ id: 'v2', displayName: '音二', excluded: false, enabled: true });
    const least = ctx.picker.leastUsedVoices(['v1', 'v2'], new Map([['v1', 3]]));
    const cast = new ctx.Cast();
    cast.id = 'c1'; cast.bookUrl = 'book-1'; cast.name = '角色甲'; cast.poolLabel = '男青年'; cast.voiceId = '';
    ctx.castRows.push(cast);
    // 池成员：把 v2 挂进男青年池（种子池内该池的成员表为空）
    const pool = await ctx.store.listPools();
    const poolId = pool.find((p) => p.name === '男青年').id as string;
    ctx['voicePoolMembers'].push({ poolId, voiceId: 'v2', enabled: true });
    const updated = await ctx.picker.ensureVoice(cast);
    out.push({ scenario: '09 Picker 补音', pages: [
      { text: String(least.length === 1 && least[0] === 'v2' && updated.voiceId === 'v2') },
    ] });
  }

  // 10 ProfileMirror.ensure：建档 + 同身份幂等 + 停用复活
  {
    const ctx = makeFixture();
    const cast = new ctx.Cast();
    cast.id = 'c1'; cast.bookUrl = 'book-1'; cast.name = '角色甲'; cast.poolLabel = '男青年'; cast.createdAt = 100; cast.updatedAt = 100;
    await ctx.profileMirror.ensure(cast);
    const first = ctx.profiles.length === 1;
    await ctx.profileMirror.ensure(cast);
    const second = ctx.profiles.length === 1;
    ctx.profiles[0].status = 2;
    await ctx.profileMirror.ensure(cast);
    const revived = ctx.profiles.length === 1 && ctx.profiles[0].status === 1;
    out.push({ scenario: '10 ProfileMirror ensure 三态', pages: [
      { text: String(first && second && revived) },
    ] });
  }

  // 11 VoiceEffectStore：内置四预设种子 + usableName 两态
  {
    const ctx = makeFixture();
    const names = await ctx.voiceEffectStore.enabledNames();
    const usable = await ctx.voiceEffectStore.usableName('心声混响');
    const usable2 = await ctx.voiceEffectStore.usableName('不存在');
    out.push({ scenario: '11 VoiceEffectStore 内置预设', pages: [
      { text: String(names.length === 4 && names.includes('魔王') && names.includes('心声混响') && usable === '心声混响' && usable2 === '') },
    ] });
  }

  // 12 VoiceEffectStore：ofSpeech 段级优先 + forgetCharacter + invalidateCharacters
  {
    const ctx = makeFixture();
    await ctx.voiceEffectStore.enabledNames();
    const cast = new ctx.Cast();
    cast.id = 'c-voice'; cast.bookUrl = 'book-1'; cast.name = '角色甲'; cast.voiceEffect = '心声混响';
    ctx.castRows.push(cast);
    await ctx.voiceEffectStore.refresh();
    const byCharacter = ctx.voiceEffectStore.ofCharacter('c-voice');
    const byParagraph = ctx.voiceEffectStore.ofSpeech('魔王', 'c-voice');
    await ctx.voiceEffectStore.forgetCharacter('c-voice');
    const afterForget = ctx.voiceEffectStore.ofCharacter('c-voice');
    out.push({ scenario: '12 ofSpeech 优先级 + 快照失效', pages: [
      { text: String(byCharacter !== null && byCharacter.name === '心声混响' && byParagraph !== null && byParagraph.name === '魔王' && afterForget === null) },
    ] });
  }

  // 13 BookCastStore.createCharacter：建档 + 撞名同池拒 + 档案镜像
  {
    const ctx = makeFixture();
    await ctx.store.ensureSeeded();
    ctx.voices.push({ id: 'v1', displayName: '音一', excluded: false, enabled: true });
    const a = await ctx.bookCastStore.createCharacter('book-1', '角色甲', '男青年', 'v1');
    const b = await ctx.bookCastStore.createCharacter('book-1', '角色甲', '男青年', 'v1');
    out.push({ scenario: '13 createCharacter 两态', pages: [
      { text: String(a && !b && ctx.profiles.length === 1 && ctx.profiles[0].name === '角色甲' && ctx.profiles[0].voiceAgeBand === '男青年') },
    ] });
  }

  // 14 CastAssignmentStore.confirm：目标解析 + 分配行 + 绑定 + 记忆行同步
  {
    const ctx = makeFixture();
    await ctx.store.ensureSeeded();
    ctx.voices.push({ id: 'v1', displayName: '音一', excluded: false, enabled: true });
    await ctx.bookCastStore.createCharacter('book-1', '角色甲', '男青年', 'v1');
    ctx.memories.push({ bookUrl: 'book-1', memory: '角色甲｜｜｜女青年', updatedAt: 1 });
    const result = await ctx.assignmentStore.confirm('book-1', 3, 1, '', '角色甲', '男青年', 'v1', '魔王');
    out.push({ scenario: '14 confirm 全链', pages: [
      { text: String(result === 'OK' && ctx.assignments.length === 1 && ctx.assignments[0].voiceEffect === '魔王' && ctx.bindings.length >= 1 && ctx.memories.length === 1 && ctx.memories[0].memory.includes('角色甲｜｜｜男青年')) },
    ] });
  }

  // 15 CastAssignmentStore.create + assign 心声默认（单引号锚 port）
  {
    const ctx = makeFixture();
    await ctx.store.ensureSeeded();
    ctx.voices.push({ id: 'v1', displayName: '音一', excluded: false, enabled: true });
    const result = await ctx.assignmentStore.create('book-1', 4, 2, '角色乙', '女青年', 'v1');
    out.push({ scenario: '15 create 分配行', pages: [
      { text: String(result === 'OK' && ctx.assignments.length === 1 && ctx.assignments[0].characterId === ctx.castRows[0].id) },
    ] });
  }

  // 16 assign 心声混响默认：thoughtQuote=true 建行时写、既有行不覆盖
  {
    const ctx = makeFixture();
    await ctx.assignmentStore.assign('book-1', 5, 1, 'c1', '甲', '池', '', true);
    const first = ctx.assignments[0].voiceEffect;
    await ctx.assignmentStore.assign('book-1', 5, 1, 'c1', '甲', '池', '');
    const second = ctx.assignments[0].voiceEffect;
    out.push({ scenario: '16 心声默认一次写入', pages: [
      { text: String(first === '心声混响' && second === '') },
    ] });
  }

  // 17 memoryMirror.syncCharacterRow：改名后记忆行跟着换（换池联动）
  {
    const ctx = makeFixture();
    ctx.memories.push({ bookUrl: 'book-1', memory: '旧名｜别名｜女主｜女青年', updatedAt: 1 });
    await ctx.memoryMirror.syncCharacterRow('book-1', '旧名', '新名', '男青年');
    out.push({ scenario: '17 syncCharacterRow', pages: [
      { text: String(ctx.memories[0].memory === '新名｜别名｜女主｜男青年') },
    ] });
  }

  // 18 pruneStaleProfiles：三条全中才停用（说过话/记忆里有/用户动过都不动）
  {
    const ctx = makeFixture();
    const stale = new ctx.Profile();
    stale.id = 'p-stale'; stale.bookUrl = 'book-1'; stale.name = '没出场'; stale.summary = ''; stale.aliasesJson = '[]'; stale.createdAt = 0; stale.updatedAt = 0;
    ctx.profiles.push(stale);
    await ctx.presetStore.recordAiCreatedProfile('book-1', 'p-stale');
    const kept = new ctx.Profile();
    kept.id = 'p-kept'; kept.bookUrl = 'book-1'; kept.name = '有台词'; kept.createdAt = 0; kept.updatedAt = 0;
    ctx.profiles.push(kept);
    const assignment = new ctx.Assignment();
    assignment.bookUrl = 'book-1'; assignment.chapterIndex = 1; assignment.quoteOrdinal = 1; assignment.characterId = 'p-kept'; assignment.characterName = '有台词';
    ctx.assignments.push(assignment);
    const memory = '有台词｜｜｜';
    const pruned = await ctx.memoryMirror.pruneStaleProfiles('book-1', memory);
    out.push({ scenario: '18 pruneStaleProfiles', pages: [
      { text: String(pruned === 1 && ctx.profiles.find((p) => p.id === 'p-stale') !== undefined && ctx.profiles.find((p) => p.id === 'p-stale').status === 2 && ctx.castRows.length === 0) },
    ] });
  }

  const target = join(REPO, 'out', 'case', 'readaloud-cast-store', 'actual.json');
  mkdirSync(join(REPO, 'out', 'case', 'readaloud-cast-store'), { recursive: true });
  writeFileSync(target, JSON.stringify(out, null, 2) + '\n');
  process.stdout.write(JSON.stringify({ ok: true, scenarios: out.length, target }) + '\n');
}

await main();
