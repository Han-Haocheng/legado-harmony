/**
 * SpeechEmotion —— 上游 domain/model/readaloud/SpeechEmotion.kt（18 行）逐项复刻。
 *
 * 形态差异：Kotlin enum -> ArkTS const 对象 + type；fromStorage 的大小写不敏感匹配
 * 用 toLowerCase() 对齐 Kotlin equals(ignoreCase = true)；未命中回 Neutral。
 */

/** 上游 enum SpeechEmotion：storageValue 是落库/传输用的稳定串。 */
export const SpeechEmotion = {
  Neutral: { storageValue: 'neutral' },
  Cheerful: { storageValue: 'cheerful' },
  Sad: { storageValue: 'sad' },
  Angry: { storageValue: 'angry' },
  Fearful: { storageValue: 'fearful' },
  Surprised: { storageValue: 'surprised' },
  Disgusted: { storageValue: 'disgusted' },
  Whispering: { storageValue: 'whispering' },
  Calm: { storageValue: 'calm' },
} as const;
export type SpeechEmotion = typeof SpeechEmotion[keyof typeof SpeechEmotion];

const SPEECH_EMOTIONS: SpeechEmotion[] = [
  SpeechEmotion.Neutral, SpeechEmotion.Cheerful, SpeechEmotion.Sad, SpeechEmotion.Angry,
  SpeechEmotion.Fearful, SpeechEmotion.Surprised, SpeechEmotion.Disgusted,
  SpeechEmotion.Whispering, SpeechEmotion.Calm,
];

/** 上游 SpeechEmotion.fromStorage(value)：忽略大小写，未命中回 Neutral。 */
export function speechEmotionFromStorage(value: string): SpeechEmotion {
  const lower: string = value.toLowerCase();
  const hit = SPEECH_EMOTIONS.find((entry) => entry.storageValue === lower);
  return hit !== undefined ? hit : SpeechEmotion.Neutral;
}
