import { CloudTtsAudio, CloudTtsEngine, CloudTtsSynthesisRequest, CloudTtsVoiceDescriptor } from '../../../domain/model/readaloud/CloudTtsModels';
import { util } from '@kit.ArkTS';

/**
 * CloudTtsProvider —— 上游 help/readaloud/playback/CloudTtsProvider.kt（73 行）逐项复刻。
 * 提供商接口 + HTTP 客户端边界 + 工具函数（requireCloudTtsSuccessful / escapeXml / pcm16MonoToWav / decodeBase64）。
 * 注册表 CloudTtsProviderRegistry 拆到 CloudTtsProviderRegistry.ets（ArkTS 端禁止循环 import：
 * 注册表 import 七家提供商，提供商 import 本文件的接口与工具；类名/方法名/默认七家顺序与上游一致）。
 *
 * 形态差异（平台替身档 4，README 登记）：
 *  - 上游 okHttpClient（help/http 的 120s 读超时客户端）-> CloudTtsHttpClientPort 注入；
 *    case 用 fakeResponses 内存实现（沿 #555 rss-source-importer 惯例）；产品接线侧由组合根注入。
 *  - java.nio.ByteBuffer -> DataView 手写 WAV 头；Kotlin error -> throw Error；
 *  - java.util.Base64 / android.util.Base64 -> 本文件 decodeBase64（标准字母表，忽略空白与 padding）；
 *  - UTF-8 编解码走 @kit.ArkTS 的 util.TextEncoder / util.TextDecoder（与仓内其它模块一致）。
 */

/** 平台替身（档 4）：上游 okhttp3 的请求面（url / method / headers / body bytes）。 */
export interface CloudTtsHttpRequest {
  url: string;
  method: string;
  headers: Record<string, string>;
  body: Uint8Array | null;
}

/** 平台替身（档 4）：上游 okhttp3.Response 的用点子集（code / body bytes / isSuccessful）。 */
export interface CloudTtsHttpResponse {
  code: number;
  body: Uint8Array;
  isSuccessful(): boolean;
}

/** 平台替身（档 4）：上游 OkHttpClient.newCall(request).execute() 的异步投影。 */
export interface CloudTtsHttpClientPort {
  /** 网络失败 throw Error（上游 IOException 同语义）。 */
  newCall(request: CloudTtsHttpRequest): Promise<CloudTtsHttpResponse>;
}

/** 上游 internal interface CloudTtsProvider：提供商接口（同步 -> Promise 系平台差异）。 */
export interface CloudTtsProvider {
  readonly type: string;
  fetchVoices(engine: CloudTtsEngine): Promise<CloudTtsVoiceDescriptor[]>;
  synthesize(engine: CloudTtsEngine, request: CloudTtsSynthesisRequest): Promise<CloudTtsAudio>;
}

/** 上游 internal val cloudTtsHttpClient（lazy） -> 组合根注入的端口变量。 */
export let cloudTtsHttpClient: CloudTtsHttpClientPort | null = null;

/** 组合根注入 HTTP 客户端（上游 okHttpClient.newBuilder().readTimeout(120, TimeUnit.SECONDS).build()）。 */
export function installCloudTtsHttpClient(client: CloudTtsHttpClientPort): void {
  cloudTtsHttpClient = client;
}

/** 取已注入的客户端；未注入 throw（fail-closed）。 */
export function requireCloudTtsHttpClient(): CloudTtsHttpClientPort {
  if (cloudTtsHttpClient === null) {
    throw new Error('CloudTtsHttpClient 未注入（组合根需 installCloudTtsHttpClient）');
  }
  return cloudTtsHttpClient;
}

/** UTF-8 编码（@kit.ArkTS util.TextEncoder）。 */
export function utf8Encode(text: string): Uint8Array {
  return new util.TextEncoder().encodeInto(text);
}

/** UTF-8 解码（@kit.ArkTS util.TextDecoder）。 */
export function utf8Decode(bytes: Uint8Array): string {
  return util.TextDecoder.create('utf-8').decodeToString(bytes);
}

/** 上游 Response.requireCloudTtsSuccessful(providerName)：非 2xx throw，附响应体前 2000 字符。 */
export function requireCloudTtsSuccessful(response: CloudTtsHttpResponse, providerName: string): CloudTtsHttpResponse {
  if (response.isSuccessful()) return response;
  const detail = utf8Decode(response.body).trim().substring(0, 2000);
  const suffix = detail !== '' ? '：' + detail : '';
  throw new Error(providerName + ' 请求失败：HTTP ' + response.code + suffix);
}

/** 上游 String.escapeXml()：XML 五个保留字符转义。 */
export function escapeXml(text: string): string {
  let out = '';
  for (const ch of text) {
    if (ch === '&') { out += '&amp;'; }
    else if (ch === '<') { out += '&lt;'; }
    else if (ch === '>') { out += '&gt;'; }
    else if (ch === '"') { out += '&quot;'; }
    else if (ch === "'") { out += '&apos;'; }
    else { out += ch; }
  }
  return out;
}

/** Android Base64.DEFAULT 解码（标准字母表 + '=' padding；忽略空白）。 */
export function decodeBase64(text: string): Uint8Array {
  const cleaned = text.replace(/[\r\n\t ]/g, '');
  const table = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
  const out: number[] = [];
  let buffer = 0;
  let bits = 0;
  for (let i = 0; i < cleaned.length; i++) {
    const ch = cleaned.charAt(i);
    if (ch === '=') break;
    const value = table.indexOf(ch);
    if (value < 0) throw new Error('bad base-64');
    buffer = (buffer << 6) | value;
    bits += 6;
    if (bits >= 8) {
      bits -= 8;
      out.push((buffer >> bits) & 0xff);
    }
  }
  return new Uint8Array(out);
}

const WAV_HEADER_SIZE: number = 44;

/** 上游 pcm16MonoToWav(pcm, sampleRate)：44 字节小端 WAV 头 + PCM16 单声道数据。 */
export function pcm16MonoToWav(pcm: Uint8Array, sampleRate: number): Uint8Array {
  const output = new Uint8Array(WAV_HEADER_SIZE + pcm.length);
  const view = new DataView(output.buffer);
  let offset = 0;
  const writeString = (s: string) => {
    for (let i = 0; i < s.length; i++) { output[offset++] = s.charCodeAt(i); }
  };
  writeString('RIFF');
  view.setUint32(offset, 36 + pcm.length, true); offset += 4;
  writeString('WAVE');
  writeString('fmt ');
  view.setUint32(offset, 16, true); offset += 4;
  view.setUint16(offset, 1, true); offset += 2; // PCM
  view.setUint16(offset, 1, true); offset += 2; // mono
  view.setUint32(offset, sampleRate, true); offset += 4;
  view.setUint32(offset, sampleRate * 2, true); offset += 4; // byte rate
  view.setUint16(offset, 2, true); offset += 2; // block align
  view.setUint16(offset, 16, true); offset += 2; // bits per sample
  writeString('data');
  view.setUint32(offset, pcm.length, true); offset += 4;
  output.set(pcm, offset);
  return output;
}
