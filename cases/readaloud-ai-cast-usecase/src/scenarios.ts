// cases/readaloud-ai-cast-usecase/src/scenarios.ts —— stages[1]：16 场景重放（分派决策矩阵）。
import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = join(fileURLToPath(import.meta.url), '..');
const REPO = join(HERE, '..', '..', '..');
const TREE = join(HERE, '..', '.tmp', 'tree');
type Scenario = { scenario: string; pages: { text: string }[] };

async function main(): Promise<void> {
  const ets = 'file://' + TREE + '/entry/src/main/ets';
  const ACAU = await import(ets + '/help/readaloud/cast/AiCastAssignUseCase.ts');
  const ASAU = await import(ets + '/help/readaloud/cast/AiSceneAssignUseCase.ts');
  const APS = await import(ets + '/help/readaloud/cast/AiCastPresetStore.ts');
  const AiM = await import(ets + '/domain/model/AiModels.ts');
  const GW = await import(ets + '/domain/gateway/AiTextGateway.ts');
  const ENT = {
    Cast: (await import(ets + '/data/entities/CastCharacter.ts')).CastCharacter,
    Profile: (await import(ets + '/data/entities/BookCharacterProfile.ts')).BookCharacterProfile,
    Mark: (await import(ets + '/data/entities/BgmSceneMark.ts')).BgmSceneMark,
    Chapter: (await import(ets + '/data/entities/BookChapter.ts')).BookChapter,
    Book: (await import(ets + '/data/entities/Book.ts')).Book,
  };
  const out: Scenario[] = [];

  // ---------- 纯函数矩阵 ----------

  // 01 castChapterPlan：当前章+N / 越界夹回 / onlyChapters 重试去重排序
  {
    const a = ACAU.castChapterPlan(20, 2, 5, -1, []);
    const b = ACAU.castChapterPlan(20, 18, 10, -1, []);
    const c = ACAU.castChapterPlan(20, 2, 0, 6, []);
    const d = ACAU.castChapterPlan(20, 0, 0, -1, [3, 17, 25, 3, 1]);
    out.push({ scenario: '01 castChapterPlan 四态', pages: [
      { text: String(a.length === 5 && a[0] === 2 && a[4] === 6 && b.length === 2 && b[0] === 18 && c.length === 5 && c[0] === 2 && c[4] === 6) },
      { text: String(d.length === 3 && d[0] === 1 && d[1] === 3 && d[2] === 17) },
    ] });
  }

  // 02 isPlaceholderName：代词黑名单 + 纯数字 + 正常名
  {
    const a = ACAU.isPlaceholderName('我');
    const b = ACAU.isPlaceholderName('旁白');
    const c = ACAU.isPlaceholderName('123');
    const d = ACAU.isPlaceholderName('李小花');
    out.push({ scenario: '02 isPlaceholderName 四态', pages: [
      { text: String(a && b && c && !d) },
    ] });
  }

  // 03 canonicalCastName：档案锚点优先（别名命中）+ 归不到 null
  {
    const c1 = new ENT.Cast(); c1.id = 'id-1'; c1.name = '李小花';
    const profile = new ENT.Profile(); profile.id = 'id-1'; profile.name = '李小花';
    profile.aliasesJson = JSON.stringify(['小花']); profile.status = 1;
    const a = ACAU.canonicalCastName('小花', [c1], [profile]);
    const b = ACAU.canonicalCastName('路人', [c1], [profile]);
    out.push({ scenario: '03 canonicalCastName 归并', pages: [
      { text: String(a === '李小花' && b === null) },
    ] });
  }

  // 04 normalizePoolName：全角折半角 + 符号剔除 + 大写折小写
  {
    const a = ACAU.normalizePoolName('男声·青年');
    const b = ACAU.normalizePoolName('Ｍａｉｎ');
    out.push({ scenario: '04 normalizePoolName 折叠', pages: [
      { text: String(a === '男声青年' && b === 'main') },
    ] });
  }

  // 05 buildWindows：单窗装下 + 锚点插 ⟦i⟧ + 顺序保序
  {
    const paragraphs = ['叙述一。', '「对话甲」', '「对话乙」', '叙述二。', '「对话丙」'];
    const anchors = [[], [[0, 0]], [[1, 0]], [], [[2, 0]]];
    const windows = ACAU.buildWindows(paragraphs, anchors);
    out.push({ scenario: '05 buildWindows 单窗', pages: [
      { text: String(windows.length === 1 && windows[0].pending.length === 3 && windows[0].excerpt.includes('⟦0⟧') && windows[0].excerpt.includes('⟦2⟧') && windows[0].pending[0] === 0 && windows[0].pending[2] === 2) },
    ] });
  }

  // 06 buildWindows：超长切窗（EXCERPT_CHARS 上限）
  {
    const longText = '叙述'.repeat(2000);
    const paragraphs = [longText, longText, longText];
    // 段 0/2 各带一个锚点：切窗时 pending>0 → 前窗保留；尾窗由 pending>0 收尾
    const windows = ACAU.buildWindows(paragraphs, [[[0, 0]], [], [[0, 0]]]);
    out.push({ scenario: '06 buildWindows 超长切窗', pages: [
      { text: String(windows.length === 2 && windows[0].pending.length === 1 && windows[1].pending.length === 1 && windows[0].excerpt.includes('⟦0⟧')) },
    ] });
  }

  // 07 parseResponse：JSON 提取 + memory 字段 + 无 JSON 报错
  {
    const ok = ACAU.parseResponse('前言 {"assignments":[{"i":1,"name":"李小花","pool":"女青年"}],"memory":"星菲｜菲菲｜女主"} 后记');
    let threw = false;
    try { ACAU.parseResponse('没有 JSON 的回复'); } catch (e) { threw = true; }
    out.push({ scenario: '07 parseResponse 两态', pages: [
      { text: String(ok.assignments.length === 1 && ok.assignments[0].i === 1 && ok.memory === '星菲｜菲菲｜女主' && threw) },
    ] });
  }

  // 08 resolvePool 决策矩阵：精确/规范化/最少使用兜底（private 经运行期访问）
  {
    const uc = new ACAU.AiCastAssignUseCase(null as never, null as never, null as never, null as never,
      null as never, null as never, null as never, null as never, null as never, null as never,
      null as never, null as never, null as never, null as never, null as never);
    const rp = (uc as unknown as { resolvePool: (r: string, p: string[], c: unknown[]) => string }).resolvePool;
    const pools = ['男青年', '女青年', '男声青年'];
    const exact = rp.call(uc, '女青年', pools, []);
    const normalized = rp.call(uc, '男声·青年', pools, []);
    const usage = new ENT.Cast(); usage.id = 'u1'; usage.poolLabel = '男青年';
    const fallback = rp.call(uc, '不存在', pools, [usage, usage]);
    out.push({ scenario: '08 resolvePool 三态', pages: [
      { text: String(exact === '女青年' && normalized === '男声青年' && fallback === '女青年') },
    ] });
  }

  // ---------- AiSceneAssignUseCase 降频决策矩阵（假网关脚本） ----------

  async function makeSceneFixture(scriptedAnswers: string[]) {
    const marks: Record<string, Object>[] = [];
    const chapters: Record<string, Object>[] = [];
    const castPrefs = new Map<string, string | number>();
    const bookCastMemoryDao = { get: async () => null, upsert: async () => {}, delete: async () => {} } as never;
    const presetStore = new APS.AiCastPresetStore(
      bookCastMemoryDao,
      { getString: (k: string) => (castPrefs.get(k) as string) ?? null, getInt: (k: string, d: number) => (castPrefs.get(k) as number) ?? d, setString: (k: string, v: string | null) => { if (v === null) castPrefs.delete(k); else castPrefs.set(k, v); }, setInt: (k: string, v: number) => { castPrefs.set(k, v); } } as never);
    const bgmSceneDao = {
      getChapter: async (bookUrl: string, chapterIndex: number) => marks.filter((m) => m.bookUrl === bookUrl && m.chapterIndex === chapterIndex),
      put: async (m: Record<string, Object>) => {
        const i = marks.findIndex((q) => q.bookUrl === m.bookUrl && q.chapterIndex === m.chapterIndex && q.paragraphOrdinal === m.paragraphOrdinal);
        if (i >= 0) marks[i] = m; else marks.push(m);
      },
      deleteChapter: async (bookUrl: string, chapterIndex: number) => { for (let i = marks.length - 1; i >= 0; i--) { if (marks[i].bookUrl === bookUrl && marks[i].chapterIndex === chapterIndex) marks.splice(i, 1); } },
      delete: async () => {}, deleteForBook: async () => {}, countForBook: async () => 0, renameTrackInPools: async () => {},
    } as never;
    for (let i = 0; i < 4; i++) {
      const chapter = new ENT.Chapter();
      chapter.index = i; chapter.title = '第' + (i + 1) + '章'; chapter.bookUrl = 'book-1';
      chapters.push(chapter);
    }
    const bookChapterDao = { getChapterList: async () => chapters, getChapter: async (_b: string, i: number) => chapters[i] ?? null } as never;
    let callIndex = 0;
    const aiTextGateway = {
      generate: async () => new AiM.AiGenerateResponse(''),
      generateStream: async (_request: unknown, listener: unknown) => {
        const answer = scriptedAnswers[Math.min(callIndex, scriptedAnswers.length - 1)];
        callIndex += 1;
        const L = listener as { onEvent: (e: unknown) => void; onError: (e: Error) => void; onComplete: () => void };
        const Ctor = (GW as unknown as { AiStreamEventContent: new (t: string) => unknown }).AiStreamEventContent;
        L.onEvent(new Ctor(answer));
        L.onComplete();
      },
      fetchModels: async () => [],
    } as never;
    const aiProfileGateway = {
      getTaskPreset: async (taskType: string) => new AiM.AiTaskPresetConfig('preset-1', taskType, '测试预设', new AiM.AiModelConfig('provider-1', 'model-1'), 'prompt', new AiM.AiGenerationParams(0.7, 4096, null, 'AUTO')),
    } as never;
    const contentPort = { anchorParagraphs: (_b: string, _c: number) => { const items: string[] = []; for (let i = 0; i < 12; i++) items.push('第' + (i + 1) + '段正文内容'); return items; } } as never;
    const promptPort = { scenePrompt: () => 'SCENE-PROMPT' } as never;
    const useCase = new ASAU.AiSceneAssignUseCase(
      aiProfileGateway, aiTextGateway, bgmSceneDao, bookChapterDao, presetStore, contentPort, promptPort);
    const book = new ENT.Book();
    book.bookUrl = 'book-1';
    return { marks, useCase, book };
  }

  // 09 场景分派：正常解析落库
  {
    const ctx = await makeSceneFixture([
      '{"scenes":[{"i":0,"pool":"配乐池一"},{"i":11,"pool":"配乐池二"}]}',
    ]);
    const pools = ['配乐池一', '配乐池二'];
    const written = await ctx.useCase.execute(ctx.book, 0, 1, false, 'AUTO', -1, [], pools,
      async () => {}, async () => {});
    out.push({ scenario: '09 场景分派正常落库', pages: [
      { text: String(written === 1 && ctx.marks.length === 2 && ctx.marks[0].poolName === '配乐池一' && ctx.marks[1].paragraphOrdinal === 11 && ctx.marks[1].poolName === '配乐池二') },
    ] });
  }

  // 10 降频钳制：间隔 < MIN_SCENE_GAP(10) 的切换丢弃
  {
    const ctx = await makeSceneFixture([
      '{"scenes":[{"i":0,"pool":"池甲"},{"i":3,"pool":"池乙"},{"i":11,"pool":"池甲"}]}',
    ]);
    const pools = ['池甲', '池乙'];
    await ctx.useCase.execute(ctx.book, 0, 1, false, 'AUTO', -1, [], pools,
      async () => {}, async () => {});
    out.push({ scenario: '10 MIN_SCENE_GAP 钳制', pages: [
      { text: String(ctx.marks.length === 1 && ctx.marks[0].paragraphOrdinal === 0 && ctx.marks[0].poolName === '池甲') },
    ] });
  }

  // 11 同池连续跳过：模型重复给同池不落库
  {
    const ctx = await makeSceneFixture([
      '{"scenes":[{"i":0,"pool":"池甲"},{"i":11,"pool":"池乙"},{"i":22,"pool":"池乙"}]}',
    ]);
    const pools = ['池甲', '池乙'];
    // 单章单次请求即可带全部 scenes（上游同块一次请求多锚点）
    await ctx.useCase.execute(ctx.book, 0, 1, false, 'AUTO', -1, [], pools,
      async () => {}, async () => {});
    out.push({ scenario: '11 同池连续跳过', pages: [
      { text: String(ctx.marks.length === 2 && ctx.marks[0].paragraphOrdinal === 0 && ctx.marks[0].poolName === '池甲' && ctx.marks[1].paragraphOrdinal === 11 && ctx.marks[1].poolName === '池乙') },
    ] });
  }

  // 12 未知池丢弃 + 跨块/跨章 previousPool 兜底
  {
    const ctx = await makeSceneFixture([
      '{"scenes":[{"i":0,"pool":"池乙"}]}',
      '{"scenes":[{"i":0,"pool":"不存在池"},{"i":11,"pool":"池甲"}]}',
    ]);
    const pools = ['池乙', '池甲'];
    const a = await ctx.useCase.execute(ctx.book, 0, 1, false, 'AUTO', -1, [], pools,
      async () => {}, async () => {});
    const b = await ctx.useCase.execute(ctx.book, 1, 1, false, 'AUTO', -1, [], pools,
      async () => {}, async () => {});
    const ch1 = ctx.marks.filter((m) => m.chapterIndex === 1);
    out.push({ scenario: '12 未知池丢 + 上章末尾池兜底', pages: [
      { text: String(a === 1 && b === 1 && ctx.marks.filter((m) => m.chapterIndex === 0).length === 1 && ch1.length === 1 && ch1[0].paragraphOrdinal === 11 && ch1[0].poolName === '池甲') },
    ] });
  }

  // 13 规范化池解析（全角/符号折叠命中）
  {
    const ctx = await makeSceneFixture([
      '{"scenes":[{"i":0,"pool":" 配乐·池甲 "}]}',
    ]);
    const pools = ['配乐池甲', '配乐池乙'];
    await ctx.useCase.execute(ctx.book, 0, 1, false, 'AUTO', -1, [], pools,
      async () => {}, async () => {});
    out.push({ scenario: '13 规范化池解析', pages: [
      { text: String(ctx.marks.length === 1 && ctx.marks[0].poolName === '配乐池甲') },
    ] });
  }

  // 14 reassign：清空本章旧标记（在结果之前清）
  {
    const ctx = await makeSceneFixture([
      '{"scenes":[{"i":0,"pool":"池甲"},{"i":11,"pool":"池乙"}]}',
    ]);
    await ctx.useCase.execute(ctx.book, 0, 1, false, 'AUTO', -1, [], ['池甲', '池乙'],
      async () => {}, async () => {});
    await ctx.useCase.execute(ctx.book, 0, 1, true, 'AUTO', -1, [], ['池甲', '池乙'],
      async () => {}, async () => {});
    out.push({ scenario: '14 reassign 清空+重落', pages: [
      { text: String(ctx.marks.length === 2 && ctx.marks[0].paragraphOrdinal === 0 && ctx.marks[0].poolName === '池甲' && ctx.marks[1].paragraphOrdinal === 11) },
    ] });
  }

  // 15 越界/无效段号丢弃
  {
    const ctx = await makeSceneFixture([
      '{"scenes":[{"i":0,"pool":"池甲"},{"i":99,"pool":"池乙"},{"i":-1,"pool":"池乙"}]}',
    ]);
    await ctx.useCase.execute(ctx.book, 0, 1, false, 'AUTO', -1, [], ['池甲', '池乙'],
      async () => {}, async () => {});
    out.push({ scenario: '15 越界段号丢弃', pages: [
      { text: String(ctx.marks.length === 1 && ctx.marks[0].paragraphOrdinal === 0) },
    ] });
  }

  // 16 setMemory fail-closed（Mirror 未挂接）+ runState 持久化
  {
    const memories: Record<string, Object>[] = [];
    const castPrefs = new Map<string, string | number>();
    const presetStore = new APS.AiCastPresetStore(
      { get: async (bookUrl: string) => memories.find((m) => m.bookUrl === bookUrl) ?? null, upsert: async (m: Record<string, Object>) => { const i = memories.findIndex((q) => q.bookUrl === m.bookUrl); if (i >= 0) memories[i] = m; else memories.push(m); }, delete: async () => {} } as never,
      { getString: (k: string) => (castPrefs.get(k) as string) ?? null, getInt: (k: string, d: number) => (castPrefs.get(k) as number) ?? d, setString: (k: string, v: string | null) => { if (v === null) castPrefs.delete(k); else castPrefs.set(k, v); }, setInt: (k: string, v: number) => { castPrefs.set(k, v); } } as never);
    let failed = false;
    try { await presetStore.setMemory('book-1', '星菲｜菲菲｜女主'); } catch (e) { failed = true; }
    const state = new APS.AiCastRunState();
    state.startChapter = 0; state.endChapter = 2; state.resumeChapter = 1; state.failedChapters = [2];
    presetStore.saveCastRunState('book-1', state);
    const loaded = presetStore.loadCastRunState('book-1');
    out.push({ scenario: '16 setMemory fail-closed + runState', pages: [
      { text: String(failed && loaded.startChapter === 0 && loaded.resumeChapter === 1 && loaded.failedChapters.length === 1) },
    ] });
  }

  const target = join(REPO, 'out', 'case', 'readaloud-ai-cast-usecase', 'actual.json');
  mkdirSync(join(REPO, 'out', 'case', 'readaloud-ai-cast-usecase'), { recursive: true });
  writeFileSync(target, JSON.stringify(out, null, 2) + '\n');
  process.stdout.write(JSON.stringify({ ok: true, scenarios: out.length, target }) + '\n');
}

await main();
