/**
 * 知识 / 人物 / 事件模块的数据模型（UiState + 条目 UI + 常量 + JSON 小工具）。
 *
 * 上游对应：
 *   ui/book/knowledge/BookCharacterListContract.kt（64 行）
 *   ui/book/knowledge/BookEventListContract.kt（58 行，含 EventDetailUiState）
 *   ui/book/knowledge/BookKnowledgeListContract.kt（68 行，含 KnowledgeDetailUiState）
 *   ui/book/knowledge/BookKnowledgeContract.kt（128 行，人物角色/声音/知识类型标签）
 *   data/entities/BookKnowledge.kt（193 行，5 张表的伴生常量）
 *
 * ArkTS 适配：上游用 kotlinx immutable 集合与 data class copy；这里用可变字段 + 新建实例
 * （UiState 每次变更都构造新对象，配合 @State 的引用比较触发重绘，等价于上游 StateFlow 发射）。
 */

/** 上游 BookCharacterProfile 伴生常量（角色 / 声音 / 状态 / 来源） */
export class CharacterRole {
  static readonly MALE_LEAD: string = 'male_lead';
  static readonly FEMALE_LEAD: string = 'female_lead';
  static readonly MALE_SUPPORTING: string = 'male_supporting';
  static readonly FEMALE_SUPPORTING: string = 'female_supporting';

  /** 上游 ROLE_ORDER：主角在前，未分类（99）在最后 */
  static order(role: string): number {
    if (role === CharacterRole.MALE_LEAD) {
      return 0;
    }
    if (role === CharacterRole.FEMALE_LEAD) {
      return 1;
    }
    if (role === CharacterRole.MALE_SUPPORTING) {
      return 2;
    }
    if (role === CharacterRole.FEMALE_SUPPORTING) {
      return 3;
    }
    return 99;
  }

  static label(role: string): string {
    if (role === CharacterRole.MALE_LEAD) {
      return '男主';
    }
    if (role === CharacterRole.FEMALE_LEAD) {
      return '女主';
    }
    if (role === CharacterRole.MALE_SUPPORTING) {
      return '男配';
    }
    if (role === CharacterRole.FEMALE_SUPPORTING) {
      return '女配';
    }
    return '未分类';
  }

  static options(): string[] {
    return [CharacterRole.MALE_LEAD, CharacterRole.FEMALE_LEAD,
      CharacterRole.MALE_SUPPORTING, CharacterRole.FEMALE_SUPPORTING];
  }
}

/** 上游 BookCharacterProfile 声音性别 / 声音池（voiceAgeBand） */
export class VoiceGender {
  static readonly MALE: string = 'male';
  static readonly FEMALE: string = 'female';
  static readonly UNKNOWN: string = 'unknown';

  static label(value: string): string {
    if (value === VoiceGender.MALE) {
      return '男声';
    }
    if (value === VoiceGender.FEMALE) {
      return '女声';
    }
    return '未指定';
  }

  static options(): string[] {
    return [VoiceGender.UNKNOWN, VoiceGender.MALE, VoiceGender.FEMALE];
  }
}

export class VoiceAgeBand {
  static readonly CHILD: string = 'child';
  static readonly TEEN: string = 'teen';
  static readonly YOUNG_ADULT: string = 'young_adult';
  static readonly ADULT: string = 'adult';
  static readonly ELDERLY: string = 'elderly';
  static readonly UNKNOWN: string = 'unknown';

  static label(value: string): string {
    if (value === VoiceAgeBand.CHILD) {
      return '儿童';
    }
    if (value === VoiceAgeBand.TEEN) {
      return '少年';
    }
    if (value === VoiceAgeBand.YOUNG_ADULT) {
      return '青年';
    }
    if (value === VoiceAgeBand.ADULT) {
      return '成年';
    }
    if (value === VoiceAgeBand.ELDERLY) {
      return '老年';
    }
    return '未分配';
  }

  static options(): string[] {
    return [VoiceAgeBand.UNKNOWN, VoiceAgeBand.CHILD, VoiceAgeBand.TEEN,
      VoiceAgeBand.YOUNG_ADULT, VoiceAgeBand.ADULT, VoiceAgeBand.ELDERLY];
  }
}

