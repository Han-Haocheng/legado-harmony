/**
 * SpeechEmotion —— 上游 domain/model/readaloud/SpeechEmotion.kt（18 行）逐项复刻。
 *
 * 形态差异：Kotlin enum -> ArkTS 条目表（const 对象 + 显式接口，条目形状同上游 storageValue）；
 * fromStorage 的大小写不敏感匹配用 toLowerCase() 对齐 Kotlin equals(ignoreCase = true)；未命中回 Neutral。
 */

/** 上游 enum SpeechEmotion：storageValue 是落库/传输用的稳定串。 */
export interface SpeechEmotionValue {
  readonly storageValue: string;
}

/** 上游 enum SpeechEmotion 的 9 个条目。 */
export interface SpeechEmotionEntries {
  readonly Neutral: SpeechEmotionValue;
  readonly Cheerful: SpeechEmotionValue;
  readonly Sad: SpeechEmotionValue;
  readonly Angry: SpeechEmotionValue;
  readonly Fearful: SpeechEmotionValue;
  readonly Surprised: SpeechEmotionValue;
  readonly Disgusted: SpeechEmotionValue;
  readonly Whispering: SpeechEmotionValue;
  readonly Calm: SpeechEmotionValue;
}

function speechEmotionValue(storageValue: string): SpeechEmotionValue {
  return { storageValue };
}

export const SpeechEmotion: SpeechEmotionEntries = {
  Neutral: speechEmotionValue('neutral'),
  Cheerful: speechEmotionValue('cheerful'),
  Sad: speechEmotionValue('sad'),
  Angry: speechEmotionValue('angry'),
  Fearful: speechEmotionValue('fearful'),
  Surprised: speechEmotionValue('surprised'),
  Disgusted: speechEmotionValue('disgusted'),
  Whispering: speechEmotionValue('whispering'),
  Calm: speechEmotionValue('calm'),
};

const SPEECH_EMOTIONS: SpeechEmotionValue[] = [
  SpeechEmotion.Neutral, SpeechEmotion.Cheerful, SpeechEmotion.Sad, SpeechEmotion.Angry,
  SpeechEmotion.Fearful, SpeechEmotion.Surprised, SpeechEmotion.Disgusted,
  SpeechEmotion.Whispering, SpeechEmotion.Calm,
];

/** 上游 SpeechEmotion.fromStorage(value)：忽略大小写，未命中回 Neutral。 */
export function speechEmotionFromStorage(value: string): SpeechEmotionValue {
  const lower: string = value.toLowerCase();
  const hit = SPEECH_EMOTIONS.find((entry) => entry.storageValue === lower);
  return hit !== undefined ? hit : SpeechEmotion.Neutral;
}
