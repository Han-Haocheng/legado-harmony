import { Book } from '../../../data/entities/Book';
import { BookCharacterProfile } from '../../../data/entities/BookCharacterProfile';
import { CastCharacter } from '../../../data/entities/CastCharacter';
import { ChapterRoleAssignment } from '../../../data/entities/ChapterRoleAssignment';
import { BookKnowledgeDao } from '../../../data/dao/BookKnowledgeDao';
import { CastCharacterDao } from '../../../data/dao/CastCharacterDao';
import { ChapterRoleAssignmentDao } from '../../../data/dao/ChapterRoleAssignmentDao';
import { ReadAloudVoiceDao } from '../../../data/dao/ReadAloudVoiceDao';
import { BookChapterDao } from '../../../data/dao/BookChapterDao';
import { BookDao } from '../../../data/dao/BookDao';
import { VoicePoolStore } from './VoicePoolStore';
import { CastVoicePicker } from './CastVoicePicker';
import { CastProfileMirror } from './CastProfileMirror';
import { VoiceEffectStore, THOUGHT_EFFECT, VOICE_EFFECT_NONE } from '../effect/VoiceEffectStore';
import { CastMarkers } from '../../../feature/reader/core/cast/CastMarkers';
import { CastSyntaxStore } from '../../../feature/reader/core/cast/CastSyntaxStore';
import { util } from '@kit.ArkTS';

/**
 * CastAssignmentStore —— 上游 help/readaloud/cast/CastAssignmentStore.kt（418 行，object）逐项复刻。
 * 多角色分配标记的读写出口（分配悬浮窗与注入侧的数据入口）。
 *
 * 形态差异（本仓数据层约定）：Kotlin object + appDb -> 构造注入七 DAO + Store 依赖；
 * 上游 quoteText/thoughtOrdinals 直调 BookHelp.getContent + ContentProcessor.get + AppConfig ->
 * 构造注入 ChapterContentPort（平台替身：取「内容处理之后、标记注入之前」的段落，同批 3 口径）；
 * Kotlin Flow -> Promise 投影；UUID.randomUUID -> util.generateRandomUUID(true)。
 */

/**
 * 平台替身：上游 BookHelp.getContent + ContentProcessor.get(...) + AppConfig.adaptSpecialStyle
 * 的组合入口（bookUrl+chapterIndex → 处理后段落）。产品未接线时传 NoopChapterContentPort。
 */
export interface ChapterContentPort {
  /** 返回内容处理之后、标记注入之前的段落；取不到返回 null。 */
  anchorParagraphs(bookUrl: string, chapterIndex: number): string[] | null;
}

/** 产品未接线时的空实现（登记于 case README 证据边界）。 */
export class NoopChapterContentPort implements ChapterContentPort {
  anchorParagraphs(_bookUrl: string, _chapterIndex: number): string[] | null { return null; }
}

/** 上游 CastCandidate：候选角色（弹层下拉项）。 */
export class CastCandidate {
  id: string = '';
  name: string = '';
  poolLabel: string = '';
  voiceId: string = '';
  voiceEffect: string = '';
}

/** 上游 VoiceOption：候选音色。 */
export class VoiceOption {
  id: string = '';
  displayName: string = '';
  poolNames: Set<string> = new Set();
}

/** 上游 SheetData：分配弹层一次性数据。 */
export class SheetData {
  bookUrl: string = '';
  characters: CastCandidate[] = [];
  pools: string[] = [];
  voices: VoiceOption[] = [];
  assigned: boolean = false;
  initialCharacterId: string = '';
  initialName: string = '';
  initialPool: string = '';
  initialVoiceId: string = '';
  effects: string[] = [];
  initialVoiceEffect: string = '';
}

/** 上游 CastResult：确认/创建的结果。 */
export const CAST_RESULT_OK: string = 'OK';
export const CAST_RESULT_INVALID_NAME: string = 'INVALID_NAME';
export const CAST_RESULT_NOT_FOUND: string = 'NOT_FOUND';
export const CAST_RESULT_EXISTS: string = 'EXISTS';

