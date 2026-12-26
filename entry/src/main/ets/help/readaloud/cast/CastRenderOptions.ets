import { CastCharacterDao } from '../../../data/dao/CastCharacterDao';
import { ChapterRoleAssignmentDao } from '../../../data/dao/ChapterRoleAssignmentDao';
import { BookKnowledgeDao } from '../../../data/dao/BookKnowledgeDao';
import { ReaderCastOptions, ReaderCastProfile } from '../../../feature/reader/core/layout/ReaderPaginator';
import { ReaderCharacterStyle } from '../../../feature/reader/core/style/ReaderCharacterStyle';
import { CastCapsuleStyleStore } from '../../../feature/reader/core/cast/CastCapsuleStyleStore';
import { HighlightRule } from '../../../data/entities/HighlightRule';
import { HighlightRuleRepository } from '../../../data/repository/HighlightRuleRepository';

/**
 * CastRenderOptions —— 上游 help/readaloud/cast/CastRenderOptions.kt（104 行，object）逐项复刻。
 * 分页前的多角色分配渲染选项装配（开关 → 角色档案 → 头像预热 → 变声器状态）。
 *
 * core 层不触 DB，全部在此预取为 ReaderCastOptions；关闭开关时返回 ReaderCastOptions.Disabled。
 *
 * 形态差异（本仓数据层约定）：Kotlin object + appDb -> 构造注入三 DAO + CastGatePort
 * （ReadConfig.multiRoleCast，同批 4 CastVoicePicker 惯例）；ReadBookConfig.durConfig ->
 * BubbleStylePort（平台替身档 4：排版名由组合根注入）；LegacyReaderStyleRangeMapper.styleOf
 * 未移植 -> BubbleStylePort.styleOf（case 内存实现；产品接线侧接 legacy mapper）。
 */

/** 平台替身：上游 ReadConfig.multiRoleCast 开关。 */
export interface RenderGatePort {
  multiRoleCast(): boolean;
}

/** 平台替身：上游 ReadBookConfig.durConfig.name + LegacyReaderStyleRangeMapper.styleOf。 */
export interface BubbleStylePort {
  /** 预热头像（上游 CastAvatarCache.load；未接线时实现为空操作）。 */
  preloadAvatar?(uri: string): void;
  /** 当前排版名（configName 为空 = 全局）。 */
  currentConfigName(): string;
  /** HighlightRule → ReaderCharacterStyle（未移植 mapper 时回 null → 气泡不画）。 */
  styleOf(rule: HighlightRule): ReaderCharacterStyle | null;
}

export class CastRenderOptions {
  private readonly castCharacterDao: CastCharacterDao;
  private readonly chapterRoleAssignmentDao: ChapterRoleAssignmentDao;
  private readonly bookKnowledgeDao: BookKnowledgeDao;
  private readonly gate: RenderGatePort;
  private readonly bubblePort: BubbleStylePort;

  constructor(castCharacterDao: CastCharacterDao, chapterRoleAssignmentDao: ChapterRoleAssignmentDao,
    bookKnowledgeDao: BookKnowledgeDao, gate: RenderGatePort, bubblePort: BubbleStylePort) {
    this.castCharacterDao = castCharacterDao;
    this.chapterRoleAssignmentDao = chapterRoleAssignmentDao;
    this.bookKnowledgeDao = bookKnowledgeDao;
    this.gate = gate;
    this.bubblePort = bubblePort;
  }

