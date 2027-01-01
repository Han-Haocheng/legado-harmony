/**
 * HTTP TTS 合成器：源规则 -> 请求 -> 音频字节 -> 缓存文件。
 *
 * 上游对照：help/readaloud/playback/HttpTtsAudioSynthesizer.kt（159 行）。逐段映射：
 *   openStream() -> fetch()：发请求、校验 Content-Type、拿字节；
 *   synthesize() -> synthesize()：把字节写进缓存文件并返回路径；
 *   配额         -> HttpTtsSynthesisLimiter.shared.acquire(sourceId, synthesisThreadCount)；
 *   缓存键       -> httpTtsAudioCacheSourceKey 的逐字段拼接（同上游）。
 *
 * 与上游的必然差异：上游边下边播（InputStream + ExoPlayer），AVPlayer 只能吃 URL/fd，
 * 所以这里必须「先落文件再播」。落盘位置在应用缓存目录，文件名 = 缓存键的 32 位哈希。
 *
 * 未搬（见 INVENTORY §5）：okhttp CookieJar、loginCheckJs 的「登录检测后换响应」、
 * 边下边播的流式读取。
 */
import { http } from '@kit.NetworkKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { HttpTTS } from '../../../../data/entities/HttpTTS';
import { Logger } from '../../../../utils/AppLog';
import { md5Encode16 } from '../../../../utils/MD5Utils';
import { HttpTtsRequest, HttpTtsRequestBuilder, HttpTtsSpeakContext } from '../../../../model/tts/HttpTtsRequest';

import { HttpTtsEmotionMapper } from './HttpTtsEmotionMapper';
import { HttpTtsSynthesisLimiter } from './HttpTtsSynthesisLimiter';
import { ReadAloudVoice } from '../../../../domain/model/readaloud/ReadAloudSpeechModels';
import { HttpTtsEmotionDraft } from '../../../../domain/model/readaloud/HttpTtsCatalogDraft';


/** 合成结果。ok=false 时 error 说明原因。 */
export class HttpTtsAudioResult {
  ok: boolean = false;
  path: string = '';
  contentType: string = '';
  byteLength: number = 0;
  error: string = '';
  /** 仅 fetch 内部使用：响应字节（落盘后不再持有）。 */
  bytes: ArrayBuffer | null = null;
}

export class HttpTtsAudioSynthesizer {
  /** 上游 readTimeout = 300 * 1000（合成可能很慢）。 */
  static readonly READ_TIMEOUT_MS: number = 300000;
  static readonly CONNECT_TIMEOUT_MS: number = 30000;

  private cacheDir: string = '';

  /** 缓存目录由 EntryAbility/服务启动时注入（context.cacheDir）。 */
  setCacheDir(dir: string): void {
    this.cacheDir = dir;
    try {
      fs.mkdirSync(dir, true);
    } catch (e) {
      Logger.error('HttpTtsAudioSynthesizer: 建缓存目录失败 ' + (e as Error).message);
    }
  }

  getCacheDir(): string {
    return this.cacheDir;
  }

  /**
   * 合成一句到缓存文件。
   *
   * 上游 synthesize(voice, text, output)：配额 -> openStream -> 写文件；
   * 失败时不留半成品（上游 output.delete()）。
   */
  async synthesize(source: HttpTTS, text: string, voice: ReadAloudVoice | null,
    emotion: string, chapterTitle: string = '', speechRate: number = 10): Promise<HttpTtsAudioResult> {
    const result = new HttpTtsAudioResult();
    if (this.cacheDir.length === 0) {
      result.error = '未设置缓存目录';
      return result;
    }
    const request: HttpTtsRequest = this.buildRequest(source, text, voice, emotion);
    if (request.url.length === 0) {
      result.error = '源 url 为空';
      return result;
    }
    // 上游缓存文件名 = md5(引擎 + 语速 + 句子文本)：文本必须参与，否则相邻句子会互相覆盖。
    const path: string = this.cacheDir + '/' + HttpTtsAudioSynthesizer.sentenceFileName(
      source, text, voice, emotion, chapterTitle, speechRate) + '.audio';
    const cachedSize: number = HttpTtsAudioSynthesizer.fileSize(path);
    if (cachedSize > 0) {
      result.ok = true;
      result.path = path;
      result.byteLength = cachedSize;
      return result;
    }

    const release: () => void = await HttpTtsSynthesisLimiter.shared.acquire(
      source.id.toString(), source.synthesisThreadCount);
    try {
      const fetched: HttpTtsAudioResult = await this.fetch(request);
      if (!fetched.ok) {
        result.error = fetched.error;
        return result;
      }
      const bytes: ArrayBuffer | null = fetched.bytes;
      if (bytes === null) {
        result.error = '响应字节为空';
        return result;
      }
      HttpTtsAudioSynthesizer.writeFile(path, bytes);
      const size: number = HttpTtsAudioSynthesizer.fileSize(path);
      if (size === 0) {
        result.error = '写缓存失败';
        return result;
      }
      result.ok = true;
      result.path = path;
      result.contentType = fetched.contentType;
      result.byteLength = size;
      return result;
    } finally {
      // 配额持续到响应字节消费完才释放（上游同语义：不能在收到响应头时释放）。
      release();
    }
  }

