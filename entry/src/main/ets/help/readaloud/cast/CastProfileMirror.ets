import { BookCharacterProfile } from '../../../data/entities/BookCharacterProfile';
import { CastCharacter } from '../../../data/entities/CastCharacter';
import { BookKnowledgeDao } from '../../../data/dao/BookKnowledgeDao';
import { CastCharacterDao } from '../../../data/dao/CastCharacterDao';
import { VoicePoolStore } from './VoicePoolStore';

/**
 * CastProfileMirror —— 上游 help/readaloud/cast/CastProfileMirror.kt（67 行，object）逐项复刻。
 * 配音角色并入官方人物档案：分配出去的人物在「人物」页要看得见。
 * 新建角色时档案 id 直接用角色 id；池名写进 voiceAgeBand 列。
 *
 * 形态差异：Kotlin object + appDb -> 构造注入两 DAO + VoicePoolStore；
 * BookCharacterProfile.STATUS_ACTIVE/SOURCE_USER（BookKnowledge.kt:39/上游实体）->
 * 本文件字面量 + 锚（产品实体无 companion 常量）。
 */

/** 上游 BookCharacterProfile.STATUS_ACTIVE（BookKnowledge.kt:39）。 */
const STATUS_ACTIVE: number = 1;
/** 上游 BookCharacterProfile.SOURCE_USER。 */
const SOURCE_USER: string = 'user';

export class CastProfileMirror {
  private readonly castCharacterDao: CastCharacterDao;
  private readonly bookKnowledgeDao: BookKnowledgeDao;
  private readonly voicePoolStore: VoicePoolStore;

  constructor(castCharacterDao: CastCharacterDao, bookKnowledgeDao: BookKnowledgeDao, voicePoolStore: VoicePoolStore) {
    this.castCharacterDao = castCharacterDao;
    this.bookKnowledgeDao = bookKnowledgeDao;
    this.voicePoolStore = voicePoolStore;
  }

  /** 上游 backfillAll(bookUrl)：本书所有配音角色补一遍档案。 */
  async backfillAll(bookUrl: string): Promise<void> {
    if (bookUrl === '') return;
    for (const character of await this.castCharacterDao.getByBook(bookUrl)) {
      await this.ensure(character);
    }
  }

  /** 上游 ensure(character)：按 id 找档案，按名字兜底只认名字完全相等。 */
  async ensure(character: CastCharacter): Promise<void> {
    if (character.name === '') return;
    const bookUrl = character.bookUrl;
    let target: BookCharacterProfile | null = await this.bookKnowledgeDao.getCharacterProfile(bookUrl, character.id);
    if (target !== null && target.bookUrl !== bookUrl) target = null;
    if (target === null) {
      const profiles = await this.bookKnowledgeDao.getCharacterProfiles(bookUrl, 500);
      for (const profile of profiles) {
        if (profile.bookUrl === bookUrl && profile.name === character.name && profile.id !== character.id) {
          target = profile;
          break;
        }
      }
    }
    const now = Date.now();
    if (target !== null) {
      const sameIdentity = target.name === character.name &&
        this.voicePoolStore.poolNameOrEmpty(target.voiceAgeBand) === character.poolLabel;
      if (sameIdentity && target.status === STATUS_ACTIVE) return;
      const copy = new BookCharacterProfile();
      copy.id = target.id;
      copy.bookUrl = target.bookUrl;
      copy.name = target.name;
      copy.aliasesJson = target.aliasesJson;
      copy.avatarUri = target.avatarUri;
      copy.tagsJson = target.tagsJson;
      copy.role = target.role;
      copy.voiceGender = target.voiceGender;
      copy.voiceAgeBand = target.voiceAgeBand;
      copy.personality = target.personality;
      copy.summary = target.summary;
      copy.status = target.status;
      copy.source = target.source;
      copy.confidence = target.confidence;
      copy.schemaVersion = target.schemaVersion;
      copy.createdAt = target.createdAt;
      copy.updatedAt = target.updatedAt;
      copy.name = character.name;
      copy.voiceAgeBand = character.poolLabel;
      copy.status = STATUS_ACTIVE;
      copy.updatedAt = now;
      await this.bookKnowledgeDao.upsertCharacterProfile(copy);
      return;
    }
    const row = new BookCharacterProfile();
    row.id = character.id;
    row.bookUrl = bookUrl;
    row.name = character.name;
    row.voiceAgeBand = character.poolLabel;
    row.source = SOURCE_USER;
    row.createdAt = character.createdAt;
    row.updatedAt = now;
    await this.bookKnowledgeDao.upsertCharacterProfile(row);
  }
}
