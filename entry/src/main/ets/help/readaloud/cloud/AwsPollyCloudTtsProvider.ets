import { CloudTtsAudio, CloudTtsEngine, CloudTtsProviderType, CloudTtsSynthesisRequest, CloudTtsVoiceDescriptor } from '../../../domain/model/readaloud/CloudTtsModels';
import { CloudTtsHttpRequest, CloudTtsProvider, pcm16MonoToWav, requireCloudTtsHttpClient, requireCloudTtsSuccessful, utf8Decode, utf8Encode } from './CloudTtsProvider';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';

/**
 * AwsPollyCloudTtsProvider —— 上游 help/readaloud/playback/AwsPollyCloudTtsProvider.kt（149 行）逐项复刻。
 * AWS SigV4 签名：Mac/MD -> @kit.CryptoArchitectureKit（SHA-256 / HMAC-SHA256）；
 * Date/SimpleDateFormat UTC -> Date 的 UTC getter；URI/URLEncoder/MessageDigest -> 本地等价函数（README 证据边界登记）。
 */
export class AwsPollyCloudTtsProvider implements CloudTtsProvider {
  readonly type: string = CloudTtsProviderType.AwsPolly;

  private static readonly FORMATS: string[] = ['mp3', 'ogg_vorbis', 'pcm'];

  async fetchVoices(engine: CloudTtsEngine): Promise<CloudTtsVoiceDescriptor[]> {
    const engineName = engine.model.trim() !== '' ? engine.model : 'neural';
    const result: CloudTtsVoiceDescriptor[] = [];
    let nextToken = '';
    do {
      let query = 'Engine=' + AwsPollyCloudTtsProvider.urlEncode(engineName) + '&IncludeAdditionalLanguageCodes=yes';
      if (nextToken.trim() !== '') {
        query += '&NextToken=' + AwsPollyCloudTtsProvider.urlEncode(nextToken);
      }
      const url = (await this.endpoint(engine)) + '/v1/voices?' + query;
      const httpRequest = await this.signedRequest(engine, 'GET', url, new Uint8Array(0));
      const response = await requireCloudTtsHttpClient().newCall(httpRequest);
      requireCloudTtsSuccessful(response, 'Amazon Polly');
      const json = JSON.parse(utf8Decode(response.body)) as Record<string, Object>;
      const voicesRaw = json['Voices'];
      if (!Array.isArray(voicesRaw)) throw new Error('Amazon Polly Voices 缺失');
      const voices = voicesRaw as Array<Record<string, Object>>;
      for (const voice of voices) {
        const idRaw = voice['Id'];
        if (typeof idRaw !== 'string') throw new Error('Amazon Polly Voices.Id 缺失');
        const id = idRaw as string;
        const models: string[] = [];
        const supportedRaw = voice['SupportedEngines'];
        if (Array.isArray(supportedRaw)) {
          for (const item of supportedRaw as Array<Object>) { models.push(String(item)); }
        }
        result.push(new CloudTtsVoiceDescriptor(
          id,
          AwsPollyCloudTtsProvider.optString(voice, 'Name', id),
          AwsPollyCloudTtsProvider.optString(voice, 'LanguageCode', ''),
          AwsPollyCloudTtsProvider.optString(voice, 'Gender', ''),
          [], [], models, null));
      }
      nextToken = AwsPollyCloudTtsProvider.optString(json, 'NextToken', '');
    } while (nextToken.trim() !== '');
    const seen = new Set<string>();
    const distinct: CloudTtsVoiceDescriptor[] = [];
    for (const voice of result) {
      if (!seen.has(voice.id)) {
        seen.add(voice.id);
        distinct.push(voice);
      }
    }
    return distinct;
  }

