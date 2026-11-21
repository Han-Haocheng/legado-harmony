/**
 * 上游 domain/model/readaloud/ReadAloudSpeechModels.kt 里的 BookVoiceBinding（含 SUBJECT_* 常量）的最小投影。
 *
 * 为什么放在 domain/model 而不是直接用 data/entities/BookVoiceBindingEntity：
 * usecase 属于 domain 层，不依赖 data 层实体；di 里做一次字段映射即可（两边字段同名同义）。
 * 只带 BuildSpeechPlanUseCase 需要的字段。
 */
export class BookVoiceBinding {
  bookUrl: string = '';
  subjectType: string = '';
  subjectId: string = '';
  voiceId: string = '';
  locked: boolean = false;

  /** 上游 BookVoiceBinding.Companion（值照抄，别改） */
  static readonly SUBJECT_CHARACTER: string = 'character';
  static readonly SUBJECT_NARRATOR: string = 'narrator';
  static readonly SUBJECT_UNKNOWN_MALE: string = 'unknown_male';
  static readonly SUBJECT_UNKNOWN_FEMALE: string = 'unknown_female';
  static readonly SUBJECT_MALE_LEAD: string = 'male_lead';
  static readonly SUBJECT_FEMALE_LEAD: string = 'female_lead';
  static readonly SUBJECT_MALE_SUPPORTING: string = 'male_supporting';
  static readonly SUBJECT_FEMALE_SUPPORTING: string = 'female_supporting';
  static readonly SUBJECT_UNKNOWN: string = 'unknown';
}
