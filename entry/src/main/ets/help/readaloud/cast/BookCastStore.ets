import { CastCharacter } from '../../../data/entities/CastCharacter';
import { CastCharacterDao } from '../../../data/dao/CastCharacterDao';
import { ChapterRoleAssignmentDao } from '../../../data/dao/ChapterRoleAssignmentDao';
import { ChapterRoleAssignment } from '../../../data/entities/ChapterRoleAssignment';
import { ReadAloudVoiceDao } from '../../../data/dao/ReadAloudVoiceDao';
import { BookKnowledgeDao } from '../../../data/dao/BookKnowledgeDao';
import { BookCastMemoryDao } from '../../../data/dao/BookCastMemoryDao';
import { CastMarkers } from '../../../feature/reader/core/cast/CastMarkers';
import { CastSyntaxStore } from '../../../feature/reader/core/cast/CastSyntaxStore';
import { BookVoiceBinding } from '../../../domain/model/readaloud/BookVoiceBinding';
import { VoicePoolStore } from './VoicePoolStore';
import { CastVoicePicker } from './CastVoicePicker';
import { CastProfileMirror } from './CastProfileMirror';
import { VoiceEffectStore } from '../effect/VoiceEffectStore';
import { CastAssignmentStore, CastCandidate } from './CastAssignmentStore';
import { CastMemoryMirror } from './CastMemoryMirror';
import { util } from '@kit.ArkTS';

/**
 * BookCastStore —— 上游 help/readaloud/cast/BookCastStore.kt（371 行，object）逐项复刻。
 * 书内分配表的数据出口（「人物与角色配音」页的本书配音角色一节）。
 *
 * 形态差异（本仓数据层约定）：Kotlin object + appDb -> 构造注入六 DAO + Store 依赖；
 * 上游 reloadReaderChapter 直调 ReadBook/BaseReadAloudService（UI/服务单例，平台替身）->
 * 构造注入 CastReloadPort（isCurrentBook/reloadCurrentChapter）；产品未接线时 NoopReloadPort。
 */

/** 平台替身：上游 ReadBook/BaseReadAloudService 的重排入口（控制层 2.2，不参与 golden）。 */
export interface CastReloadPort {
  /** bookUrl 是否是当前在读的书。 */
  isCurrentBook(bookUrl: string): boolean;
  /** 清分页窗口 + 解 loading + 从缓存重读（保位）；产品未接线时空实现。 */
  reloadCurrentChapter(bookUrl: string): void;
}

/** 产品未接线时的空实现（登记于 case README 证据边界）。 */
export class NoopReloadPort implements CastReloadPort {
  isCurrentBook(_bookUrl: string): boolean { return false; }
  reloadCurrentChapter(_bookUrl: string): void { /* 产品接线前空实现 */ }
}

/** 上游 BookCharacterRow：书内角色行（状态 + 分配章数 + 分配句数）。 */
export class BookCharacterRow {
  id: string = '';
  name: string = '';
  poolLabel: string = '';
  voiceId: string = '';
  voiceName: string = '';
  voiceEffect: string = '';
  sortOrder: number = 0;
  chapterCount: number = 0;
  lineCount: number = 0;
  bubbleRuleJson: string = '';
}

/** 上游 VoiceCandidate：行内编辑候选音色。 */
export class VoiceCandidate {
  id: string = '';
  displayName: string = '';
  poolNames: Set<string> = new Set();
}

/** 上游 EditBundle：行内编辑一次性数据。 */
export class EditBundle {
  pools: string[] = [];
  voices: VoiceCandidate[] = [];
  characters: CastCandidate[] = [];
  effects: string[] = [];
}

export class BookCastStore {
  private readonly castCharacterDao: CastCharacterDao;
  private readonly chapterRoleAssignmentDao: ChapterRoleAssignmentDao;
  private readonly readAloudVoiceDao: ReadAloudVoiceDao;
  private readonly bookKnowledgeDao: BookKnowledgeDao;
  private readonly bookCastMemoryDao: BookCastMemoryDao;
  private readonly voicePoolStore: VoicePoolStore;
  private readonly voicePicker: CastVoicePicker;
  private readonly profileMirror: CastProfileMirror;
  private readonly voiceEffectStore: VoiceEffectStore;
  private readonly assignmentStore: CastAssignmentStore;
  private readonly memoryMirror: CastMemoryMirror;
  private readonly reloadPort: CastReloadPort;

