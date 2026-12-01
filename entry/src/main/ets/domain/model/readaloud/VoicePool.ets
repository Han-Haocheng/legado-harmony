/**
 * VoicePool —— 上游 domain/model/readaloud/VoicePool.kt（45 行）逐项复刻。
 *
 * 声音池：角色音色的粗分类（性别 × 年龄段合成一个标签，如「女青年」），用于角色配音分配界面与
 * `<<名字（池）>>` 标记文本；与角色档案的 voiceGender / voiceAgeBand 双向映射，不新增存储字段。
 *
 * 形态差异：Kotlin enum(VoicePool) 带三个 payload -> 常量实例（static readonly），companion 的
 * ByLabel / fromGenderAge / labelOf 落成静态成员。
 *
 * 依赖说明：上游的性别/年龄常量来自 BookCharacterProfile 的 companion（VOICE_GENDER_* / VOICE_AGE_*，
 * 实际定义在 data/entities/BookKnowledge.kt L54-64）。产品侧 data/entities/BookCharacterProfile.ets 只有
 * 字符串默认值、没有这些常量，故按 Lead 口径就地定义 VOICE_* 常量并注明回收条件；
 * 等 BookCharacterProfile 补齐常量后改为 import 并删除本文件的常量块。
 */

export const VOICE_GENDER_MALE: string = 'male';
export const VOICE_GENDER_FEMALE: string = 'female';
export const VOICE_GENDER_UNKNOWN: string = 'unknown';
export const VOICE_AGE_CHILD: string = 'child';
export const VOICE_AGE_TEEN: string = 'teen';
export const VOICE_AGE_YOUNG_ADULT: string = 'young_adult';
export const VOICE_AGE_ADULT: string = 'adult';
export const VOICE_AGE_ELDERLY: string = 'elderly';
export const VOICE_AGE_UNKNOWN: string = 'unknown';

export class VoicePool {
  readonly label: string;
  readonly gender: string;
  readonly ageBand: string;

  constructor(label: string, gender: string, ageBand: string) {
    this.label = label;
    this.gender = gender;
    this.ageBand = ageBand;
  }

  static readonly BoyChild = new VoicePool('男童', VOICE_GENDER_MALE, VOICE_AGE_CHILD);
  static readonly BoyTeen = new VoicePool('男少年', VOICE_GENDER_MALE, VOICE_AGE_TEEN);
  static readonly YoungMan = new VoicePool('男青年', VOICE_GENDER_MALE, VOICE_AGE_YOUNG_ADULT);
  static readonly MiddleAgedMan = new VoicePool('男中年', VOICE_GENDER_MALE, VOICE_AGE_ADULT);
  static readonly OldMan = new VoicePool('男老年', VOICE_GENDER_MALE, VOICE_AGE_ELDERLY);
  static readonly MaleVoice = new VoicePool('男声', VOICE_GENDER_MALE, VOICE_AGE_UNKNOWN);
  static readonly GirlChild = new VoicePool('女童', VOICE_GENDER_FEMALE, VOICE_AGE_CHILD);
  static readonly GirlTeen = new VoicePool('女少女', VOICE_GENDER_FEMALE, VOICE_AGE_TEEN);
  static readonly YoungWoman = new VoicePool('女青年', VOICE_GENDER_FEMALE, VOICE_AGE_YOUNG_ADULT);
  static readonly MiddleAgedWoman = new VoicePool('女中年', VOICE_GENDER_FEMALE, VOICE_AGE_ADULT);
  static readonly OldWoman = new VoicePool('女老年', VOICE_GENDER_FEMALE, VOICE_AGE_ELDERLY);
  static readonly FemaleVoice = new VoicePool('女声', VOICE_GENDER_FEMALE, VOICE_AGE_UNKNOWN);
  static readonly Neutral = new VoicePool('中性声', VOICE_GENDER_UNKNOWN, VOICE_AGE_UNKNOWN);

  /** 上游 entries（声明顺序即业务顺序） */
  static entries(): VoicePool[] {
    return [VoicePool.BoyChild, VoicePool.BoyTeen, VoicePool.YoungMan, VoicePool.MiddleAgedMan,
      VoicePool.OldMan, VoicePool.MaleVoice, VoicePool.GirlChild, VoicePool.GirlTeen,
      VoicePool.YoungWoman, VoicePool.MiddleAgedWoman, VoicePool.OldWoman, VoicePool.FemaleVoice,
      VoicePool.Neutral];
  }

  /** 上游 companion val ByLabel: Map<String, VoicePool> = entries.associateBy { it.label } */
  static ByLabel(): Map<string, VoicePool> {
    const map = new Map<string, VoicePool>();
    for (const pool of VoicePool.entries()) {
      map.set(pool.label, pool);
    }
    return map;
  }

  /** 角色档案的性别/年龄字段回推声音池；优先精确匹配，退回性别+未知年龄，最后中性。 */
  static fromGenderAge(gender: string, ageBand: string): VoicePool {
    for (const pool of VoicePool.entries()) {
      if (pool.gender === gender && pool.ageBand === ageBand) {
        return pool;
      }
    }
    for (const pool of VoicePool.entries()) {
      if (pool.gender === gender && pool.ageBand === VOICE_AGE_UNKNOWN) {
        return pool;
      }
    }
    return VoicePool.Neutral;
  }

  static labelOf(gender: string, ageBand: string): string {
    return VoicePool.fromGenderAge(gender, ageBand).label;
  }
}
