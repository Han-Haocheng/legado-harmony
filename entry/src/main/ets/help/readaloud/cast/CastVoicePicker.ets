import { CastCharacter } from '../../../data/entities/CastCharacter';
import { BookVoiceBindingEntity } from '../../../data/entities/BookVoiceBindingEntity';
import { BookKnowledgeDao } from '../../../data/dao/BookKnowledgeDao';
import { CastCharacterDao } from '../../../data/dao/CastCharacterDao';
import { ReadAloudVoiceDao } from '../../../data/dao/ReadAloudVoiceDao';

import { VoicePoolStore } from './VoicePoolStore';
import { util } from '@kit.ArkTS';
import { BookVoiceBinding } from '../../../domain/model/readaloud/ReadAloudSpeechModels';


/**
 * CastVoicePicker —— 上游 help/readaloud/cast/CastVoicePicker.kt（124 行，object）逐项复刻。
 * 角色音色的本地自动选择（不联网、不调 AI）：池内启用的音色里挑本书用得最少的一批随机取。
 *
 * 形态差异（本仓数据层约定）：Kotlin object + appDb -> 构造注入三 DAO + VoicePoolStore；
 * 上游 ReadConfig.useMultiSpeaker/multiRoleCast 开关 -> 构造注入 CastGatePort（hasGate()：
 * 多角色分配表/朗读是否开启）；UUID.randomUUID -> util.generateRandomUUID(true)。
 */

/** 上游 ReadConfig 的两个开关投影（多角色功能是否开）。 */
export interface CastGatePort {
  /** useMultiSpeaker || multiRoleCast（任一开 = 可以补选）。 */
  canAutoPick(): boolean;
}

/** 上游 data class copy() 的投影：BookVoiceBindingEntity 全字段浅拷贝。 */
function copyBinding(source: BookVoiceBindingEntity): BookVoiceBindingEntity {
  const copy = new BookVoiceBindingEntity();
  copy.bookUrl = source.bookUrl;
  copy.subjectType = source.subjectType;
  copy.subjectId = source.subjectId;
  copy.voiceId = source.voiceId;
  copy.locked = source.locked;
  copy.source = source.source;
  copy.confidence = source.confidence;
  copy.createdAt = source.createdAt;
  copy.updatedAt = source.updatedAt;
  return copy;
}

export class CastVoicePicker {
  private readonly castCharacterDao: CastCharacterDao;
  private readonly readAloudVoiceDao: ReadAloudVoiceDao;
  private readonly bookKnowledgeDao: BookKnowledgeDao;
  private readonly voicePoolStore: VoicePoolStore;
  private readonly gate: CastGatePort;

  constructor(castCharacterDao: CastCharacterDao, readAloudVoiceDao: ReadAloudVoiceDao,
    bookKnowledgeDao: BookKnowledgeDao, voicePoolStore: VoicePoolStore, gate: CastGatePort) {
    this.castCharacterDao = castCharacterDao;
    this.readAloudVoiceDao = readAloudVoiceDao;
    this.bookKnowledgeDao = bookKnowledgeDao;
    this.voicePoolStore = voicePoolStore;
    this.gate = gate;
  }

  /** 上游 ensureVoice(character)：没选音色或音色已删时按池就近补一个。 */
  async ensureVoice(character: CastCharacter): Promise<CastCharacter> {
    if (character.poolLabel === '') return character;
    const picked = character.voiceId !== '';
    const stale = picked && (await this.readAloudVoiceDao.getVoice(character.voiceId)) === null;
    if (picked && !stale) return character;
    if (!picked && !this.gate.canAutoPick()) return character;
    const poolVoices = await this.voicePoolStore.enabledVoiceIdsOfPool(character.poolLabel);
    if (poolVoices.length === 0) return character;
    const usage = new Map<string, number>();
    for (const row of await this.castCharacterDao.getByBook(character.bookUrl)) {
      if (row.id !== character.id && row.voiceId !== '') {
        usage.set(row.voiceId, (usage.get(row.voiceId) ?? 0) + 1);
      }
    }
    const candidates = this.leastUsedVoices(poolVoices, usage);
    const voiceId = candidates[Math.floor(Math.random() * candidates.length)];
    const updated = character.copy();
    updated.voiceId = voiceId;
    updated.updatedAt = Date.now();
    await this.castCharacterDao.update(updated);
    await this.syncBinding(updated, stale);
    return updated;
  }

