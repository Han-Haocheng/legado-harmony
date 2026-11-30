/**
 * CloudTtsModels —— 上游 domain/model/readaloud/CloudTtsModels.kt（148 行，8 个类型）逐项复刻。
 *
 * 形态差异（本仓既有做法）：
 *  - data class -> 带只读字段与默认值构造参数的类；Float -> number；Int? -> number | null；
 *    ByteArray -> Uint8Array；List<String> -> string[]；
 *  - enum class CloudTtsProviderType(val storageValue: String) 带 companion fromStorage()：
 *    ArkTS enum 挂不了方法，改用「类 + 静态常量」（常量值即 storageValue）+ 静态 fromStorage()；
 *  - enum class CloudTtsVoiceCatalogType（无 payload）-> ArkTS enum；
 *  - 上游扩展属性 val CloudTtsProviderType.profile -> 导出函数 cloudTtsProviderProfile(type)；
 *  - createdAt/updatedAt 上游默认 System.currentTimeMillis()，本端构造时必填（接口层不写函数默认值）。
 */
export class CloudTtsEngine {
  readonly id: string;
  readonly name: string;
  /** 上游 provider: CloudTtsProviderType（本端为其常量值，见 CloudTtsProviderType） */
  readonly provider: string;
  readonly baseUrl: string;
  readonly apiKey: string;
  readonly secretKey: string;
  readonly region: string;
  readonly appId: string;
  readonly model: string;
  readonly optionsJson: string;
  readonly enabled: boolean;
  readonly createdAt: number;
  readonly updatedAt: number;

  constructor(id: string, name: string, provider: string, baseUrl: string = '', apiKey: string = '',
    secretKey: string = '', region: string = '', appId: string = '', model: string = '',
    optionsJson: string = '{}', enabled: boolean = true, createdAt: number = 0, updatedAt: number = 0) {
    this.id = id;
    this.name = name;
    this.provider = provider;
    this.baseUrl = baseUrl;
    this.apiKey = apiKey;
    this.secretKey = secretKey;
    this.region = region;
    this.appId = appId;
    this.model = model;
    this.optionsJson = optionsJson;
    this.enabled = enabled;
    this.createdAt = createdAt;
    this.updatedAt = updatedAt;
  }
}

/** 上游 enum class CloudTtsProviderType(val storageValue: String)：常量值即 storageValue */
export class CloudTtsProviderType {
  static readonly OpenAiSpeech: string = 'openai_speech';
  static readonly GeminiTts: string = 'gemini_tts';
  static readonly Mimo: string = 'mimo';
  static readonly AzureSpeech: string = 'azure_speech';
  static readonly AlibabaCloud: string = 'alibaba_cloud';
  static readonly AwsPolly: string = 'aws_polly';
  static readonly Volcengine: string = 'volcengine';

  /** 上游 companion object { fun fromStorage(value) = entries.firstOrNull { it.storageValue == value } ?: Mimo } */
  static fromStorage(value: string): string {
    const all: string[] = CloudTtsProviderType.values();
    for (let i = 0; i < all.length; i++) {
      if (all[i] === value) {
        return all[i];
      }
    }
    return CloudTtsProviderType.Mimo;
  }

  /** 全部 provider 常量值（按业务顺序，供 UI 遍历；新增 provider 时同步这里） */
  static values(): string[] {
    return [CloudTtsProviderType.OpenAiSpeech, CloudTtsProviderType.GeminiTts,
      CloudTtsProviderType.Mimo, CloudTtsProviderType.AzureSpeech, CloudTtsProviderType.AlibabaCloud,
      CloudTtsProviderType.AwsPolly, CloudTtsProviderType.Volcengine];
  }
}

export enum CloudTtsVoiceCatalogType {
  BuiltIn = 'BuiltIn',
  Remote = 'Remote',
  Partial = 'Partial'
}

export class CloudTtsProviderProfile {
  readonly displayName: string;
  readonly defaultModel: string;
  readonly apiKeyLabel: string;
  readonly modelLabel: string;
  readonly modelOptions: string[];
  readonly regionOptions: string[];
  readonly audioFormats: string[];
  readonly voiceCatalogType: CloudTtsVoiceCatalogType;

  constructor(displayName: string, defaultModel: string = '', apiKeyLabel: string = 'API Key',
    modelLabel: string = '模型', modelOptions: string[] = [], regionOptions: string[] = [],
    audioFormats: string[] = ['mp3'],
    voiceCatalogType: CloudTtsVoiceCatalogType = CloudTtsVoiceCatalogType.BuiltIn) {
    this.displayName = displayName;
    this.defaultModel = defaultModel;
    this.apiKeyLabel = apiKeyLabel;
    this.modelLabel = modelLabel;
    this.modelOptions = modelOptions;
    this.regionOptions = regionOptions;
    this.audioFormats = audioFormats;
    this.voiceCatalogType = voiceCatalogType;
  }
}

