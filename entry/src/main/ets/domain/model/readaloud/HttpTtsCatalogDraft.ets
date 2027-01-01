/**
 * HttpTtsCatalogDraft —— 上游 domain/model/readaloud/HttpTtsCatalogDraft.kt（34 行，3 个类型）逐项复刻。
 *
 * 形态差异：@Keep 注解删除；data class -> class（无参构造 + 字段默认值，现有调用点按字段赋值）；
 * List<String> -> string[]；isEmpty 计算属性 -> 同名 getter。
 * 上游注释（语义要保留）：草稿只活在导入流程里，权威副本是 read_aloud_voices 表，不写回 HttpTTS 行。
 */
export class HttpTtsSpeakerDraft {
  speakerName: string = '';
  toneID: string = '';
  tags: string[] = [];
}

/** 注意构造顺序与上游一致：emotionName 在前、emotionTag 在后（HttpTtsEmotionMapper 按位置构造）。 */
export class HttpTtsEmotionDraft {
  emotionName: string = '';
  emotionTag: string = '';

  constructor(emotionName: string = '', emotionTag: string = '') {
    this.emotionName = emotionName;
    this.emotionTag = emotionTag;
  }
}

export class HttpTtsCatalogDraft {
  speakers: HttpTtsSpeakerDraft[] = [];
  emotions: HttpTtsEmotionDraft[] = [];

  get isEmpty(): boolean {
    return this.speakers.length === 0 && this.emotions.length === 0;
  }
}
