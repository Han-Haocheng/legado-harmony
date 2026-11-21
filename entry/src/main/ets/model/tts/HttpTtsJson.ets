import { HttpTTS } from '../../data/entities/HttpTTS';
import { Logger } from '../../utils/AppLog';

/**
 * HttpTTS 实体的 JSON 编解码（上游 data/entities/HttpTTS.kt 的 companion 部分）。
 *
 * 为什么单独一份：data/entities/HttpTTS.ets 目前只有字段（目录已属数据层），
 * fromJsonDoc / fromJson / fromJsonArray 与 getTag / getKey 是 TTS 导入导出用的行为，
 * 本文件按上游逐行实现，不修改数据层实体文件（避免跨文件域）。
 *
 * 与上游的差异只有一处：上游用 Jayway JsonPath（readString/readInt/readBool 是自定义扩展，
 * 支持把数字/字符串互相宽容转换）；这里用 JSON.parse + 逐字段判型，转换规则保持一致：
 *  - id / lastUpdateTime 缺失或非数字 -> 当前时间；
 *  - name / url 必填，缺失时抛错（上游 `!!`）；
 *  - loginUi 是数组时序列化成 JSON 字符串（上游 GSON.toJson(loginUi)）；
 *  - synthesisThreadCount 收敛到 1..8（MAX_SYNTHESIS_THREAD_COUNT）。
 */
export class HttpTtsJson {
  /** 上游 HttpTTS.MAX_SYNTHESIS_THREAD_COUNT。 */
  static readonly MAX_SYNTHESIS_THREAD_COUNT: number = 8;

  /** 上游 getTag() = name。 */
  static tagOf(source: HttpTTS): string {
    return source.name;
  }

  /** 上游 getKey() = 'httpTts:' + id。 */
  static keyOf(source: HttpTTS): string {
    return 'httpTts:' + source.id;
  }

  /** 上游 fromJsonDoc：从已解析对象构造；失败抛错由调用方 runCatching。 */
  static fromJsonObject(raw: Record<string, Object>): HttpTTS {
    const source = new HttpTTS();
    const name: Object | undefined = raw['name'];
    const url: Object | undefined = raw['url'];
    if (typeof name !== 'string') {
      throw new Error('HttpTTS: 缺少 name');
    }
    if (typeof url !== 'string') {
      throw new Error('HttpTTS: 缺少 url');
    }
    const id: Object | undefined = raw['id'];
    source.id = typeof id === 'number' ? id as number : Date.now();
    source.name = name as string;
    source.url = url as string;
    source.contentType = HttpTtsJson.textOrNull(raw['contentType']);
    source.concurrentRate = HttpTtsJson.textOrNull(raw['concurrentRate']);
    source.loginUrl = HttpTtsJson.textOrNull(raw['loginUrl']);
    const loginUi: Object | undefined = raw['loginUi'];
    if (Array.isArray(loginUi)) {
      source.loginUi = JSON.stringify(loginUi);
    } else {
      source.loginUi = HttpTtsJson.textOrNull(loginUi);
    }
    source.header = HttpTtsJson.textOrNull(raw['header']);
    source.jsLib = HttpTtsJson.textOrNull(raw['jsLib']);
    source.enabledCookieJar = HttpTtsJson.boolOrNull(raw['enabledCookieJar']);
    source.loginCheckJs = HttpTtsJson.textOrNull(raw['loginCheckJs']);
    source.speed = HttpTtsJson.intOrNull(raw['speed']);
    const threads: number | null = HttpTtsJson.intOrNull(raw['synthesisThreadCount']);
    source.synthesisThreadCount = threads === null ? 1
      : Math.min(Math.max(threads, 1), HttpTtsJson.MAX_SYNTHESIS_THREAD_COUNT);
    const lastUpdateTime: Object | undefined = raw['lastUpdateTime'];
    source.lastUpdateTime = typeof lastUpdateTime === 'number'
      ? lastUpdateTime as number : Date.now();
    return source;
  }

