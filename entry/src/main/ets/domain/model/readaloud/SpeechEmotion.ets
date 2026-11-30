/**
 * SpeechEmotion —— 上游 domain/model/readaloud/SpeechEmotion.kt（18 行）逐项复刻。
 *
 * 形态差异：enum class(val storageValue) -> ArkTS enum + 同文件 storageValue 映射函数；
 * companion.fromStorage（忽略大小写，未知回落 Neutral）-> 静态函数，语义一致。
 */

export enum SpeechEmotion {
  Neutral, Cheerful, Sad, Angry, Fearful, Surprised, Disgusted, Whispering, Calm
}

/** 上游 SpeechEmotion.storageValue */
export function speechEmotionStorageValue(emotion: SpeechEmotion): string {
  switch (emotion) {
    case SpeechEmotion.Neutral: return 'neutral';
    case SpeechEmotion.Cheerful: return 'cheerful';
    case SpeechEmotion.Sad: return 'sad';
    case SpeechEmotion.Angry: return 'angry';
    case SpeechEmotion.Fearful: return 'fearful';
    case SpeechEmotion.Surprised: return 'surprised';
    case SpeechEmotion.Disgusted: return 'disgusted';
    case SpeechEmotion.Whispering: return 'whispering';
    case SpeechEmotion.Calm: return 'calm';
    default: return 'neutral';
  }
}

/** 上游 companion.fromStorage(value)：忽略大小写匹配，未知回落 Neutral。 */
export function speechEmotionFromStorage(value: string): SpeechEmotion {
  const lower = value.toLowerCase();
  for (const candidate of [SpeechEmotion.Neutral, SpeechEmotion.Cheerful, SpeechEmotion.Sad,
    SpeechEmotion.Angry, SpeechEmotion.Fearful, SpeechEmotion.Surprised, SpeechEmotion.Disgusted,
    SpeechEmotion.Whispering, SpeechEmotion.Calm]) {
    if (speechEmotionStorageValue(candidate) === lower) {
      return candidate;
    }
  }
  return SpeechEmotion.Neutral;
}