/** 上游 BookKnowledgeEntry 的 type 取值与中文名 */
export class KnowledgeType {
  static readonly WORLD_RULE: string = 'world_rule';
  static readonly LOCATION: string = 'location';
  static readonly FACTION: string = 'faction';
  static readonly OBJECT: string = 'object';
  static readonly TERMINOLOGY: string = 'terminology';
  static readonly TIMELINE: string = 'timeline';
  static readonly STYLE: string = 'style';
  static readonly THEME: string = 'theme';

  static options(): string[] {
    return [KnowledgeType.WORLD_RULE, KnowledgeType.LOCATION, KnowledgeType.FACTION,
      KnowledgeType.OBJECT, KnowledgeType.TERMINOLOGY, KnowledgeType.TIMELINE,
      KnowledgeType.STYLE, KnowledgeType.THEME];
  }

  static label(type: string): string {
    if (type === KnowledgeType.WORLD_RULE) {
      return '世界规则';
    }
    if (type === KnowledgeType.LOCATION) {
      return '地点';
    }
    if (type === KnowledgeType.FACTION) {
      return '势力';
    }
    if (type === KnowledgeType.OBJECT) {
      return '物品';
    }
    if (type === KnowledgeType.TERMINOLOGY) {
      return '术语';
    }
    if (type === KnowledgeType.TIMELINE) {
      return '时间线';
    }
    if (type === KnowledgeType.STYLE) {
      return '风格';
    }
    if (type === KnowledgeType.THEME) {
      return '主题';
    }
    return type.length > 0 ? type : '未分类';
  }
}

/** 上游 BookCharacterProfile.SOURCE_USER（新建条目统一写 user） */
export const SOURCE_USER: string = 'user';

/** ---------------- 列表 / 详情的 UiState ---------------- */

/** 上游 CharacterListItemUi */
export class CharacterListItemUi {
  id: string = '';
  name: string = '';
  avatarUri: string = '';
  role: string = '';
  summary: string = '';
  tags: string = '';
}

/** 上游 CharacterListUiState */
export class CharacterListUiState {
  bookUrl: string = '';
  isLoading: boolean = false;
  roleFilter: string = '';
  characters: CharacterListItemUi[] = [];
}

/** 上游 CharacterEventUi（人物详情里的事记行） */
export class CharacterEventUi {
  id: string = '';
  title: string = '';
  content: string = '';
}

/** 上游 CharacterRelationUi（人物详情里的关系行） */
export class CharacterRelationUi {
  id: string = '';
  fromName: string = '';
  toName: string = '';
  relationType: string = '';
  summary: string = '';
  attitude: string = '';
}

/** 上游 CharacterDetailUiState */
export class CharacterDetailUiState {
  bookUrl: string = '';
  characterId: string = '';
  isLoading: boolean = true;
  isSaving: boolean = false;
  name: string = '';
  aliasesText: string = '';
  avatarUri: string = '';
  tags: string[] = [];
  tagInput: string = '';
  role: string = '';
  voiceGender: string = VoiceGender.UNKNOWN;
  voicePool: string = VoiceAgeBand.UNKNOWN;
  personality: string = '';
  summary: string = '';
  events: CharacterEventUi[] = [];
  relations: CharacterRelationUi[] = [];
}

/** 上游 EventListItemUi */
export class EventListItemUi {
  id: string = '';
  chapterTitle: string = '';
  eventTimeText: string = '';
  content: string = '';
  importance: number = 0;
  characterName: string = '';
}

/** 上游 EventListUiState */
export class EventListUiState {
  bookUrl: string = '';
  isLoading: boolean = false;
  entries: EventListItemUi[] = [];
}

/** 上游 EventDetailUiState */
export class EventDetailUiState {
  bookUrl: string = '';
  eventId: string = '';
  isLoading: boolean = false;
  isSaving: boolean = false;
  characterName: string = '';
  chapterTitle: string = '';
  eventTimeText: string = '';
  content: string = '';
  importance: number = 0;
}