export class CastAssignmentStore {
  private readonly castCharacterDao: CastCharacterDao;
  private readonly chapterRoleAssignmentDao: ChapterRoleAssignmentDao;
  private readonly readAloudVoiceDao: ReadAloudVoiceDao;
  private readonly bookKnowledgeDao: BookKnowledgeDao;
  private readonly bookChapterDao: BookChapterDao;
  private readonly bookDao: BookDao;
  private readonly voicePoolStore: VoicePoolStore;
  private readonly voicePicker: CastVoicePicker;
  private readonly profileMirror: CastProfileMirror;
  private readonly voiceEffectStore: VoiceEffectStore;
  private readonly memoryMirror: CastMemoryMirror;
  private readonly contentPort: ChapterContentPort;

  constructor(castCharacterDao: CastCharacterDao, chapterRoleAssignmentDao: ChapterRoleAssignmentDao,
    readAloudVoiceDao: ReadAloudVoiceDao, bookKnowledgeDao: BookKnowledgeDao,
    bookChapterDao: BookChapterDao, bookDao: BookDao, voicePoolStore: VoicePoolStore,
    voicePicker: CastVoicePicker, profileMirror: CastProfileMirror, voiceEffectStore: VoiceEffectStore,
    memoryMirror: CastMemoryMirror, contentPort: ChapterContentPort) {
    this.castCharacterDao = castCharacterDao;
    this.chapterRoleAssignmentDao = chapterRoleAssignmentDao;
    this.readAloudVoiceDao = readAloudVoiceDao;
    this.bookKnowledgeDao = bookKnowledgeDao;
    this.bookChapterDao = bookChapterDao;
    this.bookDao = bookDao;
    this.voicePoolStore = voicePoolStore;
    this.voicePicker = voicePicker;
    this.profileMirror = profileMirror;
    this.voiceEffectStore = voiceEffectStore;
    this.memoryMirror = memoryMirror;
    this.contentPort = contentPort;
  }

  /** 上游 labelsForChapter(bookUrl, chapterIndex)：章内「开引号序号 → 已分配标记全文」。 */
  async labelsForChapter(bookUrl: string, chapterIndex: number): Promise<Map<number, string>> {
    // 标记文本按用户配置的符号生成，注入前必须先装载
    CastSyntaxStore.current();
    const rows = await this.chapterRoleAssignmentDao.getForChapter(bookUrl, chapterIndex);
    const out = new Map<number, string>();
    for (const row of rows) {
      if (row.characterId === '' || row.characterName === '') continue;
      const marker = CastMarkers.markerText(row.characterName, row.voicePoolLabel);
      if (marker !== null) { out.set(row.quoteOrdinal, marker); }
    }
    return out;
  }