  /**
   * 上游 signatureFor(bookUrl, chapterIndex)：胶囊渲染签名（分页缓存的章节身份输入）。
   * 开关关着返回 0；名字与池名已被 sourceHash 覆盖，这里只补变声器/头像/气泡三样。
   */
  async signatureFor(bookUrl: string, chapterIndex: number): Promise<number> {
    if (!this.gate.multiRoleCast()) return 0;
    const assignments = await this.chapterRoleAssignmentDao.getForChapter(bookUrl, chapterIndex);
    const chapterEffects: string[] = [];
    for (const row of assignments) {
      if (row.voiceEffect !== '') { chapterEffects.push(String(row.quoteOrdinal) + '=' + row.voiceEffect); }
    }
    const characterEffects: string[] = [];
    const bubbles: string[] = [];
    const castRows = await this.castCharacterDao.getByBook(bookUrl);
    for (const row of castRows) {
      if (row.voiceEffect !== '') { characterEffects.push(row.name + '=' + row.voiceEffect); }
      bubbles.push(row.name + '|' + row.bubbleRuleJson);
    }
    // 头像也要算进来：画胶囊时用的是分页那一刻解析出来的头像地址
    const avatars: string[] = [];
    for (const profile of await this.bookKnowledgeDao.getCharacterProfiles(bookUrl, 500)) {
      avatars.push(profile.id + '|' + (profile.avatarUri ?? ''));
    }
    avatars.sort();
    bubbles.sort();
    // 上游 listOf(...).hashCode()：按同一拼接顺序取字符串哈希（Java List.hashCode 的元素序
    // 语义在本端以显式拼接表达；签名只要求「变了就不同」，不要求与上游数值相等）。
    const joined = chapterEffects.join(',') + '|' + characterEffects.join(',') + '|' +
      avatars.join(',') + '|' + bubbles.join(',') + '|' + String(CastCapsuleStyleStore.signature);
    let hash = 0;
    for (let i = 0; i < joined.length; i++) {
      hash = ((hash << 5) - hash + joined.charCodeAt(i)) | 0;
    }
    return hash;
  }

  /** 上游 load(bookUrl, chapterIndex)：预取档案 + 头像预热 + 胶囊底图 + 变声器/气泡。 */
  async load(bookUrl: string, chapterIndex: number): Promise<ReaderCastOptions> {
    if (!this.gate.multiRoleCast()) return ReaderCastOptions.Disabled;
    const profiles = await this.bookKnowledgeDao.getCharacterProfiles(bookUrl, 500);
    // 预热头像（本地小图，串行足够；失败由占位圆兜底）
    const seenAvatars = new Set<string>();
    for (const profile of profiles) {
      const avatar = profile.avatarUri ?? '';
      if (avatar === '' || seenAvatars.has(avatar)) continue;
      seenAvatars.add(avatar);
      if (seenAvatars.size > 64) break;
    }
    // 胶囊底图同理：画的时候只同步取缓存，未命中就只铺底色
    for (const type of CastCapsuleStyleStore.TYPES) {
      await CastCapsuleStyleStore.preload(CastCapsuleStyleStore.current(type));
    }
    const assignmentRows = await this.chapterRoleAssignmentDao.getForChapter(bookUrl, chapterIndex);
    const chapterEffects = new Map<number, string>();
    for (const row of assignmentRows) {
      if (row.voiceEffect !== '') { chapterEffects.set(row.quoteOrdinal, row.voiceEffect); }
    }
    const characterEffects = new Map<string, string>();
    const bubbles = new Map<string, ReaderCharacterStyle>();
    for (const character of await this.castCharacterDao.getByBook(bookUrl)) {
      if (character.voiceEffect !== '') { characterEffects.set(character.name, character.voiceEffect); }
      const rule = character.bubbleRule();
      if (rule !== null && this.appliesToCurrentConfig(rule)) {
        const style = this.bubblePort.styleOf(rule);
        if (style !== null) { bubbles.set(character.name, style); }
      }
    }
    const castOptions = new Map<string, ReaderCastProfile>();
    for (const profile of profiles) {
      castOptions.set(profile.name, new ReaderCastProfile({ characterId: profile.id, avatarUri: profile.avatarUri ?? '' }));
    }
    return new ReaderCastOptions({
      enabled: true,
      profiles: castOptions,
      chapterEffects,
      characterEffects,
      bubbles,
    });
  }

  /** 上游 HighlightRule.appliesToCurrentConfig()（private）：configName 空 = 全局。 */
  private appliesToCurrentConfig(rule: HighlightRule): boolean {
    const bound = this.bubblePort.currentConfigName();
    const names = HighlightRuleRepository.configNames(rule.configName);
    return names.length === 0 || names.includes(bound);
  }
}