  /** 上游 leastUsedVoices(poolVoices, usage)（internal）：池内用得最少的那一批。 */
  leastUsedVoices(poolVoices: string[], usage: Map<string, number>): string[] {
    let least = Number.MAX_VALUE;
    for (const id of poolVoices) { least = Math.min(least, usage.get(id) ?? 0); }
    return poolVoices.filter((id: string) => (usage.get(id) ?? 0) === least);
  }

  /** 上游 bindUserVoice(character)：用户挑的音色写进 book_voice_bindings（两套主体 id 都写）。 */
  async bindUserVoice(character: CastCharacter): Promise<void> {
    const bookUrl = character.bookUrl;
    const voiceId = character.voiceId;
    if (bookUrl === '' || character.id === '') return;
    const subjectIds: string[] = [character.id];
    for (const profile of await this.bookKnowledgeDao.getCharacterProfiles(bookUrl, 500)) {
      if (profile.bookUrl === bookUrl && profile.name === character.name && !subjectIds.includes(profile.id)) {
        subjectIds.push(profile.id);
      }
    }
    const now = Date.now();
    for (const subjectId of subjectIds) {
      const existing = await this.readAloudVoiceDao.getBinding(bookUrl, BookVoiceBinding.SUBJECT_CHARACTER, subjectId);
      if (voiceId === '') {
        if (existing !== null) { await this.readAloudVoiceDao.deleteBinding(existing); }
        continue;
      }
      if (existing !== null && existing.voiceId === voiceId && existing.locked) continue;
      if (existing !== null) {
        const copy = copyBinding(existing);
        copy.voiceId = voiceId;
        copy.locked = true;
        copy.updatedAt = now;
        await this.readAloudVoiceDao.upsertBinding(copy);
      } else {
        const row = new BookVoiceBindingEntity();
        row.bookUrl = bookUrl;
        row.subjectType = BookVoiceBinding.SUBJECT_CHARACTER;
        row.subjectId = subjectId;
        row.voiceId = voiceId;
        row.locked = true;
        await this.readAloudVoiceDao.upsertBinding(row);
      }
    }
  }

  /**
   * 上游 syncBinding(character, force)（private）：角色音色镜像到绑定（发音链路权威读取处）。
   * 只有本书存在同名/同 id 档案时才写；用户锁定不覆盖（force = 音色已删）。
   */
  private async syncBinding(character: CastCharacter, force: boolean): Promise<void> {
    let profile: import('../../../data/entities/BookCharacterProfile').BookCharacterProfile | null = null;
    const profiles = await this.bookKnowledgeDao.getCharacterProfile(character.bookUrl, character.name);
    profile = profiles;
    if (profile === null) return;
    const existing = await this.readAloudVoiceDao.getBinding(character.bookUrl, BookVoiceBinding.SUBJECT_CHARACTER, profile.id);
    if (existing !== null && existing.locked && !force) return;
    if (existing === null || existing.voiceId !== character.voiceId) {
      if (existing !== null) {
        const copy = copyBinding(existing);
        copy.voiceId = character.voiceId;
        copy.updatedAt = Date.now();
        await this.readAloudVoiceDao.upsertBinding(copy);
      } else {
        const row = new BookVoiceBindingEntity();
        row.bookUrl = character.bookUrl;
        row.subjectType = BookVoiceBinding.SUBJECT_CHARACTER;
        row.subjectId = profile.id;
        row.voiceId = character.voiceId;
        await this.readAloudVoiceDao.upsertBinding(row);
      }
    }
  }
}
