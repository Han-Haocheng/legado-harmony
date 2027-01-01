import { CloudTtsProviderType } from '../../../domain/model/readaloud/CloudTtsModels';
import { SpeechEmotion, SpeechEmotionValue, speechEmotionFromStorage } from '../../../domain/model/readaloud/SpeechEmotion';

/**
 * CloudTtsEmotionMapper —— 上游 help/readaloud/playback/CloudTtsEmotionMapper.kt（93 行）逐项复刻。
 * 朗读情绪 → 各提供商的表现控制（style 短词 / instruction 自然语言指令）。
 */

/** 上游 data class CloudTtsEmotionControl。 */
export class CloudTtsEmotionControl {
  style: string = '';
  instruction: string = '';
  constructor(style: string = '', instruction: string = '') {
    this.style = style;
    this.instruction = instruction;
  }
}

export class CloudTtsEmotionMapper {
  static readonly VERSION: string = 'emotion-control-v2';

  /** 上游 map(provider, emotionValue)：Neutral 一律空控制。 */
  static map(provider: string, emotionValue: string): CloudTtsEmotionControl {
    const emotion = speechEmotionFromStorage(emotionValue);
    if (emotion === SpeechEmotion.Neutral) return new CloudTtsEmotionControl();
    switch (provider) {
      case CloudTtsProviderType.OpenAiSpeech:
      case CloudTtsProviderType.GeminiTts:
        return new CloudTtsEmotionControl('', CloudTtsEmotionMapper.toNaturalLanguageInstruction(emotion));
      case CloudTtsProviderType.Mimo:
        return new CloudTtsEmotionControl(CloudTtsEmotionMapper.toMimo(emotion), '');
      case CloudTtsProviderType.AzureSpeech:
        return new CloudTtsEmotionControl(CloudTtsEmotionMapper.toAzure(emotion), '');
      case CloudTtsProviderType.AlibabaCloud:
        return new CloudTtsEmotionControl('', CloudTtsEmotionMapper.toAlibabaInstruction(emotion));
      case CloudTtsProviderType.AwsPolly:
        return new CloudTtsEmotionControl();
      case CloudTtsProviderType.Volcengine:
        return new CloudTtsEmotionControl(CloudTtsEmotionMapper.toVolcengine(emotion), '');
      default:
        return new CloudTtsEmotionControl();
    }
  }

  private static toNaturalLanguageInstruction(emotion: SpeechEmotionValue): string {
    switch (emotion) {
      case SpeechEmotion.Cheerful: return 'Speak in a cheerful and lively tone.';
      case SpeechEmotion.Sad: return 'Speak in a sad and subdued tone.';
      case SpeechEmotion.Angry: return 'Speak with controlled anger and intensity.';
      case SpeechEmotion.Fearful: return 'Speak in a fearful and tense tone.';
      case SpeechEmotion.Surprised: return 'Speak with genuine surprise.';
      case SpeechEmotion.Disgusted: return 'Speak with clear disgust and displeasure.';
      case SpeechEmotion.Whispering: return 'Speak quietly, almost in a whisper.';
      case SpeechEmotion.Calm: return 'Speak in a calm and composed tone.';
      default: return '';
    }
  }

  private static toMimo(emotion: SpeechEmotionValue): string {
    switch (emotion) {
      case SpeechEmotion.Cheerful: return '开心';
      case SpeechEmotion.Sad: return '悲伤';
      case SpeechEmotion.Angry: return '愤怒';
      case SpeechEmotion.Fearful: return '恐惧';
      case SpeechEmotion.Surprised: return '惊讶';
      case SpeechEmotion.Disgusted: return '厌恶';
      case SpeechEmotion.Whispering: return '小声';
      case SpeechEmotion.Calm: return '平静';
      default: return '';
    }
  }

  private static toAzure(emotion: SpeechEmotionValue): string {
    switch (emotion) {
      case SpeechEmotion.Cheerful: return 'cheerful';
      case SpeechEmotion.Sad: return 'sad';
      case SpeechEmotion.Angry: return 'angry';
      case SpeechEmotion.Fearful: return 'fearful';
      case SpeechEmotion.Surprised: return 'excited';
      case SpeechEmotion.Disgusted: return 'disgruntled';
      case SpeechEmotion.Whispering: return 'whispering';
      case SpeechEmotion.Calm: return 'calm';
      default: return '';
    }
  }

  private static toAlibabaInstruction(emotion: SpeechEmotionValue): string {
    switch (emotion) {
      case SpeechEmotion.Cheerful: return '用开心、愉快的情绪朗读';
      case SpeechEmotion.Sad: return '用悲伤、低落的情绪朗读';
      case SpeechEmotion.Angry: return '用愤怒、强烈的情绪朗读';
      case SpeechEmotion.Fearful: return '用恐惧、紧张的情绪朗读';
      case SpeechEmotion.Surprised: return '用惊讶的情绪朗读';
      case SpeechEmotion.Disgusted: return '用厌恶、不满的情绪朗读';
      case SpeechEmotion.Whispering: return '压低声音，轻声朗读';
      case SpeechEmotion.Calm: return '用平静、从容的语气朗读';
      default: return '';
    }
  }

  private static toVolcengine(emotion: SpeechEmotionValue): string {
    switch (emotion) {
      case SpeechEmotion.Cheerful: return 'happy';
      case SpeechEmotion.Sad: return 'sad';
      case SpeechEmotion.Angry: return 'angry';
      case SpeechEmotion.Fearful: return 'fear';
      case SpeechEmotion.Surprised: return 'surprise';
      case SpeechEmotion.Disgusted: return 'disgust';
      case SpeechEmotion.Whispering: return '';
      case SpeechEmotion.Calm: return 'neutral';
      default: return '';
    }
  }
}
