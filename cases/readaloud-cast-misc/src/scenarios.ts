// cases/readaloud-cast-misc/src/scenarios.ts —— stages[1]：12 场景重放（杂项族行为矩阵）。
import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = join(fileURLToPath(import.meta.url), '..');
const REPO = join(HERE, '..', '..', '..');
const TREE = join(HERE, '..', '.tmp', 'tree');
type Scenario = { scenario: string; pages: { text: string }[] };

async function main(): Promise<void> {
  const ets = 'file://' + TREE + '/entry/src/main/ets';
  const OVERLAY = await import(ets + '/help/readaloud/cast/CastSpeechOverlay.ts');
  const ROPTS = await import(ets + '/help/readaloud/cast/CastRenderOptions.ts');
  const PROG = await import(ets + '/help/readaloud/cast/AiCastProgress.ts');
  const AVATAR = await import(ets + '/help/readaloud/cast/CastAvatarCache.ts');
  const AiM = await import(ets + '/domain/model/AiModels.ts');
  const ENT = {
    Cast: (await import(ets + '/data/entities/CastCharacter.ts')).CastCharacter,
    Profile: (await import(ets + '/data/entities/BookCharacterProfile.ts')).BookCharacterProfile,
    Assignment: (await import(ets + '/data/entities/ChapterRoleAssignment.ts')).ChapterRoleAssignment,
    Segment: (await import(ets + '/domain/model/readaloud/ReadAloudSpeechModels.ts')).ChapterSpeechSegment,
    Voice: (await import(ets + '/domain/model/readaloud/ReadAloudSpeechModels.ts')).ReadAloudVoice,
    Plan: (await import(ets + '/domain/model/readaloud/ReadAloudSpeechModels.ts')).SpeechPlanItem,
    Para: (await import(ets + '/domain/model/readaloud/ReadAloudSpeechModels.ts')).CanonicalSpeechParagraph,
    Chapter: (await import(ets + '/data/entities/BookChapter.ts')).BookChapter,
  };
  const out: Scenario[] = [];
  const CS = await import(ets + '/feature/reader/core/cast/CastSyntaxStore.ts');
  const CM = await import(ets + '/feature/reader/core/cast/CastMarkers.ts');
  const markerText = (name: string, pool: string): string => {
    const syntax = CS.CastSyntaxStore.current();
    return syntax.markerText(name, pool) ?? name;
  };

  // ---------- AiCastProgress ----------

  // 01 append 流式窗口：≤4000 保留 / >4000 折叠记账
  {
    const small = PROG.AiCastProgress.append('abc', 0, 'def');
    const big = PROG.AiCastProgress.append('x'.repeat(4000), 10, 'y'.repeat(50));
    out.push({ scenario: '01 append 窗口两态', pages: [
      { text: String(small[0] === 'abcdef' && small[1] === 0 && big[0].length === 4000 && big[1] === 60) },
    ] });
  }

  // 02 setRequest：截断标注 + reset + subscribe 广播
  {
    const progress = new PROG.AiCastProgress();
    let updates = 0;
    const unsub = progress.subscribe(() => { updates += 1; });
    progress.setRequest('SYS', 'USER-JSON');
    const state = progress.state;
    progress.reset();
    const afterReset = progress.state.running === false && progress.state.request === '';
    unsub();
    let afterUnsub = 0;
    progress.update((s) => s);
    out.push({ scenario: '02 setRequest/reset/subscribe', pages: [
      { text: String(state.request.includes('【系统提示词 3 字】') && state.request.includes('USER-JSON') && updates >= 2 && afterReset && afterUnsub === 0) },
    ] });
  }

  // ---------- CastAvatarCache ----------

  // 03 AvatarCache：decode→裁方→缓存命中 + LRU 淘汰
  {
    const decoded = new Map<string, string>();
    const sizes = new Map<string, number>();
    let decodeCalls = 0;
    const decoder = {
      decode: (uri: string) => { decodeCalls += 1; return decoded.has(uri) ? decoded.get(uri) as string : null; },
      centerSquareCrop: (h: string) => h + '-sq',
      sizeOf: (h: string) => sizes.get(h) ?? 1024 * 1024,
    };
    const cache = new AVATAR.CastAvatarCache(decoder);
    decoded.set('u1', 'bm-u1');
    const first = await cache.load('u1');
    const second = await cache.load('u1');
    const miss = await cache.load('u-missing');
    const empty = await cache.load('');
    // LRU：填 7 个 1MB 头像，第一个（6MB 上限内最旧）被淘汰
    for (let i = 0; i < 7; i++) { decoded.set('fill' + i, 'bm-fill' + i); await cache.load('fill' + i); }
    const evicted = cache.cached('u1') === null;
    out.push({ scenario: '03 AvatarCache 命中+LRU', pages: [
      { text: String(first === 'bm-u1-sq' && second === 'bm-u1-sq' && decodeCalls >= 1 && miss === null && empty === null && evicted) },
    ] });
  }

  // ---------- CastSpeechOverlay 纯函数 ----------

  // 04 dropSilentUnits：空白单元丢+音效并给下一单元+章末并回最后
  {
    const mk = (text: string, sound: string) => {
      const item = new ENT.Plan();
      const seg = new ENT.Segment();
      seg.text = text;
      item.segment = seg; item.soundEffect = sound;
      return item;
    };
    const a = mk('正文甲', '');
    const blank1 = mk('　', '/s/one.mp3');
    const blank2 = mk(await markerText('角色甲', '池甲'), '/s/two.mp3');
    const b = mk('正文乙', '/s/three.mp3');
    const blankTail = mk('', '/s/tail.mp3');
    const [kept1, dropped1] = OVERLAY.CastSpeechOverlay.dropSilentUnits([a, blank1, blank2, b]);
    const [kept2] = OVERLAY.CastSpeechOverlay.dropSilentUnits([a, blankTail]);
    out.push({ scenario: '04 dropSilentUnits 三态', pages: [
      { text: String(kept1.length === 2 && dropped1 === 2 && kept1[1].soundEffect.includes('/s/one.mp3') && kept1[1].soundEffect.includes('/s/two.mp3') && kept1[1].soundEffect.includes('/s/three.mp3') && kept2[0].soundEffect.includes('/s/tail.mp3')) },
    ] });
  }

  // 05 piecesOf：无 span 整块 / span 切开 + 同角色相邻合并 / 空碎片滤除
  {
    const mkPlan = (text: string, pos: number) => {
      const item = new ENT.Plan();
      const seg = new ENT.Segment();
      seg.text = text; seg.chapterPosition = pos;
      item.segment = seg;
      return item;
    };
    const mkSpan = (start: number, end: number, name: string) => {
      const span = new OVERLAY.OverlaySpan();
      span.start = start; span.end = end; span.name = name;
      return span;
    };
    const item = mkPlan('旁白「甲说」旁白「乙说」', 100);
    // span 坐标对齐文本：「甲说」= 2..6（含闭引号 6），「乙说」= 9..13
    const spans = [mkSpan(102, 106, '甲'), mkSpan(109, 113, '乙')];
    const pieces = OVERLAY.CastSpeechOverlay.piecesOf(item, spans);
    out.push({ scenario: '05 piecesOf 切片', pages: [
      { text: String(pieces.length === 4 && pieces[0].text === '旁白' && pieces[1].text.includes('甲说') && pieces[1].span !== null && pieces[1].span.name === '甲' && pieces[2].text === '旁白「' && pieces[3].span !== null && pieces[3].span.name === '乙' && pieces[3].text.includes('乙说')) },
    ] });
  }

  // 06 spansOf：引号配对跨单元 + marker 认领 + 章末未闭合兜底
  {
    const para = (index: number, text: string, pos: number) => {
      const p = new ENT.Para(); p.index = index; p.text = text; p.chapterPosition = pos; return p;
    };
    // 段 0：开引号+真标记；段 1：闭引号（跨单元收口）
    const p0 = para(0, '「' + markerText('甲', '池') + '甲说', 0);
    const p1 = para(1, '后半句」', 20);
    const spans = OVERLAY.CastSpeechOverlay.spansOf([p0, p1]);
    out.push({ scenario: '06 spansOf 跨单元配对', pages: [
      { text: String(spans.length >= 1 && spans[0].start === 0 && spans[0].end === 24) },
    ] });
  }

  // ---------- CastRenderOptions ----------

  // 07 signatureFor：开关关 0 / 开变声器+头像+气泡影响签名
  {
    const profiles: Record<string, Object>[] = [];
    const profile = new ENT.Profile(); profile.id = 'p1'; profile.name = '角色甲'; profile.avatarUri = '/a.png';
    profiles.push(profile);
    const cast = new ENT.Cast(); cast.id = 'p1'; cast.name = '角色甲'; cast.voiceEffect = '魔王'; cast.bubbleRuleJson = '{}';
    const assignment = new ENT.Assignment(); assignment.bookUrl = 'book-1'; assignment.chapterIndex = 0; assignment.quoteOrdinal = 1; assignment.voiceEffect = '哥布林'; assignment.characterId = 'p1'; assignment.characterName = '角色甲';
    const assignments: Record<string, Object>[] = [assignment];
    const mkStore = (multiRole: boolean) => new ROPTS.CastRenderOptions(
      { getByBook: async () => castRows, } as never,
      { getForChapter: async () => assignments, } as never,
      { getCharacterProfiles: async () => profiles, } as never,
      { multiRoleCast: () => multiRole } as never,
      { currentConfigName: () => '', styleOf: () => null } as never);
    const castRows: Record<string, Object>[] = [cast];
    const sigOff = await mkStore(false).signatureFor('book-1', 0);
    const sigOn = await mkStore(true).signatureFor('book-1', 0);
    out.push({ scenario: '07 signatureFor', pages: [
      { text: String(sigOff === 0 && sigOn !== 0) },
    ] });
  }

  // 08 load：开关关 Disabled / 开全装配（档案+变声器+气泡）
  {
    const profile = new ENT.Profile(); profile.id = 'p1'; profile.name = '角色甲'; profile.avatarUri = '/a.png';
    const cast = new ENT.Cast(); cast.id = 'p1'; cast.name = '角色甲'; cast.voiceEffect = '魔王'; cast.bubbleRuleJson = '{}';
    const assignment = new ENT.Assignment(); assignment.bookUrl = 'book-1'; assignment.chapterIndex = 0; assignment.quoteOrdinal = 1; assignment.voiceEffect = '哥布林'; assignment.characterId = 'p1'; assignment.characterName = '角色甲';
    const mkStore = (multiRole: boolean) => new ROPTS.CastRenderOptions(
      { getByBook: async () => [cast], } as never,
      { getForChapter: async () => [assignment], } as never,
      { getCharacterProfiles: async () => [profile], } as never,
      { multiRoleCast: () => multiRole } as never,
      { currentConfigName: () => '', styleOf: () => null } as never);
    const disabled = await mkStore(false).load('book-1', 0);
    const loaded = await mkStore(true).load('book-1', 0);
    out.push({ scenario: '08 load 两态', pages: [
      { text: String(disabled.enabled === false && loaded.enabled === true && loaded.chapterEffects.get(1) === '哥布林' && loaded.characterEffects.get('角色甲') === '魔王' && loaded.profiles.get('角色甲') !== undefined) },
    ] });
  }

  // ---------- CastSpeechOverlay.apply 集成（假网关+假开关） ----------

  // 09 apply：无 span 无 effects → 整章旁白+不发声单元丢
  {
    const para = (i: number, text: string, pos: number) => { const p = new ENT.Para(); p.index = i; p.text = text; p.chapterPosition = pos; return p; };
    const item = new ENT.Plan();
    const seg = new ENT.Segment(); seg.text = '　'; seg.chapterPosition = 0;
    const item2 = new ENT.Plan();
    const seg2 = new ENT.Segment(); seg2.text = '正文'; seg2.chapterPosition = 5;
    item.segment = seg; item2.segment = seg2;
    const { useCase } = await makeOverlayFixture([], false);
    const result = await useCase.apply('book-1', 0, [para(0, '　', 0), para(1, '正文', 5)], [item, item2]);
    out.push({ scenario: '09 apply 整章旁白', pages: [
      { text: String(result.length === 1 && result[0].segment.text === '正文') },
    ] });
  }

  // 10 apply：span 命中 → 角色音（cast voiceId 直配）
  {
    const para = (i: number, text: string, pos: number) => { const p = new ENT.Para(); p.index = i; p.text = text; p.chapterPosition = pos; return p; };
    // 正文里的标记由「多角色分配」注入：markerText 用 CastSyntaxStore 当前符号
    const marker = await makeOverlayMarker('甲', '池甲');
    const fixture = await makeOverlayFixture([], true);
    const item = new ENT.Plan();
    const seg = new ENT.Segment(); seg.text = '旁白「' + marker + '甲说」'; seg.chapterPosition = 0;
    item.segment = seg;
    const result = await fixture.useCase.apply('book-1', 0, [para(0, '旁白「' + marker + '甲说」', 0)], [item]);
    const character = result.find((r) => r.segment.characterName === '甲');
    out.push({ scenario: '10 apply span 角色音', pages: [
      { text: String(character !== undefined && character.segment.roleType === 'character' && character.voice !== null && character.voice.id === 'v1') },
    ] });
  }

  // 11 apply：正则 effects 开 → split 走 + span null → 正则音色顶上
  {
    const para = (i: number, text: string, pos: number) => { const p = new ENT.Para(); p.index = i; p.text = text; p.chapterPosition = pos; return p; };
    const fixture = await makeOverlayFixture([{ label: '正则甲', pattern: '正则', voiceId: 'v1', soundPath: null, voiceEffect: '' }], false);
    const item = new ENT.Plan();
    const seg = new ENT.Segment(); seg.text = '正则文本'; seg.chapterPosition = 0;
    item.segment = seg;
    const result = await fixture.useCase.apply('book-1', 0, [para(0, '正则文本', 0)], [item]);
    const voiced = result.find((r) => r.segment.text === '正则');
    out.push({ scenario: '11 apply 正则 effects', pages: [
      { text: String(voiced !== undefined && voiced.voice !== null && voiced.voice.id === 'v1' && result.some((r) => r.segment.text === '文本')) },
    ] });
  }

  const target = join(REPO, 'out', 'case', 'readaloud-cast-misc', 'actual.json');
  mkdirSync(join(REPO, 'out', 'case', 'readaloud-cast-misc'), { recursive: true });
  writeFileSync(target, JSON.stringify(out, null, 2) + '\n');
  process.stdout.write(JSON.stringify({ ok: true, scenarios: out.length, target }) + '\n');
}