  async synthesize(engine: CloudTtsEngine, request: CloudTtsSynthesisRequest): Promise<CloudTtsAudio> {
    if (request.text.trim() === '') throw new Error('朗读文本不能为空');
    const lowerFormat = request.format.toLowerCase();
    const format = lowerFormat === 'wav' ? 'pcm' : lowerFormat;
    if (!AwsPollyCloudTtsProvider.FORMATS.includes(format)) {
      throw new Error('Amazon Polly 不支持音频格式：' + request.format);
    }
    const body: Record<string, Object> = {
      'Engine': engine.model.trim() !== '' ? engine.model : 'neural',
      'OutputFormat': format,
      'Text': request.text,
      'TextType': 'text',
      'VoiceId': request.voiceId,
    };
    if (request.locale.trim() !== '') { body['LanguageCode'] = request.locale; }
    if (request.sampleRate !== null) { body['SampleRate'] = String(request.sampleRate); }
    const bodyBytes = utf8Encode(JSON.stringify(body));
    const url = (await this.endpoint(engine)) + '/v1/speech';
    const httpRequest = await this.signedRequest(engine, 'POST', url, bodyBytes);
    httpRequest.headers['Content-Type'] = 'application/json';
    const response = await requireCloudTtsHttpClient().newCall(httpRequest);
    requireCloudTtsSuccessful(response, 'Amazon Polly');
    const bytes = response.body;
    if (bytes.length === 0) {
      throw new Error('Amazon Polly 没有返回音频数据');
    }
    if (format === 'pcm') {
      const sampleRate = request.sampleRate !== null ? request.sampleRate : 24000;
      return new CloudTtsAudio(pcm16MonoToWav(bytes, sampleRate), 'wav', sampleRate);
    }
    return new CloudTtsAudio(bytes, format, request.sampleRate);
  }

  private async signedRequest(engine: CloudTtsEngine, method: string, url: string, body: Uint8Array): Promise<CloudTtsHttpRequest> {
    if (engine.apiKey.trim() === '') throw new Error('AWS Access Key ID 不能为空');
    if (engine.secretKey.trim() === '') throw new Error('AWS Secret Access Key 不能为空');
    if (engine.region.trim() === '') throw new Error('AWS 区域不能为空');
    const now = new Date();
    const amzDate = AwsPollyCloudTtsProvider.amzDate(now);
    const date = AwsPollyCloudTtsProvider.utcDate(now);
    const uri = AwsPollyCloudTtsProvider.parseUri(url);
    const payloadHash = await AwsPollyCloudTtsProvider.sha256Hex(body);
    const queryParts = uri.rawQuery.split('&').filter((part) => part.trim() !== '');
    queryParts.sort();
    const canonicalQuery = queryParts.join('&');
    const canonicalHeaders = 'host:' + uri.host + '\nx-amz-content-sha256:' + payloadHash + '\nx-amz-date:' + amzDate + '\n';
    const signedHeaders = 'host;x-amz-content-sha256;x-amz-date';
    const canonicalPath = uri.rawPath.trim() !== '' ? uri.rawPath : '/';
    const canonicalRequest = [method, canonicalPath, canonicalQuery, canonicalHeaders, signedHeaders, payloadHash].join('\n');
    const scope = date + '/' + engine.region + '/polly/aws4_request';
    const canonicalDigest = await AwsPollyCloudTtsProvider.sha256Hex(utf8Encode(canonicalRequest));
    const stringToSign = 'AWS4-HMAC-SHA256\n' + amzDate + '\n' + scope + '\n' + canonicalDigest;
    let signingKey = await AwsPollyCloudTtsProvider.hmacSha256(utf8Encode('AWS4' + engine.secretKey), utf8Encode(date));
    signingKey = await AwsPollyCloudTtsProvider.hmacSha256(signingKey, utf8Encode(engine.region));
    signingKey = await AwsPollyCloudTtsProvider.hmacSha256(signingKey, utf8Encode('polly'));
    signingKey = await AwsPollyCloudTtsProvider.hmacSha256(signingKey, utf8Encode('aws4_request'));
    const signature = AwsPollyCloudTtsProvider.bytesToHex(await AwsPollyCloudTtsProvider.hmacSha256(signingKey, utf8Encode(stringToSign)));
    const authorization = 'AWS4-HMAC-SHA256 Credential=' + engine.apiKey + '/' + scope +
      ', SignedHeaders=' + signedHeaders + ', Signature=' + signature;
    const headers: Record<string, string> = {
      'Host': uri.host,
      'X-Amz-Date': amzDate,
      'X-Amz-Content-Sha256': payloadHash,
      'Authorization': authorization,
    };
    return { url: url, method: method, headers: headers, body: method === 'GET' ? null : body };
  }