  constructor(castCharacterDao: CastCharacterDao, chapterRoleAssignmentDao: ChapterRoleAssignmentDao,
    readAloudVoiceDao: ReadAloudVoiceDao, bookKnowledgeDao: BookKnowledgeDao,
    bookCastMemoryDao: BookCastMemoryDao, voicePoolStore: VoicePoolStore, voicePicker: CastVoicePicker,
    profileMirror: CastProfileMirror, voiceEffectStore: VoiceEffectStore,
    assignmentStore: CastAssignmentStore, memoryMirror: CastMemoryMirror, reloadPort: CastReloadPort) {
    this.castCharacterDao = castCharacterDao;
    this.chapterRoleAssignmentDao = chapterRoleAssignmentDao;
    this.readAloudVoiceDao = readAloudVoiceDao;
    this.bookKnowledgeDao = bookKnowledgeDao;
    this.bookCastMemoryDao = bookCastMemoryDao;
    this.voicePoolStore = voicePoolStore;
    this.voicePicker = voicePicker;
    this.profileMirror = profileMirror;
    this.voiceEffectStore = voiceEffectStore;
    this.assignmentStore = assignmentStore;
    this.memoryMirror = memoryMirror;
    this.reloadPort = reloadPort;
  }

  /** 上游 rowsForBook(bookUrl)：书内角色行 + 每角色分配章数/句数。 */
  async rowsForBook(bookUrl: string): Promise<BookCharacterRow[]> {
    CastSyntaxStore.current();
    await this.assignmentStore.migrateLegacyProfiles(bookUrl);
    const characters = await this.castCharacterDao.getByBook(bookUrl);
    if (characters.length === 0) return [];
    const filled: CastCharacter[] = [];
    for (const c of characters) { filled.push(await this.voicePicker.ensureVoice(c)); }
    const voices = new Map<string, string>();
    for (const v of await this.readAloudVoiceDao.getVoices()) { voices.set(v.id, v.displayName); }
    const assignments = new Map<string, ChapterRoleAssignment[]>();
    for (const a of await this.chapterRoleAssignmentDao.getForBook(bookUrl)) {
      if (a.characterId === '') continue;
      const bucket = assignments.get(a.characterId);
      if (bucket === undefined) { assignments.set(a.characterId, [a]); } else { bucket.push(a); }
    }
    const out: BookCharacterRow[] = [];
    for (const c of filled) {
      const rows = assignments.get(c.id) ?? [];
      const row = new BookCharacterRow();
      row.id = c.id;
      row.name = c.name;
      row.poolLabel = c.poolLabel;
      row.voiceId = c.voiceId;
      row.voiceName = voices.get(c.voiceId) ?? '';
      row.voiceEffect = c.voiceEffect;
      row.sortOrder = c.sortOrder;
      row.bubbleRuleJson = c.bubbleRuleJson;
      row.chapterCount = new Set(rows.map((a) => a.chapterIndex)).size;
      row.lineCount = rows.length;
      out.push(row);
    }
    return out;
  }

  /** 上游 saveCharacterOrder(bookUrl, characterIds)：拖动排序整表重编号。 */
  async saveCharacterOrder(bookUrl: string, characterIds: string[]): Promise<void> {
    const ordered = new Set<string>(characterIds);
    for (let index = 0; index < characterIds.length; index++) {
      await this.castCharacterDao.setSortOrder(characterIds[index], index + 1);
    }
    for (const row of await this.castCharacterDao.getByBook(bookUrl)) {
      if (!ordered.has(row.id) && row.sortOrder !== 0) {
        await this.castCharacterDao.setSortOrder(row.id, 0);
      }
    }
  }

  /** 上游 editBundle(bookUrl)：行内编辑一次性数据。 */
  async editBundle(bookUrl: string): Promise<EditBundle> {
    await this.voicePoolStore.ensureSeeded();
    const bundle = new EditBundle();
    bundle.pools = await this.voicePoolStore.enabledPoolNames();
    const poolOf = await this.voicePoolStore.voicePoolMap();
    for (const v of await this.readAloudVoiceDao.getEnabledVoices()) {
      const candidate = new VoiceCandidate();
      candidate.id = v.id;
      candidate.displayName = v.displayName;
      candidate.poolNames = poolOf.get(v.id) ?? new Set<string>();
      bundle.voices.push(candidate);
    }
    for (const c of await this.castCharacterDao.getByBook(bookUrl)) {
      const candidate = new CastCandidate();
      candidate.id = c.id; candidate.name = c.name; candidate.poolLabel = c.poolLabel;
      candidate.voiceId = c.voiceId; candidate.voiceEffect = c.voiceEffect;
      bundle.characters.push(candidate);
    }
    bundle.effects = await this.voiceEffectStore.enabledNames();
    return bundle;
  }

