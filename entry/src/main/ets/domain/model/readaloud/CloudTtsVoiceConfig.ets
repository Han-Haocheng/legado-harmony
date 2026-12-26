/**
 * CloudTtsVoiceConfig —— 上游 domain/model/readaloud/CloudTtsVoiceConfig.kt（21 行）逐项复刻。
 *
 * `traitsJson` 的落盘结构；JSON 键名必须与上游 @SerializedName 钉死的键一致
 * （locale/style/role/instructions/automaticEmotion/characterPersonality/thoughtPerformance/
 *  speed/pitch/volume/format/sampleRate），否则跨版本读不回来。
 * 形态差异：GSON 反射 -> 逐字段；Float 默认 1f -> 1；Boolean? -> boolean | null。
 */
export class CloudTtsVoiceConfig {
  locale: string = '';
  style: string = '';
  role: string = '';
  instructions: string = '';
  automaticEmotion: boolean | null = null;
  characterPersonality: boolean | null = null;
  thoughtPerformance: boolean | null = null;
  speed: number = 1;
  pitch: number = 1;
  volume: number = 1;
  format: string = 'mp3';
  sampleRate: number | null = null;
}