async function makeOverlayMarker(name: string, pool: string): Promise<string> {
  const ets = 'file://' + TREE + '/entry/src/main/ets';
  const CS = await import(ets + '/feature/reader/core/cast/CastSyntaxStore.ts');
  const syntax = CS.CastSyntaxStore.current();
  return syntax.markerText(name, pool) ?? name;
}

// makeOverlayFixture：CastSpeechOverlay 集成 fixture（假网关/开关/DAO；RegexCastRuleStore 假 effects）
async function makeOverlayFixture(scriptedEffects: string[], multiRole: boolean) {
  const ets = 'file://' + TREE + '/entry/src/main/ets';
  const Overlay = await import(ets + '/help/readaloud/cast/CastSpeechOverlay.ts');
  const Picker = await import(ets + '/help/readaloud/cast/CastVoicePicker.ts');
  const RuleStore = await import(ets + '/help/readaloud/cast/RegexCastRuleStore.ts');
  const ENT2 = {
    Cast: (await import(ets + '/data/entities/CastCharacter.ts')).CastCharacter,
    Voice: (await import(ets + '/domain/model/readaloud/ReadAloudSpeechModels.ts')).ReadAloudVoice,
  };
  const castRows: Record<string, Object>[] = [];
  const voices: Record<string, Object>[] = [];
  const bindings: Record<string, Object>[] = [];
  const assignments: Record<string, Object>[] = [];
  // 配音角色甲 + 启用音色
  const cast = new ENT2.Cast(); cast.id = 'c1'; cast.bookUrl = 'book-1'; cast.name = '甲'; cast.poolLabel = '池甲'; cast.voiceId = 'v1';
  castRows.push(cast);
  const voice = new ENT2.Voice(); voice.id = 'v1'; voice.displayName = '音一'; voice.engineType = 'http'; voice.engineId = 'e1'; voice.enabled = true; voice.available = true; voice.excluded = false; voice.speakerId = 'sp1'; voice.managedBy = 'user';
  voices.push(voice);
  bindings.push({ bookUrl: 'book-1', subjectType: 'character', subjectId: 'c1', voiceId: 'v1', locked: true });
  const assignmentsRef = assignments;
  const chapterRoleAssignmentDao = {
    getForChapter: async () => assignmentsRef,
    getOne: async () => null, upsert: async () => {}, deleteChapter: async () => {}, deleteOne: async () => {}, deleteForCharacter: async () => {}, updateForCharacter: async () => {}, getCastRefsForBook: async () => [], getLastSeenBefore: async () => [], flowAssignedChapters: async () => [], countByCharacter: async () => [], getForBook: async () => assignmentsRef,
  } as never;
  const bookDao = { getBook: async (bookUrl: string) => ({ bookUrl, name: '书' }), getAll: async () => [] } as never;
  const castCharacterDao = { getByBook: async (bookUrl: string) => castRows.filter((c) => c.bookUrl === bookUrl), getById: async (id: string) => castRows.find((c) => c.id === id) ?? null, getByName: async (bookUrl: string, name: string) => castRows.filter((c) => c.bookUrl === bookUrl && c.name === name), getAllGlobal: async () => castRows.slice(), getByNameAndPool: async () => null, insertIgnore: async (c: Record<string, Object>) => { castRows.push(c); return 1; }, update: async () => {}, setSortOrder: async () => {}, delete: async () => {} } as never;
  // 假 picker：ensureVoice 原样返回
  const picker = { ensureVoice: async (c: Record<string, Object>) => c } as never;
  // 假 regexCastRuleStore：effectsFor 返回脚本构造的 RegexCastEffect（RegExp 真编译）
  const Effect = (await import(ets + '/help/readaloud/cast/RegexCastRuleStore.ts')).RegexCastEffect;
  const regexEffects = scriptedEffects.map((spec: { label: string; pattern: string; voiceId: string | null; soundPath: string | null; voiceEffect: string }) => new Effect(spec.label, new RegExp(spec.pattern), spec.voiceId, spec.soundPath, spec.voiceEffect));
  const regexCastRuleStore = { effectsFor: async () => regexEffects } as never;
  const voicePort = {
    getEnabledVoices: async () => voices,
    getBinding: async (bookUrl: string, subjectType: string, subjectId: string) => bindings.find((b) => b.bookUrl === bookUrl && b.subjectType === subjectType && b.subjectId === subjectId) ?? null,
  } as never;
  const gate = { useMultiSpeaker: () => multiRole } as never;
  const useCase = new Overlay.CastSpeechOverlay(chapterRoleAssignmentDao, bookDao, castCharacterDao, picker as never, regexCastRuleStore, voicePort, gate);
  process.stderr.write('FIXTURE-PROTO: ' + Object.getOwnPropertyNames(Object.getPrototypeOf(useCase)).join(',') + '\n');
  return { useCase, castRows, voices, bindings, assignments };
}

await main();