/** 上游扩展属性 CloudTtsProviderType.profile：返回该 provider 的展示/选项配置 */
export function cloudTtsProviderProfile(type: string): CloudTtsProviderProfile {
  if (type === CloudTtsProviderType.OpenAiSpeech) {
    return new CloudTtsProviderProfile('OpenAI Speech', 'gpt-4o-mini-tts', 'API Key', '模型',
      ['gpt-4o-mini-tts', 'gpt-4o-mini-tts-2025-12-15', 'tts-1', 'tts-1-hd'], [],
      ['mp3', 'opus', 'aac', 'flac', 'wav', 'pcm'], CloudTtsVoiceCatalogType.BuiltIn);
  }
  if (type === CloudTtsProviderType.GeminiTts) {
    return new CloudTtsProviderProfile('Google Gemini TTS', 'gemini-3.1-flash-tts-preview', 'API Key', '模型',
      ['gemini-3.1-flash-tts-preview', 'gemini-2.5-flash-preview-tts', 'gemini-2.5-pro-preview-tts'], [],
      ['wav'], CloudTtsVoiceCatalogType.BuiltIn);
  }
  if (type === CloudTtsProviderType.AzureSpeech) {
    return new CloudTtsProviderProfile('Microsoft Azure Speech', '', 'Speech Key', '模型（可选）', [],
      ['eastasia', 'southeastasia', 'australiaeast', 'northeurope', 'westeurope', 'eastus', 'eastus2',
        'southcentralus', 'westus2', 'westus3', 'japaneast', 'koreacentral', 'centralindia'],
      ['mp3', 'wav', 'ogg'], CloudTtsVoiceCatalogType.Remote);
  }
  if (type === CloudTtsProviderType.AlibabaCloud) {
    return new CloudTtsProviderProfile('Alibaba Cloud Model Studio', 'qwen3-tts-flash', 'API Key', '模型',
      ['qwen3-tts-flash', 'qwen3-tts-instruct-flash'], [], ['wav'], CloudTtsVoiceCatalogType.Partial);
  }
  if (type === CloudTtsProviderType.AwsPolly) {
    return new CloudTtsProviderProfile('Amazon Polly', 'neural', 'Access Key ID', '合成引擎',
      ['standard', 'neural', 'long-form', 'generative'],
      ['us-east-1', 'us-east-2', 'us-west-2', 'ca-central-1', 'eu-central-1', 'eu-west-1', 'eu-west-2',
        'eu-west-3', 'ap-south-1', 'ap-southeast-1', 'ap-southeast-2', 'ap-northeast-1', 'ap-northeast-2'],
      ['mp3', 'ogg_vorbis', 'wav'], CloudTtsVoiceCatalogType.Remote);
  }
  if (type === CloudTtsProviderType.Volcengine) {
    return new CloudTtsProviderProfile('Volcengine Speech', '', 'Access Token', '模型（可选）', [], [],
      ['mp3', 'ogg_opus', 'wav', 'pcm'], CloudTtsVoiceCatalogType.Partial);
  }
  // 上游 Mimo 分支（默认档）：Xiaomi MiMo
  return new CloudTtsProviderProfile('Xiaomi MiMo', 'mimo-v2.5-tts', 'API Key', '模型', [], [],
    ['wav'], CloudTtsVoiceCatalogType.BuiltIn);
}

export class CloudTtsVoiceDescriptor {
  readonly id: string;
  readonly displayName: string;
  readonly locale: string;
  readonly gender: string;
  readonly styles: string[];
  readonly roles: string[];
  readonly supportedModels: string[];
  readonly sampleRate: number | null;

  constructor(id: string, displayName: string, locale: string = '', gender: string = '',
    styles: string[] = [], roles: string[] = [], supportedModels: string[] = [],
    sampleRate: number | null = null) {
    this.id = id;
    this.displayName = displayName;
    this.locale = locale;
    this.gender = gender;
    this.styles = styles;
    this.roles = roles;
    this.supportedModels = supportedModels;
    this.sampleRate = sampleRate;
  }
}

export class CloudTtsSynthesisRequest {
  readonly text: string;
  readonly voiceId: string;
  readonly locale: string;
  readonly style: string;
  readonly role: string;
  readonly instructions: string;
  readonly speed: number;
  readonly pitch: number;
  readonly volume: number;
  readonly format: string;
  readonly sampleRate: number | null;

  constructor(text: string, voiceId: string, locale: string = '', style: string = '', role: string = '',
    instructions: string = '', speed: number = 1, pitch: number = 1, volume: number = 1,
    format: string = 'mp3', sampleRate: number | null = null) {
    this.text = text;
    this.voiceId = voiceId;
    this.locale = locale;
    this.style = style;
    this.role = role;
    this.instructions = instructions;
    this.speed = speed;
    this.pitch = pitch;
    this.volume = volume;
    this.format = format;
    this.sampleRate = sampleRate;
  }
}

export class CloudTtsAudio {
  readonly bytes: Uint8Array;
  readonly format: string;
  readonly sampleRate: number | null;

  constructor(bytes: Uint8Array, format: string, sampleRate: number | null = null) {
    this.bytes = bytes;
    this.format = format;
    this.sampleRate = sampleRate;
  }
}
