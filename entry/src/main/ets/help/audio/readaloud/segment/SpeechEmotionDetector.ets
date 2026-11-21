import { SpeechEmotion } from '../../../../model/audio/ReadAloudTypes';

/**
 * 显式散文线索的保守情绪识别（确定性，无模型）。
 *
 * 上游对照：help/readaloud/segment/SpeechEmotionDetector.kt（30 行，逐正则搬运）。
 * 顺序即优先级：愤怒 > 恐惧 > 悲伤 > 厌恶 > 愉快 > 惊讶 > 低语 > 平静，命中即返回，
 * 与上游 when 分支顺序完全一致（顺序改了结果就会变）。
 */
export class SpeechEmotionDetector {
  private static readonly angry: RegExp = new RegExp('怒道|怒吼|吼道|咆哮|暴喝|厉声|愤怒|恼怒|气急|混蛋|该死');
  private static readonly fearful: RegExp = new RegExp('惊恐|恐惧|害怕|畏惧|颤声|颤抖|发抖|毛骨悚然|不寒而栗');
  private static readonly sad: RegExp = new RegExp('哭道|哭喊|抽泣|哽咽|悲伤|悲痛|伤心|泪流|落泪|啜泣');
  private static readonly disgusted: RegExp = new RegExp('厌恶|嫌恶|恶心|鄙夷|不屑|嗤之以鼻');
  private static readonly cheerful: RegExp = new RegExp('笑道|笑着|大笑|轻笑|开心|高兴|欣喜|兴奋|欢呼|喜悦');
  private static readonly surprised: RegExp = new RegExp('惊讶|震惊|惊呼|失声道|难以置信|怎么可能|竟然|居然');
  private static readonly whispering: RegExp = new RegExp('低声|轻声|小声|耳语|喃喃|呢喃|悄声|压低声音');
  private static readonly calm: RegExp = new RegExp('平静|淡淡地|淡然|从容|冷静|不紧不慢');

  static detect(text: string, context: string = ''): SpeechEmotion {
    const sample: string = context + text;
    if (SpeechEmotionDetector.angry.test(sample)) {
      return SpeechEmotion.Angry;
    }
    if (SpeechEmotionDetector.fearful.test(sample)) {
      return SpeechEmotion.Fearful;
    }
    if (SpeechEmotionDetector.sad.test(sample)) {
      return SpeechEmotion.Sad;
    }
    if (SpeechEmotionDetector.disgusted.test(sample)) {
      return SpeechEmotion.Disgusted;
    }
    if (SpeechEmotionDetector.cheerful.test(sample)) {
      return SpeechEmotion.Cheerful;
    }
    if (SpeechEmotionDetector.surprised.test(sample)) {
      return SpeechEmotion.Surprised;
    }
    if (SpeechEmotionDetector.whispering.test(sample)) {
      return SpeechEmotion.Whispering;
    }
    if (SpeechEmotionDetector.calm.test(sample)) {
      return SpeechEmotion.Calm;
    }
    return SpeechEmotion.Neutral;
  }
}