  /** 上游 migrateLegacyProfiles(bookUrl)：幂等导入官方档案为配音角色。 */
  async migrateLegacyProfiles(bookUrl: string): Promise<void> {
    const profiles = await this.bookKnowledgeDao.getCharacterProfiles(bookUrl, 500);
    let renamed = false;
    for (const profile of profiles) {
      if (profile.status !== 1) { continue; }
      if (await this.castCharacterDao.getById(profile.id) === null) {
        const binding = await this.readAloudVoiceDao.getBinding(bookUrl, 'character', profile.id);
        const voiceId = binding !== null ? binding.voiceId : '';
        const character = new CastCharacter();
        character.id = profile.id;
        character.bookUrl = bookUrl;
        character.name = profile.name;
        character.poolLabel = this.voicePoolStore.poolNameOrEmpty(profile.voiceAgeBand);
        character.voiceId = voiceId;
        character.createdAt = profile.createdAt;
        character.updatedAt = profile.updatedAt;
        await this.castCharacterDao.insertIgnore(character);
        continue;
      }
      // 官方那侧改了名字或池：按 id 抄档案的 name/voiceAgeBand（双向同步另一半）。
      const character = await this.castCharacterDao.getById(profile.id);
      const pool = this.voicePoolStore.poolNameOrEmpty(profile.voiceAgeBand);
      const trimmed = profile.name.trim();
      if (character !== null && trimmed !== '' && CastMarkers.isValidName(trimmed) &&
        (character.name !== trimmed || character.poolLabel !== pool) &&
        (await this.castCharacterDao.getByName(bookUrl, trimmed))
          .every((row) => row.id === character.id || row.poolLabel !== pool)) {
        const now = Date.now();
        const copy = new CastCharacter();
        Object.assign(copy, character);
        copy.name = trimmed;
        copy.poolLabel = pool;
        copy.updatedAt = now;
        await this.castCharacterDao.update(copy);
        await this.chapterRoleAssignmentDao.updateForCharacter(bookUrl, character.id, trimmed, pool, now);
        renamed = true;
      }
    }
    await this.profileMirror.backfillAll(bookUrl);
    if (renamed) {
      // 上游调 BookCastStore.reloadReaderChapter；本端重排入口在 Store 外（接线侧调）——
      // 避免 Store 间环依赖（BookCastStore 构造已含本 Store），登记 known-deviations。
    }
  }

  /** 上游 sheetData(bookUrl, chapterIndex, ordinal, loadCharacters)：分配弹层一次性数据。 */
  async sheetData(bookUrl: string, chapterIndex: number, ordinal: number, loadCharacters: boolean = true): Promise<SheetData> {
    CastSyntaxStore.current();
    await this.migrateLegacyProfiles(bookUrl);
    const data = new SheetData();
    data.bookUrl = bookUrl;
    if (loadCharacters) {
      for (const c of await this.castCharacterDao.getByBook(bookUrl)) {
        const candidate = new CastCandidate();
        candidate.id = c.id; candidate.name = c.name; candidate.poolLabel = c.poolLabel;
        candidate.voiceId = c.voiceId; candidate.voiceEffect = c.voiceEffect;
        data.characters.push(candidate);
      }
    }
    data.pools = await this.voicePoolStore.enabledPoolNames();
    const poolOf = await this.voicePoolStore.voicePoolMap();
    data.effects = await this.voiceEffectStore.enabledNames();
    for (const v of await this.readAloudVoiceDao.getEnabledVoices()) {
      const option = new VoiceOption();
      option.id = v.id; option.displayName = v.displayName;
      option.poolNames = poolOf.get(v.id) ?? new Set<string>();
      data.voices.push(option);
    }
    const assignment = await this.chapterRoleAssignmentDao.getOne(bookUrl, chapterIndex, ordinal);
    let character: CastCharacter | null = null;
    if (assignment !== null) { character = await this.castCharacterDao.getById(assignment.characterId); }
    data.assigned = assignment !== null;
    data.initialCharacterId = character !== null ? character.id : '';
    data.initialName = character !== null ? character.name : (assignment !== null ? assignment.characterName : '');
    data.initialPool = character !== null ? character.poolLabel : (assignment !== null ? assignment.voicePoolLabel : '');
    data.initialVoiceId = character !== null ? character.voiceId : '';
    data.effects = data.effects;
    // 这一栏回填的是**这一句**的段级值；空着就是「跟随角色全局」。
    data.initialVoiceEffect = assignment !== null ? assignment.voiceEffect : '';
    return data;
  }

  /**
   * 上游 quoteText(book, chapterIndex, ordinal)：本章第 ordinal 个一级对话的原文（试听用）。
   * 内容处理之后、标记注入之前的文本（ChapterContentPort 平台替身）。
   */
  async quoteText(book: Book, chapterIndex: number, ordinal: number): Promise<string | null> {
    if (ordinal < 0) return null;
    const paragraphs = this.contentPort.anchorParagraphs(book.bookUrl, chapterIndex);
    if (paragraphs === null) return null;
    const tracker = new CastMarkers.CastQuoteTracker();
    for (const paragraph of paragraphs) {
      const hits: Array<[number, number]> = [];
      for (let pos = 0; pos < paragraph.length; pos++) {
        if (tracker.feed(paragraph.charAt(pos))) {
          hits.push([tracker.lastCastOrdinal, pos]);
        }
      }
      let index = -1;
      for (let i = 0; i < hits.length; i++) { if (hits[i][0] === ordinal) { index = i; break; } }
      if (index < 0) continue;
      const start = hits[index][1];
      const end = index + 1 < hits.length ? hits[index + 1][1] : paragraph.length;
      const text = paragraph.substring(start, end).trim();
      return text !== '' ? text : null;
    }
    return null;
  }