  /** 上游 fromJson(json: String)：单条。失败返回 null 并记日志（上游是 Result）。 */
  static fromJson(json: string): HttpTTS | null {
    try {
      return HttpTtsJson.fromJsonObject(JSON.parse(json) as Record<string, Object>);
    } catch (e) {
      Logger.error('HttpTtsJson.fromJson 失败: ' + (e as Error).message);
      return null;
    }
  }
  /**
   * 上游 fromJsonArray(jsonArray)；单条失败即整体失败，这一点照抄。
   *
   * 上游 JsonPath 的 '$' 也接受单个对象（不是数组），这里区分处理：
   * 是数组就逐条解析，不是数组就按单条解析后包成一项。
   */
  static fromJsonArray(jsonArray: string): HttpTTS[] | null {
    try {
      const parsed = JSON.parse(jsonArray) as Object;
      const result: HttpTTS[] = [];
      if (Array.isArray(parsed)) {
        for (const item of parsed as Object[]) {
          result.push(HttpTtsJson.fromJsonObject(item as Record<string, Object>));
        }
        return result;
      }
      result.push(HttpTtsJson.fromJsonObject(parsed as Record<string, Object>));
      return result;
    } catch (e) {
      Logger.error('HttpTtsJson.fromJsonArray 失败: ' + (e as Error).message);
      return null;
    }
  }

  /** 导出成 JSON 对象（键名与上游 Gson 字段名一致；null 折成 undefined 不落键）。 */
  static toJsonObject(source: HttpTTS): Record<string, Object> {
    const json: Record<string, Object> = {};
    json['id'] = source.id;
    json['name'] = source.name;
    json['url'] = source.url;
    HttpTtsJson.putOptional(json, 'contentType', source.contentType);
    HttpTtsJson.putOptional(json, 'concurrentRate', source.concurrentRate);
    HttpTtsJson.putOptional(json, 'loginUrl', source.loginUrl);
    HttpTtsJson.putOptional(json, 'loginUi', source.loginUi);
    HttpTtsJson.putOptional(json, 'header', source.header);
    HttpTtsJson.putOptional(json, 'jsLib', source.jsLib);
    if (source.enabledCookieJar !== null) {
      json['enabledCookieJar'] = source.enabledCookieJar;
    }
    HttpTtsJson.putOptional(json, 'loginCheckJs', source.loginCheckJs);
    if (source.speed !== null) {
      json['speed'] = source.speed;
    }
    json['synthesisThreadCount'] = source.synthesisThreadCount;
    json['lastUpdateTime'] = source.lastUpdateTime;
    return json;
  }

  static toJson(source: HttpTTS): string {
    return JSON.stringify(HttpTtsJson.toJsonObject(source));
  }

  static toJsonArray(sources: HttpTTS[]): string {
    const list: Record<string, Object>[] = [];
    for (const source of sources) {
      list.push(HttpTtsJson.toJsonObject(source));
    }
    return JSON.stringify(list);
  }

  private static putOptional(json: Record<string, Object>, key: string,
    value: string | null): void {
    if (value !== null) {
      json[key] = value;
    }
  }

  private static textOrNull(value: Object | undefined): string | null {
    if (value === undefined || value === null) {
      return null;
    }
    return value.toString();
  }

  private static boolOrNull(value: Object | undefined): boolean | null {
    if (value === undefined || value === null) {
      return null;
    }
    if (typeof value === 'boolean') {
      return value as boolean;
    }
    if (typeof value === 'number') {
      return (value as number) !== 0;
    }
    if (typeof value === 'string') {
      const text: string = (value as string).toLowerCase();
      return text === 'true' || text === '1';
    }
    return null;
  }

  private static intOrNull(value: Object | undefined): number | null {
    if (value === undefined || value === null) {
      return null;
    }
    if (typeof value === 'number') {
      return Math.trunc(value as number);
    }
    if (typeof value === 'string') {
      const parsed: number = Number.parseInt(value as string);
      return Number.isNaN(parsed) ? null : parsed;
    }
    return null;
  }
}