  /**
   * 上游 updateCharacter(...)：分配表内编辑角色状态（确认语义），同步所有引用行。
   * voiceEffect 是角色级全局值，存 cast_characters.voiceEffect 这一列。
   */
  async updateCharacter(bookUrl: string, characterId: string, name: string, poolLabel: string,
    voiceId: string, voiceEffect: string): Promise<boolean> {
    CastSyntaxStore.current();
    const trimmed = name.trim();
    if (trimmed === '' || !CastMarkers.isValidName(trimmed)) return false;
    const character = await this.castCharacterDao.getById(characterId);
    if (character === null) return false;
    const pool = poolLabel.trim().substring(0, 12);
    if (character.name !== trimmed || character.poolLabel !== pool) {
      const clash = (await this.castCharacterDao.getByName(bookUrl, trimmed))
        .some((row) => row.id !== characterId && row.poolLabel === pool);
      if (clash) return false;
    }
    const base = new CastCharacter();
    Object.assign(base, character);
    base.name = trimmed;
    base.poolLabel = pool;
    base.voiceId = voiceId;
    base.voiceEffect = voiceEffect.trim().substring(0, 24);
    base.updatedAt = Date.now();
    const updated = await this.voicePicker.ensureVoice(base);
    await this.castCharacterDao.update(updated);
    await this.profileMirror.ensure(updated);
    if (updated.voiceEffect !== character.voiceEffect) {
      // 朗读侧的快照按预设表版本失效，不改这里新变声要等重启才听得到
      await this.voiceEffectStore.invalidateCharacters();
    }
    await this.chapterRoleAssignmentDao.updateForCharacter(
      bookUrl, updated.id, updated.name, updated.poolLabel, updated.updatedAt);
    // 挑的音色写进绑定（手动锁定），两套 id 都写；不带条件判断——两边已不一致时拉回当前份。
    await this.voicePicker.bindUserVoice(updated);
    // 池与名字是 AI 下一趟填人的依据：不带着旧名去改那一行，下一趟 AI 就照旧名再建一个。
    await this.memoryMirror.syncCharacterRow(bookUrl, character.name, updated.name, updated.poolLabel);
    if (updated.name !== character.name || updated.poolLabel !== character.poolLabel ||
      updated.voiceEffect !== character.voiceEffect) {
      // 只有正文里看得见的那几栏要重排（名字/池写在胶囊上、变声器是徽记）。
      this.reloadReaderChapter(bookUrl);
    }
    return true;
  }

  /** 上游 updateBubble(bookUrl, characterId, bubbleJson)：设/清气泡（null = 清掉）。 */
  async updateBubble(bookUrl: string, characterId: string, bubbleJson: string | null): Promise<boolean> {
    const character = await this.castCharacterDao.getById(characterId);
    if (character === null) return false;
    if (character.bookUrl !== bookUrl) return false;
    const json = bubbleJson === null ? '' : bubbleJson.trim();
    if (json === character.bubbleRuleJson) return true;
    const copy = new CastCharacter();
    Object.assign(copy, character);
    copy.bubbleRuleJson = json;
    copy.updatedAt = Date.now();
    await this.castCharacterDao.update(copy);
    // 气泡画在分页出来的那一遍里，不重排就还是旧样子
    this.reloadReaderChapter(bookUrl);
    return true;
  }

  /** 上游 createCharacter(...)：分配表内新建角色（不绑定句子）。 */
  async createCharacter(bookUrl: string, name: string, poolLabel: string, voiceId: string): Promise<boolean> {
    CastSyntaxStore.current();
    const trimmed = name.trim();
    if (trimmed === '' || !CastMarkers.isValidName(trimmed)) return false;
    const pool = poolLabel.trim().substring(0, 12);
    if (await this.castCharacterDao.getByNameAndPool(bookUrl, trimmed, pool) !== null) return false;
    const character = new CastCharacter();
    character.id = util.generateRandomUUID(true);
    character.bookUrl = bookUrl;
    character.name = trimmed;
    character.poolLabel = pool;
    character.voiceId = voiceId;
    if ((await this.castCharacterDao.insertIgnore(character)) <= 0) return false;
    const withVoice = await this.voicePicker.ensureVoice(character);
    await this.profileMirror.ensure(withVoice);
    // 新建时就挑了音色的，绑定要一起写。
    await this.voicePicker.bindUserVoice(withVoice);
    return true;
  }