/** 上游 KnowledgeEntryUi */
export class KnowledgeEntryUi {
  id: string = '';
  type: string = '';
  title: string = '';
  summary: string = '';
  source: string = '';
}

/** 上游 KnowledgeListUiState */
export class KnowledgeListUiState {
  bookUrl: string = '';
  isLoading: boolean = false;
  /** 空串表示「全部」（上游是 null） */
  typeFilter: string = '';
  entries: KnowledgeEntryUi[] = [];
}

/** 上游 KnowledgeDetailUiState */
export class KnowledgeDetailUiState {
  bookUrl: string = '';
  entryId: string = '';
  isLoading: boolean = false;
  isSaving: boolean = false;
  type: string = KnowledgeType.WORLD_RULE;
  title: string = '';
  content: string = '';
  keywords: string[] = [];
  keywordInput: string = '';
  scopeStartChapter: string = '';
  scopeEndChapter: string = '';
  priority: number = 0;
}

/** 人物关系网一行（关系图简化为按人物分组的关系列表，见 README 边界说明） */
export class NetworkEdgeUi {
  id: string = '';
  fromName: string = '';
  toName: string = '';
  relationType: string = '';
  summary: string = '';
}

/** ---------------- JSON / 文本小工具 ---------------- */

export class KnowledgeJson {
  /** 上游 GSON.fromJsonArray<String>(json).getOrNull().orEmpty() */
  static toStringList(json: string | null): string[] {
    if (json === null || json.length === 0) {
      return [];
    }
    try {
      const parsed: Object = JSON.parse(json);
      if (!Array.isArray(parsed)) {
        return [];
      }
      const result: string[] = [];
      for (const item of parsed as Object[]) {
        if (typeof item === 'string') {
          result.push(item);
        }
      }
      return result;
    } catch (err) {
      return [];
    }
  }

  /** 上游 GSON.toJson(list) */
  static fromStringList(values: string[]): string {
    const unique: string[] = [];
    for (const value of values) {
      if (unique.indexOf(value) < 0) {
        unique.push(value);
      }
    }
    return JSON.stringify(unique);
  }

  /** 上游 String?.toAliasesText()：JSON 数组 -> "a, b" */
  static aliasesToText(json: string | null): string {
    return KnowledgeJson.toStringList(json).join(', ');
  }

  /** 上游 String.toAliasesJson()：按 , ， 换行 切分 -> 去重 JSON 数组 */
  static aliasesFromText(text: string): string {
    const parts: string[] = text.split(',');
    const expanded: string[] = [];
    for (const part of parts) {
      const pieces: string[] = part.split('，');
      for (const piece of pieces) {
        const lines: string[] = piece.split('\n');
        for (const line of lines) {
          expanded.push(line.trim());
        }
      }
    }
    const filtered: string[] = [];
    for (const value of expanded) {
      if (value.length > 0) {
        filtered.push(value);
      }
    }
    return KnowledgeJson.fromStringList(filtered);
  }
}

/** 上游 kotlin.uuid.Uuid.random().toString() 的等价物（时间 + 随机，够用作本地主键） */
export function randomUuid(): string {
  const hex: string = Math.floor(Math.random() * 0xffffffff).toString(16).padStart(8, '0');
  const hex2: string = Math.floor(Math.random() * 0xffffffff).toString(16).padStart(8, '0');
  const time: string = Date.now().toString(16);
  return time + '-' + hex + '-' + hex2;
}

/** 上游 String.toIntOrNull()：非法输入返回 null（空章节范围表示不限） */
export function toIntOrNull(text: string): number | null {
  const trimmed: string = text.trim();
  if (trimmed.length === 0) {
    return null;
  }
  if (!/^[+-]?\d+$/.test(trimmed)) {
    return null;
  }
  return Number(trimmed);
}

/** 上游 limit.coerceIn(min, max) */
export function coerceLimit(value: number, min: number, max: number): number {
  if (value < min) {
    return min;
  }
  if (value > max) {
    return max;
  }
  return value;
}
