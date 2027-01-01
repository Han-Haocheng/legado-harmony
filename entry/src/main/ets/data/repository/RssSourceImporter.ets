import { common } from '@kit.AbilityKit';
import { fileIo } from '@kit.CoreFileKit';
import { RssSource } from '../entities/RssSource';
import { RssSourceDao } from '../dao/RssSourceDao';
import { rssSourceFromJson } from './RssSourceJson';
import { NoStackTraceException } from '../../service/localBook/import/Models';
import { HttpHelper } from '../../help/http/HttpHelper';
import { newCallResponseBody, text, decompressed } from '../../help/http/OkHttpUtils';
import { RequestBuilder } from '../../help/http/Request';
import { UA_NAME } from '../../help/http/HttpClientInterceptors';

/**
 * 上游 data/repository/RssSourceImporter.kt（75 行，pin 2e2c63c3）—— RSS 源导入
 * （JSON 文本 / JSON 数组 / 直链 URL / content:// Uri）。
 *
 * 1:1 口径：read 的分支顺序（JSON 对象 → JSON 数组 → 绝对 URL → Uri → 格式错误）、
 * validate（首元素 sourceUrl 为空抛格式错误）、readUrl（#requestWithoutUA 去尾 + UA 置 "null"、
 * 逐项校验 sourceUrl 键）、save（批量落库）逐条对齐。上游 save 委托
 * SourceHelp.insertRssSource（18+ 分组 toast + insert）；18PlusList.txt 资产本仓未携带
 * （上游 assets），按上游 catch 分支 = 空清单 = 全部 insert（known-deviations 平台替身：
 * 替身可证 = 清单空时放行；失效范围 = 清单非空时 18+ 拦截不生效）；toast 属 UI 副作用
 * （AppWebDav 同口径），后续接线时由 UI 层反馈。
 *
 * 依赖落位（#550 盘点）：
 *  - 判别谓词：上游 StringExtensions.kt:32-67 是前缀/大括号判断，本文件内联同语义（全仓无既有导出，
 *    SourceScopeBindings.isJsonObjectText 是 parse 语义不是前缀语义）；
 *  - GSON.fromJsonObject/fromJsonArray：复用 data/repository/RssSourceJson.ets 唯一解析面
 *    （#550 自 ui/rss/source/RssSourceImport.ets 下移，45 字段缺省回落与 Gson 一致）；
 *  - 直链抓取：OkHttpUtils.newCallResponseBody + HttpHelper.okHttpClient + decompressed，
 *    #requestWithoutUA 习惯与 ui/main/explore/BookSourceImportSheet.fetchSourceText 同款；
 *  - jsonPath.parse(body).read("$")：body 为 JSON 数组文本，等价 JSON.parse 后逐项校验 sourceUrl 键；
 *  - Uri 读取：fileIo.readTextSync（file:// 路径；content:// 鸿蒙无 ContentResolver 读文本等价，
 *    见 known-deviations 平台替身：file:// 可证、content:// 失效时抛错）；
 *  - wrong_format：resources 各语言 string.json:17692 已有，resourceManager 按名取（C 类替身）。
 */
export class RssSourceImporter {
  private readonly context: common.UIAbilityContext;
  private readonly rssSourceDao: RssSourceDao;

  constructor(context: common.UIAbilityContext, rssSourceDao: RssSourceDao) {
    this.context = context;
    this.rssSourceDao = rssSourceDao;
  }

  /** 上游 suspend fun read(input: String): List<RssSource>（when 分支顺序逐条对齐） */
  async read(input: string): Promise<RssSource[]> {
    const text: string = input.trim();
    if (RssSourceImporter.isJsonObject(text)) {
      const json = JSON.parse(text) as Record<string, Object>;
      const urls = json['sourceUrls'];
      if (Array.isArray(urls)) {
        const out: RssSource[] = [];
        for (const url of urls as string[]) {
          const part = await this.readUrl(url as string);
          for (const s of part) {
            out.push(s);
          }
        }
        return out;
      }
      const single = rssSourceFromJson(json);
      return RssSourceImporter.validate([single], this.wrongFormat());
    }
    if (RssSourceImporter.isJsonArray(text)) {
      const raw = JSON.parse(text) as Record<string, Object>[];
      const list: RssSource[] = [];
      for (const item of raw) {
        list.push(rssSourceFromJson(item));
      }
      return RssSourceImporter.validate(list, this.wrongFormat());
    }
    if (RssSourceImporter.isAbsUrl(text)) {
      return this.readUrl(text);
    }
    if (RssSourceImporter.isUri(text)) {
      return this.read(await RssSourceImporter.uriReadText(text));
    }
    throw new NoStackTraceException(this.wrongFormat());
  }

