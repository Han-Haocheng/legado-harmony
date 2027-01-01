import { CloudTtsProvider } from './CloudTtsProvider';
import { OpenAiCloudTtsProvider } from './OpenAiCloudTtsProvider';
import { GeminiCloudTtsProvider } from './GeminiCloudTtsProvider';
import { MimoCloudTtsProvider } from './MimoCloudTtsProvider';
import { AzureSpeechCloudTtsProvider } from './AzureSpeechCloudTtsProvider';
import { AlibabaCloudTtsProvider } from './AlibabaCloudTtsProvider';
import { AwsPollyCloudTtsProvider } from './AwsPollyCloudTtsProvider';
import { VolcengineCloudTtsProvider } from './VolcengineCloudTtsProvider';

/**
 * CloudTtsProviderRegistry —— 上游 help/readaloud/playback/CloudTtsProvider.kt 的 CloudTtsProviderRegistry。
 * 与上游同一默认构造：不传 providers 时按固定顺序注册七家（重复 provider.type 后者覆盖）。
 * 拆到独立文件的原因：ArkTS 端不接受循环 import（注册表 import 七家提供商，提供商 import 基类）。
 */
export class CloudTtsProviderRegistry {
  private readonly providersByType: Map<string, CloudTtsProvider>;

  constructor(providers?: CloudTtsProvider[]) {
    const list: CloudTtsProvider[] = providers === undefined ? [
      new OpenAiCloudTtsProvider(),
      new GeminiCloudTtsProvider(),
      new MimoCloudTtsProvider(),
      new AzureSpeechCloudTtsProvider(),
      new AlibabaCloudTtsProvider(),
      new AwsPollyCloudTtsProvider(),
      new VolcengineCloudTtsProvider(),
    ] : providers;
    this.providersByType = new Map<string, CloudTtsProvider>();
    for (const provider of list) {
      this.providersByType.set(provider.type, provider);
    }
  }

  /** 上游 get(type)：找不到 throw（error 同语义）。 */
  get(type: string): CloudTtsProvider {
    const provider = this.providersByType.get(type);
    if (provider === undefined) {
      throw new Error('不支持的云 TTS 引擎：' + type);
    }
    return provider;
  }
}
