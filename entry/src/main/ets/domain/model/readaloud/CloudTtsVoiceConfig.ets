/**
 * CloudTtsVoiceConfig —— 上游 domain/model/readaloud/CloudTtsVoiceConfig.kt（21 行）逐项复刻。
 *
 * `traitsJson` 的落盘结构。上游用 @SerializedName 把键名写死（R8 改名后也要能跨版本读回），
 * 本端没有注解层，键名以 CLOUD_TTS_VOICE_CONFIG_KEYS 常量表写死（与 JSON 序列化层对接时用它取键）。
 *
 * 形态差异：data class -> class（readonly 字段 + 默认值）；Float -> number；Int?/Boolean? -> number|null / boolean|null。
 */

/** 上游 @SerializedName 的键名（落盘契约，禁止改） */
export class CloudTtsVoiceConfigKeys {
  static readonly locale: string = 'locale';
  static readonly style: string = 'style';
  static readonly role: string = 'role';
  static readonly instructions: string = 'instructions';
  static readonly automaticEmotion: string = 'automaticEmotion';
  static readonly characterPersonality: string = 'characterPersonality';
  static readonly thoughtPerformance: string = 'thoughtPerformance';
  static readonly speed: string = 'speed';
  static readonly pitch: string = 'pitch';
  static readonly volume: string = 'volume';
  static readonly format: string = 'format';
  static readonly sampleRate: string = 'sampleRate';
}

export class CloudTtsVoiceConfig {
  readonly locale: string;
  readonly style: string;
  readonly role: string;
  readonly instructions: string;
  readonly automaticEmotion: boolean | null;
  readonly characterPersonality: boolean | null;
  readonly thoughtPerformance: boolean | null;
  readonly speed: number;
  readonly pitch: number;
  readonly volume: number;
  readonly format: string;
  readonly sampleRate: number | null;

  constructor(locale: string = '', style: string = '', role: string = '', instructions: string = '',
    automaticEmotion: boolean | null = null, characterPersonality: boolean | null = null,
    thoughtPerformance: boolean | null = null, speed: number = 1, pitch: number = 1, volume: number = 1,
    format: string = 'mp3', sampleRate: number | null = null) {
    this.locale = locale;
    this.style = style;
    this.role = role;
    this.instructions = instructions;
    this.automaticEmotion = automaticEmotion;
    this.characterPersonality = characterPersonality;
    this.thoughtPerformance = thoughtPerformance;
    this.speed = speed;
    this.pitch = pitch;
    this.volume = volume;
    this.format = format;
    this.sampleRate = sampleRate;
  }
}