  private async endpoint(engine: CloudTtsEngine): Promise<string> {
    const trimmed = engine.baseUrl.trim().replace(/\/+$/, '');
    if (trimmed !== '') return trimmed;
    if (engine.region.trim() === '') throw new Error('AWS 区域不能为空');
    return 'https://polly.' + engine.region + '.amazonaws.com';
  }

  private static optString(obj: Record<string, Object>, key: string, fallback: string): string {
    const value = obj[key];
    if (value === undefined || value === null) return fallback;
    if (typeof value === 'string') return value as string;
    if (typeof value === 'number' || typeof value === 'boolean') return String(value);
    return fallback;
  }

  private static pad2(value: number): string {
    return value < 10 ? '0' + value : String(value);
  }

  private static utcDate(date: Date): string {
    return String(date.getUTCFullYear()) + AwsPollyCloudTtsProvider.pad2(date.getUTCMonth() + 1) +
      AwsPollyCloudTtsProvider.pad2(date.getUTCDate());
  }

  private static amzDate(date: Date): string {
    return AwsPollyCloudTtsProvider.utcDate(date) + 'T' + AwsPollyCloudTtsProvider.pad2(date.getUTCHours()) +
      AwsPollyCloudTtsProvider.pad2(date.getUTCMinutes()) + AwsPollyCloudTtsProvider.pad2(date.getUTCSeconds()) + 'Z';
  }

  private static parseUri(url: string): ParsedUri {
    let rest = url;
    const scheme = rest.indexOf('://');
    if (scheme >= 0) rest = rest.substring(scheme + 3);
    const hashIndex = rest.indexOf('#');
    if (hashIndex >= 0) rest = rest.substring(0, hashIndex);
    let rawQuery = '';
    const queryIndex = rest.indexOf('?');
    if (queryIndex >= 0) {
      rawQuery = rest.substring(queryIndex + 1);
      rest = rest.substring(0, queryIndex);
    }
    let host = rest;
    let rawPath = '';
    const slashIndex = rest.indexOf('/');
    if (slashIndex >= 0) {
      host = rest.substring(0, slashIndex);
      rawPath = rest.substring(slashIndex);
    }
    const at = host.lastIndexOf('@');
    if (at >= 0) host = host.substring(at + 1);
    if (host.startsWith('[')) {
      const close = host.indexOf(']');
      if (close >= 0) host = host.substring(0, close + 1);
    } else {
      const colon = host.lastIndexOf(':');
      if (colon >= 0) host = host.substring(0, colon);
    }
    return { host: host, rawPath: rawPath, rawQuery: rawQuery };
  }

  /** java.net.URLEncoder.encode(value, UTF-8) 等价：字母数字与 -_.* 原样，空格 -> +，其余 %XX 大写。 */
  private static urlEncode(value: string): string {
    const bytes = utf8Encode(value);
    const safe = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.*';
    const digits = '0123456789ABCDEF';
    let out = '';
    for (const byte of bytes) {
      if (safe.indexOf(String.fromCharCode(byte)) >= 0) {
        out += String.fromCharCode(byte);
      } else if (byte === 0x20) {
        out += '+';
      } else {
        out += '%' + digits.charAt((byte >> 4) & 0x0f) + digits.charAt(byte & 0x0f);
      }
    }
    return out;
  }

  private static bytesToHex(bytes: Uint8Array): string {
    let out = '';
    for (let i = 0; i < bytes.length; i++) {
      const part = bytes[i].toString(16);
      out += part.length === 1 ? '0' + part : part;
    }
    return out;
  }

  private static async sha256Hex(data: Uint8Array): Promise<string> {
    const md = cryptoFramework.createMd('SHA256');
    if (data.length > 0) { await md.update({ data: data }); }
    const digest = await md.digest();
    return AwsPollyCloudTtsProvider.bytesToHex(digest.data);
  }

  private static async hmacSha256(key: Uint8Array, message: Uint8Array): Promise<Uint8Array> {
    const generator = cryptoFramework.createSymKeyGenerator('HMAC');
    const symKey = await generator.convertKey({ data: key });
    const mac = cryptoFramework.createMac('SHA256');
    await mac.init(symKey);
    if (message.length > 0) { await mac.update({ data: message }); }
    const output = await mac.doFinal();
    return output.data;
  }
}

interface ParsedUri {
  host: string;
  rawPath: string;
  rawQuery: string;
}