  /**
   * 上游 deleteCharacter(bookUrl, characterId, name)：删书内角色，五处残留一次清干净。
   * 档案硬删 + 关系与事件一起清；两套 id（角色行 id / 档案 id）都认。
   */
  async deleteCharacter(bookUrl: string, characterId: string, name: string | null = null): Promise<void> {
    const character = await this.castCharacterDao.getById(characterId);
    await this.chapterRoleAssignmentDao.deleteForCharacter(bookUrl, characterId);
    const profileById = await this.bookKnowledgeDao.getCharacterProfile(bookUrl, characterId);
    let doomedName: string | null = null;
    if (character !== null) { doomedName = character.name; }
    else if (profileById !== null) { doomedName = profileById.name; }
    else if (name !== null && name.trim() !== '') { doomedName = name.trim(); }
    await this.forgetVoiceBinding(bookUrl, characterId);
    if (profileById !== null) { await this.forgetVoiceBinding(bookUrl, profileById.id); }
    let profile: import('../../../data/entities/BookCharacterProfile').BookCharacterProfile | null = null;
    if (doomedName !== null) {
      const found = await this.bookKnowledgeDao.getCharacterProfile(bookUrl, doomedName);
      if (found !== null && found.bookUrl === bookUrl) profile = found;
    }
    if (profile !== null) {
      await this.forgetVoiceBinding(bookUrl, profile.id);
      await this.bookKnowledgeDao.deleteCharacterProfile(bookUrl, profile.id);
      // 档案是硬删，关系与事件不能留成孤儿行；只在档案此刻仍存在时清。
      await this.bookKnowledgeDao.deleteRelationsForCharacter(profile.id);
      await this.bookKnowledgeDao.deleteEventsForCharacter(bookUrl, profile.id);
    }
    if (doomedName !== null) { await this.dropMemoryLine(bookUrl, doomedName); }
    await this.voiceEffectStore.forgetCharacter(characterId);
    if (profileById !== null) { await this.voiceEffectStore.forgetCharacter(profileById.id); }
    await this.castCharacterDao.delete(characterId);
    if (name !== null) {
      for (const row of await this.castCharacterDao.getByName(bookUrl, name)) {
        if (row.id !== characterId) { await this.deleteCharacter(bookUrl, row.id); }
      }
    }
  }

  /**
   * 上游 syncFromProfile(bookUrl, profileId, name, poolLabel)：官方人物页改名/换池 → 配音侧跟着改。
   * 返回是否真的写了这一行（重排交给调用方）。
   */
  async syncFromProfile(bookUrl: string, profileId: string, name: string, poolLabel: string): Promise<boolean> {
    const trimmed = name.trim();
    if (trimmed === '' || !CastMarkers.isValidName(trimmed)) return false;
    const pool = poolLabel.trim().substring(0, 12);
    const character = await this.castCharacterDao.getById(profileId);
    if (character === null) return false;
    if (character.bookUrl !== bookUrl || (character.name === trimmed && character.poolLabel === pool)) {
      return false;
    }
    const clash = (await this.castCharacterDao.getByName(bookUrl, trimmed))
      .some((row) => row.id !== character.id && row.poolLabel === pool);
    if (clash) return false;
    const base = new CastCharacter();
    Object.assign(base, character);
    base.name = trimmed;
    base.poolLabel = pool;
    base.updatedAt = Date.now();
    const updated = await this.voicePicker.ensureVoice(base);
    await this.castCharacterDao.update(updated);
    await this.chapterRoleAssignmentDao.updateForCharacter(
      bookUrl, updated.id, updated.name, updated.poolLabel, updated.updatedAt);
    return true;
  }

  /** 上游 forgetVoiceBinding(bookUrl, subjectId)（private）。 */
  private async forgetVoiceBinding(bookUrl: string, subjectId: string): Promise<void> {
    const binding = await this.readAloudVoiceDao.getBinding(bookUrl, BookVoiceBinding.SUBJECT_CHARACTER, subjectId);
    if (binding !== null) { await this.readAloudVoiceDao.deleteBinding(binding); }
  }

  /** 上游 dropMemoryLine(bookUrl, name)（private）：本书记忆里删掉这个主名那一行。 */
  private async dropMemoryLine(bookUrl: string, name: string): Promise<void> {
    const row = await this.bookCastMemoryDao.get(bookUrl);
    if (row === null) return;
    const kept = row.memory.split('\n').map((l: string) => l.trim())
      .filter((l: string) => l !== '' && l.split(/[｜|]/)[0].trim() !== name)
      .join('\n');
    if (kept === row.memory) return;
    const copy = new (row.constructor as new () => typeof row)();
    Object.assign(copy, row);
    copy.memory = kept;
    await this.bookCastMemoryDao.upsert(copy);
  }

  /**
   * 上游 reloadReaderChapter(bookUrl)：改完角色让正在读的这一章重排。
   * 平台替身（CastReloadPort）：ReadBook/BaseReadAloudService 是控制层单例，
   * 本端按端口注入；绝不能碰正文缓存（上游注释口径保留）。
   */
  reloadReaderChapter(bookUrl: string): void {
    if (!this.reloadPort.isCurrentBook(bookUrl)) return;
    this.reloadPort.reloadCurrentChapter(bookUrl);
  }
}
