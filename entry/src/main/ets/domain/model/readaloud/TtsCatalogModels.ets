/**
 * TtsCatalogModels —— 上游 domain/model/readaloud/TtsCatalogModels.kt（34 行，3 个类型）逐项复刻。
 *
 * 形态差异：data class -> 带只读字段与带默认值构造参数的类；enum class -> ArkTS enum；
 * Int? -> number | null；List<String> -> string[]（默认空数组）。
 * 上游注释（语义要保留）：TtsEngineDescriptor 描述「已配置的合成引擎」，原生音色另行发现，
 * 与用户预设分开；TtsNativeVoice 在成为 ReadAloudVoice 预设之前不落库。
 */
export enum TtsEngineKind {
  System = 'System',
  Cloud = 'Cloud',
  Http = 'Http'
}

export class TtsEngineDescriptor {
  readonly id: string;
  readonly kind: TtsEngineKind;
  readonly sourceId: string;
  readonly displayName: string;
  readonly providerName: string;
  readonly supportsVoiceDiscovery: boolean;
  readonly loginUrl: string;

  constructor(id: string, kind: TtsEngineKind, sourceId: string, displayName: string,
    providerName: string = '', supportsVoiceDiscovery: boolean = false, loginUrl: string = '') {
    this.id = id;
    this.kind = kind;
    this.sourceId = sourceId;
    this.displayName = displayName;
    this.providerName = providerName;
    this.supportsVoiceDiscovery = supportsVoiceDiscovery;
    this.loginUrl = loginUrl;
  }
}

export class TtsNativeVoice {
  readonly id: string;
  readonly engineId: string;
  readonly displayName: string;
  readonly locale: string;
  readonly gender: string;
  readonly quality: number | null;
  readonly latency: number | null;
  readonly requiresNetwork: boolean;
  readonly styles: string[];
  readonly roles: string[];
  readonly supportedModels: string[];
  readonly sampleRate: number | null;

  constructor(id: string, engineId: string, displayName: string, locale: string = '',
    gender: string = '', quality: number | null = null, latency: number | null = null,
    requiresNetwork: boolean = false, styles: string[] = [], roles: string[] = [],
    supportedModels: string[] = [], sampleRate: number | null = null) {
    this.id = id;
    this.engineId = engineId;
    this.displayName = displayName;
    this.locale = locale;
    this.gender = gender;
    this.quality = quality;
    this.latency = latency;
    this.requiresNetwork = requiresNetwork;
    this.styles = styles;
    this.roles = roles;
    this.supportedModels = supportedModels;
    this.sampleRate = sampleRate;
  }
}