  /**
   * 上游 confirm(...)：确认 = 分配这句话 + 更新已有角色（永不创建）。
   * voiceEffect 只写这一句的分配行，不动角色全局列。
   */
  async confirm(bookUrl: string, chapterIndex: number, quoteOrdinal: number,
    selectedCharacterId: string, characterName: string, voicePoolLabel: string,
    voiceId: string, voiceEffect: string = ''): Promise<string> {
    CastSyntaxStore.current();
    const name = characterName.trim();
    if (name === '' || !CastMarkers.isValidName(name)) return CAST_RESULT_INVALID_NAME;
    const pool = voicePoolLabel.trim().substring(0, 12);
    const target = await this.resolveCharacter(bookUrl, selectedCharacterId, name, pool);
    if (target === null) return CAST_RESULT_NOT_FOUND;
    const base = new CastCharacter();
    Object.assign(base, target);
    base.name = name; base.poolLabel = pool; base.voiceId = voiceId; base.updatedAt = Date.now();
    const updated = await this.voicePicker.ensureVoice(base);
    await this.castCharacterDao.update(updated);
    await this.profileMirror.ensure(updated);
    await this.voicePicker.bindUserVoice(updated);
    await this.memoryMirror.syncCharacterRow(bookUrl, target.name, updated.name, updated.poolLabel);
    await this.chapterRoleAssignmentDao.updateForCharacter(
      bookUrl, updated.id, updated.name, updated.poolLabel, updated.updatedAt);
    await this.assign(bookUrl, chapterIndex, quoteOrdinal, updated.id, updated.name, updated.poolLabel, voiceEffect);
    return CAST_RESULT_OK;
  }

  /** 上游 create(...)：创建 = 新增角色（身份 = 名字 + 池）并分配。同名同池已存在 EXISTS。 */
  async create(bookUrl: string, chapterIndex: number, quoteOrdinal: number,
    characterName: string, voicePoolLabel: string, voiceId: string,
    voiceEffect: string = ''): Promise<string> {
    CastSyntaxStore.current();
    const name = characterName.trim();
    if (name === '' || !CastMarkers.isValidName(name)) return CAST_RESULT_INVALID_NAME;
    const character = new CastCharacter();
    character.id = util.generateRandomUUID(true);
    character.bookUrl = bookUrl;
    character.name = name;
    character.poolLabel = voicePoolLabel.trim().substring(0, 12);
    character.voiceId = voiceId;
    if ((await this.castCharacterDao.insertIgnore(character)) <= 0) return CAST_RESULT_EXISTS;
    const withVoice = await this.voicePicker.ensureVoice(character);
    await this.profileMirror.ensure(withVoice);
    await this.voicePicker.bindUserVoice(withVoice);
    await this.assign(bookUrl, chapterIndex, quoteOrdinal, withVoice.id, withVoice.name, withVoice.poolLabel, voiceEffect);
    return CAST_RESULT_OK;
  }

  /** 上游 resolveCharacter(...)（private）：下拉选中 → 名字+池精确 → 名字唯一。 */
  private async resolveCharacter(bookUrl: string, selectedCharacterId: string,
    name: string, poolLabel: string): Promise<CastCharacter | null> {
    if (selectedCharacterId !== '') {
      const byId = await this.castCharacterDao.getById(selectedCharacterId);
      if (byId !== null && byId.bookUrl === bookUrl) return byId;
    }
    const byNamePool = await this.castCharacterDao.getByNameAndPool(bookUrl, name, poolLabel);
    if (byNamePool !== null) return byNamePool;
    const byName = await this.castCharacterDao.getByName(bookUrl, name);
    return byName.length === 1 ? byName[0] : null;
  }