  /** 发请求拿音频字节（对应上游 openStream 的请求 + Content-Type 校验）。 */
  private async fetch(request: HttpTtsRequest): Promise<HttpTtsAudioResult> {
    const result = new HttpTtsAudioResult();
    const options: http.HttpRequestOptions = {
      method: request.method === 'POST' ? http.RequestMethod.POST : http.RequestMethod.GET,
      header: request.headers,
      expectDataType: http.HttpDataType.ARRAY_BUFFER,
      connectTimeout: HttpTtsAudioSynthesizer.CONNECT_TIMEOUT_MS,
      readTimeout: HttpTtsAudioSynthesizer.READ_TIMEOUT_MS
    };
    if (request.body !== null && request.body.length > 0) {
      options.extraData = request.body;
    }
    const client: http.HttpRequest = http.createHttp();
    try {
      const response: http.HttpResponse = await client.request(request.url, options);
      const contentType: string = HttpTtsAudioSynthesizer.headerOf(response, 'content-type');
      const shortType: string = contentType.split(';')[0].trim().toLowerCase();
      if (!HttpTtsAudioSynthesizer.isAudioContentType(shortType, request.expectedContentType)) {
        result.error = 'TTS 服务器返回的不是音频（Content-Type=' + contentType + '）';
        Logger.error('HttpTtsAudioSynthesizer: ' + result.error);
        return result;
      }
      if (response.responseCode !== 200) {
        result.error = 'HTTP ' + response.responseCode.toString();
        return result;
      }
      const bytes: ArrayBuffer = response.result as ArrayBuffer;
      if (bytes.byteLength === 0) {
        result.error = '响应为空';
        return result;
      }
      result.ok = true;
      result.contentType = shortType;
      result.byteLength = bytes.byteLength;
      result.bytes = bytes;
      return result;
    } catch (e) {
      const error = e as BusinessError;
      result.error = '请求失败 code=' + error.code.toString() + ' message=' + error.message;
      Logger.error('HttpTtsAudioSynthesizer: ' + result.error);
      return result;
    } finally {
      client.destroy();
    }
  }

  /** 上游：json / text 响应一律当错误（把响应当音频播会直接播噪音）；声明了 contentType 则按正则校验。 */
  private static isAudioContentType(contentType: string, expected: string | null): boolean {
    if (contentType === 'application/json' || contentType.startsWith('text/')) {
      return false;
    }
    if (expected === null || expected.length === 0) {
      return true;
    }
    try {
      return new RegExp(expected).test(contentType);
    } catch (e) {
      return true;
    }
  }

  /** 取响应头（@ohos.net.http 的 header 是 Object，用 JSON 往返读字段，不做类型断言）。 */
  private static headerOf(response: http.HttpResponse, name: string): string {
    try {
      const map: Record<string, string> = JSON.parse(JSON.stringify(response.header)) as Record<string, string>;
      for (const key of Object.keys(map)) {
        if (key.toLowerCase() === name) {
          return map[key];
        }
      }
    } catch (e) {
      Logger.warn('HttpTtsAudioSynthesizer: 读响应头失败 ' + (e as Error).message);
    }
    return '';
  }

  private static fileSize(path: string): number {
    try {
      return fs.statSync(path).size;
    } catch (e) {
      return 0;
    }
  }

  private static writeFile(path: string, bytes: ArrayBuffer): void {
    const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
    try {
      fs.writeSync(file.fd, bytes);
    } finally {
      fs.closeSync(file);
    }
  }

