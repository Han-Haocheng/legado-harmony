// cases/readaloud-b0-b1/src/scenarios.ts —— stages[1]：16 场景重放（规则引擎行为矩阵 + 模型行为）。
import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = join(fileURLToPath(import.meta.url), '..');
const REPO = join(HERE, '..', '..', '..');
const TREE = join(HERE, '..', '.tmp', 'tree');
type Scenario = { scenario: string; pages: { text: string }[] };

async function main(): Promise<void> {
  const ets = 'file://' + TREE + '/entry/src/main/ets';
  const IMPL = await import(ets + '/help/readaloud/cast/RegexCastRuleStore.ts');
  const SPLIT = await import(ets + '/help/readaloud/cast/RegexCastSplitter.ts');
  const TRANSFER = await import(ets + '/help/readaloud/cast/RegexCastTransfer.ts');
  const POOL = await import(ets + '/domain/model/readaloud/VoicePool.ts');
  const ROUTER = await import(ets + '/domain/model/readaloud/SpeechVoiceRouter.ts');
  const SESSION = await import(ets + '/domain/model/readaloud/ReadAloudSessionState.ts');
  const START = await import(ets + '/domain/model/readaloud/ReadAloudStartPosition.ts');
  const EMOTION = await import(ets + '/domain/model/readaloud/SpeechEmotion.ts');
  const CTTS = await import(ets + '/domain/model/readaloud/CloudTtsVoiceConfig.ts');
  const STTS = await import(ets + '/domain/model/readaloud/SystemTtsVoiceConfig.ts');
  const CPM = await import(ets + '/help/readaloud/cast/CastPoolModels.ts');
  const TYPES = {
    ...(await import(ets + '/model/audio/ReadAloudTypes.ts')),
    ...(await import(ets + '/domain/model/readaloud/ReadAloudSpeechModels.ts')),
    ...(await import(ets + '/domain/model/readaloud/HttpTtsCatalogDraft.ts')),
  };
  const QUEUE = await import(ets + '/domain/model/readaloud/ReadAloudPlaybackQueue.ts');
  const out: Scenario[] = [];

  // ---------- 批 0：模型 ----------

  // 01 VoicePool.fromGenderAge：精确命中 / 性别+未知年龄回退 / 全未知回中性
  {
    const exact = POOL.voicePoolFromGenderAge('male', 'young_adult');
    const fallback = POOL.voicePoolFromGenderAge('female', 'adult');
    const neutral = POOL.voicePoolFromGenderAge('unknown', 'unknown');
    const byGender = POOL.voicePoolFromGenderAge('male', 'unknown');
    const label = POOL.voicePoolLabelOf('female', 'elderly');
    out.push({ scenario: '01 VoicePool 回推矩阵', pages: [
      { text: exact.label + '|' + fallback.label + '|' + neutral.label + '|' + byGender.label + '|' + label },
    ] });
  }

  // 02 SpeechVoiceRouter：主音色可执行 → 用主音色（usedFallback=false）
  {
    const voice = new TYPES.ReadAloudVoice();
    voice.id = 'v1'; voice.engineType = 'http'; voice.engineId = 'e1';
    const cue = new QUEUE.ReadAloudPlaybackCue('t', 0, 1, 0, voice, [], TYPES.SpeechRoleType.Narrator, null);
    const route = ROUTER.speechVoiceRoute(cue, new Set(['http']),
      new ROUTER.SpeechEngineRoute('system', 'sys', ''), () => true);
    out.push({ scenario: '02 Router 主音色命中', pages: [
      { text: String(route.voice !== null && route.voice.id === 'v1' && route.usedFallback === false) },
    ] });
  }

  // 03 Router：主音色不可执行 → 回退列表第一个可执行的（usedFallback=true）
  {
    const main = new TYPES.ReadAloudVoice(); main.id = 'main'; main.engineType = 'cloud_tts';
    const fb1 = new TYPES.ReadAloudVoice(); fb1.id = 'fb1'; fb1.engineType = 'http';
    const cue = new QUEUE.ReadAloudPlaybackCue('t', 0, 1, 0, main, [fb1], TYPES.SpeechRoleType.Narrator, null);
    const route = ROUTER.speechVoiceRoute(cue, new Set(['http']),
      new ROUTER.SpeechEngineRoute('system', 'sys', ''), () => true);
    out.push({ scenario: '03 Router 回退列表命中', pages: [
      { text: String(route.voice !== null && route.voice.id === 'fb1' && route.usedFallback === true) },
    ] });
  }

  // 04 Router：全部不可执行 → 运行时默认音色
  {
    const voice = new TYPES.ReadAloudVoice(); voice.id = 'v1'; voice.engineType = 'http'; voice.enabled = false;
    const cue = new QUEUE.ReadAloudPlaybackCue('t', 0, 1, 0, voice, [], TYPES.SpeechRoleType.Narrator, null);
    const route = ROUTER.speechVoiceRoute(cue, new Set(['http']),
      new ROUTER.SpeechEngineRoute('system', 'sys1', 'sp'), () => true);
    out.push({ scenario: '04 Router 全部不可执行回默认', pages: [
      { text: String(route.voice !== null && route.voice.id === 'runtime-default:system:sys1:sp' && route.usedFallback === true) },
    ] });
  }

  // 05 Router：engineType 不在支持集 → 过滤掉
  {
    const main = new TYPES.ReadAloudVoice(); main.id = 'main'; main.engineType = 'system';
    const fb = new TYPES.ReadAloudVoice(); fb.id = 'fb'; fb.engineType = 'http'; fb.available = false;
    const cue = new QUEUE.ReadAloudPlaybackCue('t', 0, 1, 0, main, [fb], TYPES.SpeechRoleType.Narrator, null);
    const route = ROUTER.speechVoiceRoute(cue, new Set(['http']),
      new ROUTER.SpeechEngineRoute('system', 'sys', ''), () => true);
    out.push({ scenario: '05 Router 引擎类型过滤+不可用过滤', pages: [
      { text: String(route.voice !== null && route.voice.id === 'runtime-default:system:sys:' && route.usedFallback === true) },
    ] });
  }

  // 06 SpeechEmotion.fromStorage：命中 / 大小写不敏感 / 未命中回 Neutral
  {
    const hit = EMOTION.speechEmotionFromStorage('sad');
    const ci = EMOTION.speechEmotionFromStorage('CHEERFUL');
    const miss = EMOTION.speechEmotionFromStorage('nope');
    out.push({ scenario: '06 SpeechEmotion.fromStorage 三态', pages: [
      { text: String(hit.storageValue === 'sad' && ci.storageValue === 'cheerful' && miss.storageValue === 'neutral') },
    ] });
  }

  // 07 resolveReadAloudStartPosition：无章内位置直通 / 有章内位置换算
  {
    const direct = START.resolveReadAloudStartPosition(2, 5, null, () => 0, () => 0);
    const negative = START.resolveReadAloudStartPosition(2, -3, null, () => 0, () => 0);
    const converted = START.resolveReadAloudStartPosition(0, 0, 120,
      (cp) => cp === 120 ? 3 : 0, (pi) => pi === 3 ? 100 : 0);
    out.push({ scenario: '07 StartPosition 直通+换算', pages: [
      { text: String(direct.pageIndex === 2 && direct.offsetInPage === 5 && negative.offsetInPage === 0) },
      { text: String(converted.pageIndex === 3 && converted.offsetInPage === 20) },
    ] });
  }

  // 08 SessionState 默认值 + CloudTtsVoiceConfig/SystemTtsVoiceConfig 默认值
  {
    const state = new SESSION.ReadAloudSessionState();
    const cfg = new CTTS.CloudTtsVoiceConfig();
    const scfg = new STTS.SystemTtsVoiceConfig();
    out.push({ scenario: '08 Session/Config 默认值', pages: [
      { text: String(state.status === 'Idle' && state.timerMinutes === 0 && state.followReadAloudPosition === true) },
      { text: String(cfg.speed === 1 && cfg.volume === 1 && cfg.format === 'mp3' && cfg.automaticEmotion === null && scfg.speechRate === null) },
    ] });
  }

  // 09 CastPoolRow.usable：enabled && groupEnabled
  {
    const row = new CPM.CastPoolRow();
    row.enabled = true; row.groupEnabled = false;
    const a = row.usable;
    row.groupEnabled = true;
    const b = row.usable;
    out.push({ scenario: '09 CastPoolRow usable getter', pages: [
      { text: String(a === false && b === true) },
    ] });
  }

  // ---------- 批 1：规则引擎 ----------

  // 10 compile：开正则/关正则（字面量转义）/坏正则退字面量/空串 null
  {
    const on = IMPL.RegexCastRuleStore.compile('第[0-9]+章', true);
    const off = IMPL.RegexCastRuleStore.compile('第(一)章', false);
    const bad = IMPL.RegexCastRuleStore.compile('第[章', true);
    const blank = IMPL.RegexCastRuleStore.compile('  ', true);
    const onOk = on !== null && on.test('第12章');
    const offOk = off !== null && off.test('第(一)章') && !off.test('第一章');
    const badOk = bad !== null && bad.test('第[章');
    out.push({ scenario: '10 compile 四态', pages: [
      { text: String(onOk && offOk && badOk && blank === null) },
    ] });
  }

  // 11 split：换音色单独成块（普通文字块 + 音色块 + 普通文字块）
  {
    const effect = new IMPL.RegexCastEffect('规则甲', /甲+/);
    effect.voiceId = 'voice-1';
    const result = SPLIT.regexCastSplit(100, '前文甲甲后文', '前文甲甲后文', [effect]);
    const parts = result.parts.map((p) => p.text + '@' + p.voiceId).join('|');
    out.push({ scenario: '11 split 换音色成块', pages: [
      { text: String(result.parts.length === 3 && parts === '前文@null|甲甲@voice-1|后文@null' && result.parts[1].start === 102 && result.trailingSound === '') },
    ] });
  }

  // 12 split：音效（soundPath）→ 命中字符抠掉、延迟千分位挂后续块
  {
    const effect = new IMPL.RegexCastEffect('音效乙', /叮叮/);
    effect.soundPath = '/sounds/ding.mp3';
    // 叮叮在 10 个字符的段落中间：命中占比决定千分位
    const result = SPLIT.regexCastSplit(0, '零一二叮叮三四五', '零一二叮叮三四五', [effect]);
    out.push({ scenario: '12 split 音效抠字+千分位', pages: [
      { text: String(result.parts.length === 1 && result.parts[0].sound.startsWith('/sounds/ding.mp3#') && !result.parts[0].text.includes('叮叮')) },
    ] });
  }

  // 13 split：同位置重叠 → rank 优先；空命中（a*）不收
  {
    const high = new IMPL.RegexCastEffect('高优先', /甲乙/); high.voiceId = 'hi';
    const low = new IMPL.RegexCastEffect('低优先', /甲乙丙/); low.voiceId = 'lo';
    const result = SPLIT.regexCastSplit(0, '甲乙丙', '甲乙丙', [high, low]);
    const emptyHit = new IMPL.RegexCastEffect('空命中', /x*/); emptyHit.voiceId = 'e';
    const r2 = SPLIT.regexCastSplit(0, '正文', '正文', [emptyHit]);
    out.push({ scenario: '13 重叠 rank 优先 + 空命中不收', pages: [
      { text: String(result.parts.length === 2 && result.parts[0].text === '甲乙' && result.parts[0].voiceId === 'hi' && result.parts[1].text === '丙' && r2.parts[0].text === '正文') },
    ] });
  }

  // 14 split：只剩空白不成块 → trailingSound；整段被吃 → parts 空 + trailingSound
  {
    const effect = new IMPL.RegexCastEffect('尾部音效', /　+$/); effect.soundPath = '/s/tail.mp3';
    const r1 = SPLIT.regexCastSplit(0, '正文　　', '正文　　', [effect]);
    const whole = new IMPL.RegexCastEffect('整段音效', /.+/); whole.soundPath = '/s/all.mp3';
    const r2 = SPLIT.regexCastSplit(0, '全部吃掉', '全部吃掉', [whole]);
    out.push({ scenario: '14 尾部音效 trailing + 整段吃掉', pages: [
      { text: String(r1.parts.length === 1 && r1.parts[0].sound.includes('/s/tail.mp3') && r2.parts.length === 0 && r2.trailingSound === '/s/all.mp3') },
    ] });
  }

  // 15 mergeSound 去重
  {
    const merged = SPLIT.mergeSound('/a.mp3\n/b.mp3', '/b.mp3\n/c.mp3');
    out.push({ scenario: '15 mergeSound 去重保序', pages: [
      { text: String(merged === '/a.mp3\n/b.mp3\n/c.mp3') },
    ] });
  }

  // 16 Transfer.importGroups：同父同名复用 + 父在子后 + 孤儿挂未分组 + Transfer.importJson 判重/未解析
  {
    // 假 DAO：内存表
    interface GRow { id: string; name: string; parentId: string; order: number; enabled: boolean; updatedAt: number; }
    interface RRow { id: number; name: string; pattern: string; useRegex: boolean; poolKind: string; poolId: string; itemId: string; voiceEffect: string; groupId: string; enabled: boolean; order: number; scope: string | null; excludeScope: string | null; createdAt: number; updatedAt: number; }
    const groups: GRow[] = [];
    let ruleSeq = 0;
    const rules: RRow[] = [];
    const dao = {
      getGroups: async (): Promise<GRow[]> => groups.slice(),
      all: async (): Promise<RRow[]> => rules.slice(),
      insertGroup: async (g: GRow) => { groups.push(g); },
      insert: async (r: RRow) => { rules.push(r); ruleSeq += 1; },
      getGroupByName: async (parentId: string, name: string): Promise<GRow | null> => groups.find((g) => g.parentId === parentId && g.name === name) ?? null,
    };
    // 假 DAO：音色池（池一/音一）、BGM 池、音色表、书表
    const voicePools = [{ id: 'pool-1', name: '池一' }];
    const voiceMembers = [{ poolId: 'pool-1', voiceId: 'voice-a', enabled: true }];
    const voices = [{ id: 'voice-a', displayName: '音一' }, { id: 'voice-b', displayName: '音二' }];
    const bgmPools = [{ id: 'bgm-pool-1', name: '配乐池一' }];
    const voicePoolDao = {
      getAll: async () => voicePools,
      getMembers: async (poolId: string) => voiceMembers.filter((m) => m.poolId === poolId),
    };
    const bgmPoolDao = {
      getPools: async () => bgmPools,
      getAll: async () => [],
      getMembers: async () => [],
      getTrack: async () => null,
    };
    const readAloudVoiceDao = { getVoices: async () => voices };
    const transfer = new TRANSFER.RegexCastTransfer(dao as never, voicePoolDao as never, bgmPoolDao as never, readAloudVoiceDao as never);
    const payload = { kind: 'legado-regex-cast', version: 1, exportedAt: 0,
      groups: [
        { id: 'g-child', name: '子组', parentId: 'g-parent', order: 0, enabled: true },
        { id: 'g-parent', name: '父组', parentId: '', order: 0, enabled: true },
        { id: 'g-orphan', name: '孤儿', parentId: 'g-gone', order: 0, enabled: true },
      ],
      rules: [
        { name: '规则一', pattern: '甲', useRegex: true, poolKind: 'role', groupId: 'g-child', order: 0, enabled: true, poolName: '池一', itemName: '音一' },
        { name: '规则一', pattern: '甲', useRegex: true, poolKind: 'role', groupId: '', order: 1, enabled: true },
        { name: '规则二', pattern: '乙', useRegex: false, poolKind: 'bgm', groupId: '', order: 2, enabled: true, poolName: '不存在池' },
      ] };
    const summary = await transfer.importJson(JSON.stringify(payload));
    const groupNames = groups.map((g) => g.name + '@' + g.parentId).sort().join(',');
    out.push({ scenario: '16 Transfer 导入分组/判重/未解析', pages: [
      { text: groupNames },
      { text: String(summary.groups === 2 && summary.rules === 2 && summary.existingRules === 1 && summary.unresolvedTargets === 1) },
    ] });
  }

  const target = join(REPO, 'out', 'case', 'readaloud-b0-b1', 'actual.json');
  mkdirSync(join(REPO, 'out', 'case', 'readaloud-b0-b1'), { recursive: true });
  writeFileSync(target, JSON.stringify(out, null, 2) + '\n');
  process.stdout.write(JSON.stringify({ ok: true, scenarios: out.length, target }) + '\n');
}

await main();