  /**
   * 上游 assign(...)：记录一条分配；同键覆盖。唯一建行出口（confirm/create/AI 分配都走这里）。
   * thoughtQuote = 单引号台词；null = 现查 thoughtOrdinals。单引号那句首次分配默认套心声混响。
   */
  async assign(bookUrl: string, chapterIndex: number, quoteOrdinal: number,
    characterId: string, characterName: string, voicePoolLabel: string,
    voiceEffect: string = '', thoughtQuote: boolean | null = null): Promise<void> {
    const now = Date.now();
    const existing = await this.chapterRoleAssignmentDao.getOne(bookUrl, chapterIndex, quoteOrdinal);
    let effect = voiceEffect.trim().substring(0, 24);
    if (effect === '') {
      const isThought = thoughtQuote !== null ? thoughtQuote
        : (await this.thoughtOrdinals(bookUrl, chapterIndex)).has(quoteOrdinal);
      effect = existing === null && isThought ? await this.voiceEffectStore.usableName(THOUGHT_EFFECT) : VOICE_EFFECT_NONE;
    }
    const row = new ChapterRoleAssignment();
    row.bookUrl = bookUrl;
    row.chapterIndex = chapterIndex;
    row.quoteOrdinal = quoteOrdinal;
    row.characterId = characterId;
    row.characterName = characterName;
    row.voicePoolLabel = voicePoolLabel;
    row.voiceEffect = effect;
    row.createdAt = existing !== null ? existing.createdAt : now;
    row.updatedAt = now;
    await this.chapterRoleAssignmentDao.upsert(row);
  }

  /**
   * 上游 thoughtOrdinals(bookUrl, chapterIndex)：本章以单引号开口的锚点序号（心声台词）。
   * 段落来自 ChapterContentPort（平台替身）；正文取不到时返回空集。
   */
  async thoughtOrdinals(bookUrl: string, chapterIndex: number): Promise<Set<number>> {
    CastSyntaxStore.current();
    const book = await this.bookDao.getBook(bookUrl);
    if (book === null) return new Set<number>();
    const paragraphs = this.contentPort.anchorParagraphs(bookUrl, chapterIndex);
    if (paragraphs === null) return new Set<number>();
    const tracker = new CastMarkers.CastQuoteTracker();
    const ordinals = new Set<number>();
    for (const paragraph of paragraphs) {
      for (let pos = 0; pos < paragraph.length; pos++) {
        const ch = paragraph.charAt(pos);
        if (tracker.feed(ch) && CastMarkers.SingleQuoteOpens.has(ch)) {
          ordinals.add(tracker.lastCastOrdinal);
        }
      }
    }
    return ordinals;
  }

  /** 上游 flowAssignedChapters(bookUrl)：分配过角色的章节号（Kotlin Flow → Promise 投影）。 */
  async getAssignedChapters(bookUrl: string): Promise<Set<number>> {
    const chapters = await this.chapterRoleAssignmentDao.flowAssignedChapters(bookUrl);
    return new Set<number>(chapters);
  }

  /** 上游 deleteChapter(bookUrl, chapterIndex)：删除整章分配。 */
  async deleteChapter(bookUrl: string, chapterIndex: number): Promise<void> {
    await this.chapterRoleAssignmentDao.deleteChapter(bookUrl, chapterIndex);
  }

  /** 上游 unassign(bookUrl, chapterIndex, quoteOrdinal)：撤销一句话分配。 */
  async unassign(bookUrl: string, chapterIndex: number, quoteOrdinal: number): Promise<void> {
    await this.chapterRoleAssignmentDao.deleteOne(bookUrl, chapterIndex, quoteOrdinal);
  }
}