  /**
   * 构造一句的请求（把上游 AnalyzeUrl 的 speak* / current* 参数填好）。
   *
   * 单独暴露是因为流式直读（streamReadAloudAudio）不走缓存文件，需要拿到 URL 直接交给
   * AVPlayer——那条路和落盘合成必须用同一份参数组装，否则两边的缓存名/请求参数会分叉。
   */
  buildRequest(source: HttpTTS, text: string, voice: ReadAloudVoice | null,
    emotion: string): HttpTtsRequest {
    const context = new HttpTtsSpeakContext();
    context.text = text;
    // 上游：speakSpeed = (source.speed ?: 5) + 5；null / 5 都是默认语速。
    const speedSetting: number = source.speed === null ? 5 : source.speed;
    context.speed = speedSetting + 5;
    context.toneId = voice === null ? '' : voice.speakerId;
    context.speakerName = voice === null || voice.speakerId.length === 0
      ? '' : voice.displayName;
    // #380 B 线 binding：上游 RequestObject 的第 2 参 voiceCode 取 Speaker.code
    // （F6/l.smali:941），本端 Speaker 的等价物是 ReadAloudVoice.speakerId。
    // 另两条 binding（speakVolume / params）的上游值来自 Speaker.volume 与 Engine 参数表，
    // 本端朗读链还没有这两个来源，保持 HttpTtsSpeakContext 的类默认并登记在
    // docs/known-deviations.md 的 #380 节。
    context.voiceCode = voice === null ? '' : voice.speakerId;
    const catalog: HttpTtsEmotionDraft[] = HttpTtsEmotionMapper.parseCatalog(
      voice === null ? null : voice.emotionCatalogJson);
    const mapped: HttpTtsEmotionDraft = HttpTtsEmotionMapper.map(emotion, catalog);
    context.emotionName = mapped.emotionName;
    context.emotionTag = mapped.emotionTag;
    return HttpTtsRequestBuilder.build(source, context);
  }

  /** 一句的完整缓存键：源身份 + 句子文本（上游文件名 = md5(引擎 + 语速 + 文本)）。 */
  static sentenceKey(source: HttpTTS, text: string, voice: ReadAloudVoice | null,
    emotion: string): string {
    return HttpTtsAudioSynthesizer.cacheSourceKey(source, voice, emotion) + '|' + text;
  }

  /**
   * 缓存/下载区共用的句子文件名（上游 md5SpeakFileName，逐项照抄：
   * `md5(章节标题) + "_" + md5(sourceKey + "-|-" + speechRate + "-|-" + 文本)`）。
   *
   * 为什么标题必须参与：同一句话在不同章节可能逐字相同（"他点了点头。"），
   * 只按文本命名会让两章共用一个文件——删掉其中一章会把另一章还在用的文件删掉。
   * 为什么语速参与：上游缓存名含朗读语速，改语速后旧文件不再命中（会重合成），
   * 这是「语速变了音频也变了」的显式表达。
   */
  static sentenceFileName(source: HttpTTS, text: string, voice: ReadAloudVoice | null,
    emotion: string, chapterTitle: string, speechRate: number): string {
    const sourceKey: string = HttpTtsAudioSynthesizer.cacheSourceKey(source, voice, emotion);
    return md5Encode16(chapterTitle) + '_' +
      md5Encode16(sourceKey + '-|-' + speechRate.toString() + '-|-' + text);
  }

  /** 缓存键（逐字段照抄上游 httpTtsAudioCacheSourceKey，含版本号防串味）。 */
  static cacheSourceKey(source: HttpTTS, voice: ReadAloudVoice | null, emotion: string): string {
    const speakerId: string = voice === null ? '' : voice.speakerId;
    const catalog: string = voice === null ? '[]' : voice.emotionCatalogJson;
    if (speakerId.length === 0 && emotion.length === 0 &&
      (source.speed === null || source.speed === 5) &&
      HttpTtsEmotionMapper.parseCatalog(catalog).length === 0) {
      return source.url;
    }
    const voicePart: string = voice === null ? 'none' : voice.id + ':' + voice.revision.toString();
    const speedPart: string = source.speed === null ? 'null' : source.speed.toString();
    return 'http:' + voicePart + ':' + source.id.toString() + ':' + speakerId + ':' + emotion + ':' +
      HttpTtsEmotionMapper.VERSION + ':' + catalog + ':' + speedPart + ':' +
      source.lastUpdateTime.toString() + ':' + (source.header === null ? '' : source.header) + ':' +
      (source.jsLib === null ? '' : source.jsLib) + ':' + source.url;
  }

  /** 缓存键太长，文件名用 32 位 FNV-1a 哈希（确定性、可复算）。 */
  static hashKey(key: string): string {
    let hash: number = 0x811c9dc5;
    for (let i = 0; i < key.length; i++) {
      hash = hash ^ key.charCodeAt(i);
      hash = Math.imul(hash, 0x01000193) >>> 0;
    }
    return hash.toString(16).padStart(8, '0');
  }
}