  /** 上游 suspend fun save(sources) = SourceHelp.insertRssSource(*sources)：逐条落库（18+ 拦截见头注） */
  async save(sources: RssSource[]): Promise<void> {
    for (const source of sources) {
      await this.rssSourceDao.insert(source);
    }
  }

  /** 上游 private fun List<RssSource>.validate()：首个元素 sourceUrl 为空即抛格式错误 */
  private static validate(sources: RssSource[], wrongFormat: string): RssSource[] {
    if (sources.length > 0 && sources[0].sourceUrl.length === 0) {
      throw new NoStackTraceException(wrongFormat);
    }
    return sources;
  }

  /**
   * 上游 private suspend fun readUrl(sourceUrl)：GET（#requestWithoutUA 去尾 + UA "null"）→
   * decompressed → JSON 数组 → 逐项无 sourceUrl 键即抛格式错误 → GSON 单对象解析。
   */
  private async readUrl(sourceUrl: string): Promise<RssSource[]> {
    let url: string = sourceUrl;
    let withoutUa: boolean = false;
    if (url.endsWith('#requestWithoutUA')) {
      withoutUa = true;
      url = url.substring(0, url.length - '#requestWithoutUA'.length);
    }
    const body = await newCallResponseBody(HttpHelper.okHttpClient(), 0, (b: RequestBuilder) => {
      b.url(url);
      b.get();
      if (withoutUa) {
        b.addHeader(UA_NAME, 'null');
      }
    });
    const jsonText = text(decompressed(body), null);
    const items = JSON.parse(jsonText) as Record<string, Object>[];
    const out: RssSource[] = [];
    for (const item of items) {
      if (item['sourceUrl'] === undefined) {
        throw new NoStackTraceException(this.wrongFormat());
      }
      out.push(rssSourceFromJson(item));
    }
    return out;
  }

  /** R.string.wrong_format：resourceManager 按名取（资源已入三语 string.json:17692）；失败回落中文字面 */
  private wrongFormat(): string {
    try {
      return this.context.resourceManager.getStringByNameSync('wrong_format');
    } catch (err) {
      return '格式错误';
    }
  }

  // ---- 上游 StringExtensions.kt:32-67 判别谓词的内联等价（前缀/大括号判断，1:1 语义） ----

  /** 上游 String?.isUri()：file://（忽略大小写）或 content scheme */
  private static isUri(text: string): boolean {
    const lower: string = text.toLowerCase();
    return lower.startsWith('file://') || lower.startsWith('content://');
  }

  /** 上游 String?.isAbsUrl()：http:// 或 https://（忽略大小写） */
  private static isAbsUrl(text: string): boolean {
    const lower: string = text.toLowerCase();
    return lower.startsWith('http://') || lower.startsWith('https://');
  }

  /** 上游 String?.isJsonObject()：trim 后 { 开头 } 结尾 */
  private static isJsonObject(text: string): boolean {
    const str: string = text.trim();
    return str.startsWith('{') && str.endsWith('}');
  }

  /** 上游 String?.isJsonArray()：trim 后 [ 开头 ] 结尾 */
  private static isJsonArray(text: string): boolean {
    const str: string = text.trim();
    return str.startsWith('[') && str.endsWith(']');
  }

  /** file:// Uri → 路径 → 读文本（上游 Uri.readText(application) 的 file 分支；content:// 见头注替身边界） */
  private static async uriReadText(uri: string): Promise<string> {
    let path: string = uri.substring('file://'.length);
    path = decodeURIComponent(path);
    return fileIo.readTextSync(path);
  }
}
