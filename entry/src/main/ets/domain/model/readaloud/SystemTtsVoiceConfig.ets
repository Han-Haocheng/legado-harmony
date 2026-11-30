/**
 * SystemTtsVoiceConfig —— 上游 domain/model/readaloud/SystemTtsVoiceConfig.kt（11 行）逐项复刻。
 *
 * traitsJson 的落盘结构：键名写死（上游用 @SerializedName），否则 R8 改名后跨版本读不回来。
 * 本端字段名与 JSON 键同名，序列化时按 'speechRate' / 'pitch' 写出即可（键名不要改）。
 */
export class SystemTtsVoiceConfig {
  /** 上游 @SerializedName("speechRate") val speechRate: Float? */
  readonly speechRate: number | null;
  /** 上游 @SerializedName("pitch") val pitch: Float? */
  readonly pitch: number | null;

  constructor(speechRate: number | null = null, pitch: number | null = null) {
    this.speechRate = speechRate;
    this.pitch = pitch;
  }
}
