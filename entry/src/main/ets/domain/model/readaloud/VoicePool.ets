/**
 * VoicePool —— 上游 domain/model/readaloud/VoicePool.kt（45 行）逐项复刻。
 *
 * 声音池：对角色音色的粗分类（性别 × 年龄段合成一个标签，如「女青年」），
 * 用于角色配音分配界面的选择与 `<<名字（池）>>` 标记文本。
 * 与 BookCharacterProfile.voiceGender / voiceAgeBand 双向映射，不新增存储字段。
 *
 * 形态差异：Kotlin enum -> ArkTS 条目表（const 对象 + 显式接口，上游条目名/字段名逐个对齐）；
 * gender/ageBand 常量上游来自 BookCharacterProfile companion（BookKnowledge.kt:54-69），
 * 本端实体字段用同值字面量（'male'/'female'/'unknown'、'child'/'teen'/'young_adult'/'adult'/'elderly'/'unknown'），
 * 此处以私有常量钉死，避免散落字符串。
 */

/** 上游 BookCharacterProfile companion 的性别/年龄段常量（BookKnowledge.kt:54-69）。 */
const VOICE_GENDER_MALE: string = 'male';
const VOICE_GENDER_FEMALE: string = 'female';
const VOICE_GENDER_UNKNOWN: string = 'unknown';
const VOICE_AGE_CHILD: string = 'child';
const VOICE_AGE_TEEN: string = 'teen';
const VOICE_AGE_YOUNG_ADULT: string = 'young_adult';
const VOICE_AGE_ADULT: string = 'adult';
const VOICE_AGE_ELDERLY: string = 'elderly';
const VOICE_AGE_UNKNOWN: string = 'unknown';

/** 上游 VoicePool 条目：label（显示名）/ gender / ageBand 三元组。 */
export interface VoicePoolEntry {
  readonly label: string;
  readonly gender: string;
  readonly ageBand: string;
}

function poolEntry(label: string, gender: string, ageBand: string): VoicePoolEntry {
  return { label, gender, ageBand };
}

/** 上游 enum VoicePool 的 13 个条目（字段形状即 VoicePoolEntry）。 */
export interface VoicePoolEntries {
  readonly BoyChild: VoicePoolEntry;
  readonly BoyTeen: VoicePoolEntry;
  readonly YoungMan: VoicePoolEntry;
  readonly MiddleAgedMan: VoicePoolEntry;
  readonly OldMan: VoicePoolEntry;
  readonly MaleVoice: VoicePoolEntry;
  readonly GirlChild: VoicePoolEntry;
  readonly GirlTeen: VoicePoolEntry;
  readonly YoungWoman: VoicePoolEntry;
  readonly MiddleAgedWoman: VoicePoolEntry;
  readonly OldWoman: VoicePoolEntry;
  readonly FemaleVoice: VoicePoolEntry;
  readonly Neutral: VoicePoolEntry;
}

/** 上游 enum VoicePool 的 13 个条目，顺序与上游一致。 */
export const VoicePool: VoicePoolEntries = {
  BoyChild: poolEntry('男童', VOICE_GENDER_MALE, VOICE_AGE_CHILD),
  BoyTeen: poolEntry('男少年', VOICE_GENDER_MALE, VOICE_AGE_TEEN),
  YoungMan: poolEntry('男青年', VOICE_GENDER_MALE, VOICE_AGE_YOUNG_ADULT),
  MiddleAgedMan: poolEntry('男中年', VOICE_GENDER_MALE, VOICE_AGE_ADULT),
  OldMan: poolEntry('男老年', VOICE_GENDER_MALE, VOICE_AGE_ELDERLY),
  MaleVoice: poolEntry('男声', VOICE_GENDER_MALE, VOICE_AGE_UNKNOWN),
  GirlChild: poolEntry('女童', VOICE_GENDER_FEMALE, VOICE_AGE_CHILD),
  GirlTeen: poolEntry('女少女', VOICE_GENDER_FEMALE, VOICE_AGE_TEEN),
  YoungWoman: poolEntry('女青年', VOICE_GENDER_FEMALE, VOICE_AGE_YOUNG_ADULT),
  MiddleAgedWoman: poolEntry('女中年', VOICE_GENDER_FEMALE, VOICE_AGE_ADULT),
  OldWoman: poolEntry('女老年', VOICE_GENDER_FEMALE, VOICE_AGE_ELDERLY),
  FemaleVoice: poolEntry('女声', VOICE_GENDER_FEMALE, VOICE_AGE_UNKNOWN),
  Neutral: poolEntry('中性声', VOICE_GENDER_UNKNOWN, VOICE_AGE_UNKNOWN),
};

const ALL_POOLS: VoicePoolEntry[] = [
  VoicePool.BoyChild, VoicePool.BoyTeen, VoicePool.YoungMan, VoicePool.MiddleAgedMan,
  VoicePool.OldMan, VoicePool.MaleVoice, VoicePool.GirlChild, VoicePool.GirlTeen,
  VoicePool.YoungWoman, VoicePool.MiddleAgedWoman, VoicePool.OldWoman, VoicePool.FemaleVoice,
  VoicePool.Neutral,
];

/** 上游 ByLabel：label -> 条目。 */
const BY_LABEL = new Map<string, VoicePoolEntry>();
for (const entry of ALL_POOLS) {
  BY_LABEL.set(entry.label, entry);
}

/**
 * 角色档案的性别/年龄字段回推声音池：优先精确匹配，退回性别+未知年龄，最后中性。
 * 上游 VoicePool.fromGenderAge(gender, ageBand)。
 */
export function voicePoolFromGenderAge(gender: string, ageBand: string): VoicePoolEntry {
  const exact = ALL_POOLS.find((entry) => entry.gender === gender && entry.ageBand === ageBand);
  if (exact !== undefined) {
    return exact;
  }
  const byGender = ALL_POOLS.find((entry) => entry.gender === gender
    && entry.ageBand === VOICE_AGE_UNKNOWN);
  return byGender !== undefined ? byGender : VoicePool.Neutral;
}

/** 上游 VoicePool.labelOf(gender, ageBand)。 */
export function voicePoolLabelOf(gender: string, ageBand: string): string {
  return voicePoolFromGenderAge(gender, ageBand).label;
}
