/**
 * SystemTtsVoiceConfig —— 上游 domain/model/readaloud/SystemTtsVoiceConfig.kt（11 行）逐项复刻。
 *
 * `traitsJson` 的落盘结构；JSON 键名必须与上游 @SerializedName 钉死的键一致
 * （speechRate/pitch）。形态差异：Float? -> number | null。
 */
export class SystemTtsVoiceConfig {
  speechRate: number | null = null;
  pitch: number | null = null;
}
