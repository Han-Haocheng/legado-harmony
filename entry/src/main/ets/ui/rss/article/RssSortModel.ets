/**
 * RSS 分类（sort）页取数逻辑 —— 上游 ui/rss/article/RssSortViewModel.kt（145 行）逐方法对应。
 *
 * 分类来源优先级照抄上游 loadSorts(sortUrl, searchKey)：
 *  1. 搜索模式：源配了 searchUrl → 只有一个「搜索」分类；没配 → 空表；
 *  2. 显式传入 sortUrl：JSON 对象 → 按 key/value 展开多条；否则单条 ("", sortUrl)；
 *  3. 其它情况：源自己的 sortUrls()（普通串切分 / @js: 求值，见 model/rss/RssSourceExtensions.ets）。
 *
 * 另外：切列表样式（articleStyle 0→1→2→3→0）、写阅读记录、清空分类缓存、改重定向策略。
 * 上游 currentArticleStyle/switchLayout 都直接改实体再 updateSources —— 本端同样先改实体再 update。
 */
import { RssArticle } from '../../../data/entities/RssArticle';
import { RssReadRecord } from '../../../data/entities/RssReadRecord';
import { RssSource } from '../../../data/entities/RssSource';
import { RssSourceDao } from '../../../data/dao/RssSourceDao';
import { RssReadRecordDao } from '../../../data/dao/RssReadRecordDao';
import { RssSortUrl, removeSortCache, sortUrls } from '../../../model/rss/RssSourceExtensions';

type JsonObject = Record<string, Object>;

export class RssSortModel {
  private readonly sources: RssSourceDao;
  private readonly records: RssReadRecordDao;

  /** 上游 var url: String?（源地址，用于清空文章等） */
  url: string | null = null;
  /** 上游 var rssSource: RssSource? */
  rssSource: RssSource | null = null;
  /** 上游 titleLiveData：源名（源不存在时用地址兜底，页面显示用） */
  title: string = '';

  constructor(sources: RssSourceDao, records: RssReadRecordDao) {
    this.sources = sources;
    this.records = records;
  }

  /** 上游 initDataSource(sourceUrl)：查源；查不到造一个只有 sourceUrl 的空源 */
  async initDataSource(sourceUrl: string | null): Promise<void> {
    this.url = sourceUrl;
    if (sourceUrl === null || sourceUrl.length === 0) {
      return;
    }
    this.rssSource = await this.sources.getByKey(sourceUrl);
    if (this.rssSource !== null) {
      this.title = this.rssSource.sourceName;
    } else {
      const stub = new RssSource();
      stub.sourceUrl = sourceUrl;
      this.rssSource = stub;
      this.title = sourceUrl;
    }
  }

  /** 上游 loadSorts(sortUrl, searchKey) */
  loadSorts(sortUrl: string | null, searchKey: string | null): RssSortUrl[] {
    const source: RssSource | null = this.rssSource;
    if (searchKey !== null) {
      const searchUrl: string | null = source === null ? null : source.searchUrl;
      if (searchUrl !== null && searchUrl.trim().length > 0) {
        return [new RssSortUrl('搜索', searchUrl)];
      }
      return [];
    }
    if (sortUrl !== null && sortUrl.trim().length > 0) {
      return RssSortModel.parseSortUrl(sortUrl);
    }
    if (source === null) {
      return [];
    }
    return sortUrls(source);
  }

  /** 上游 parseSortUrl：JSON 对象展开，否则单条 */
  static parseSortUrl(sortUrl: string): RssSortUrl[] {
    const trimmed: string = sortUrl.trim();
    if (trimmed.startsWith('{')) {
      try {
        const parsed: JsonObject = JSON.parse(trimmed) as JsonObject;
        const keys: string[] = Object.keys(parsed);
        const list: RssSortUrl[] = [];
        for (let i = 0; i < keys.length; i++) {
          list.push(new RssSortUrl(keys[i], String(parsed[keys[i]])));
        }
        return list;
      } catch (err) {
        // 坏 JSON 与上游 catch 后一致：退回单条
      }
    }
    return [new RssSortUrl('', sortUrl)];
  }

  /** 上游 currentArticleStyle(): rssSource?.articleStyle ?: 0 */
  currentArticleStyle(): number {
    return this.rssSource === null ? 0 : this.rssSource.articleStyle;
  }

  /** 上游 switchLayout()：0→1→2→3→0，并写回源 */
  async switchLayout(): Promise<void> {
    const source: RssSource | null = this.rssSource;
    if (source === null) {
      return;
    }
    if (source.articleStyle < 3) {
      source.articleStyle += 1;
    } else {
      source.articleStyle = 0;
    }
    await this.sources.update(source);
  }

  /** 上游 read(rssArticle)：写一条阅读记录（readTime=now） */
  async read(article: RssArticle): Promise<void> {
    const record = new RssReadRecord();
    record.record = article.link;
    record.title = article.title;
    record.readTime = Date.now();
    await this.records.insertRecord(record);
  }

  /** 上游 clearSortCache()：删掉该源的 JS 分类缓存 */
  clearSortCache(): void {
    const source: RssSource | null = this.rssSource;
    if (source !== null) {
      removeSortCache(source);
    }
  }

  /** 上游 updateRssSourceRedirectPolicy：先写库，成功后才改内存实体 */
  async updateRedirectPolicy(sourceUrl: string, redirectPolicy: string): Promise<void> {
    await this.sources.updateRedirectPolicy(sourceUrl, redirectPolicy);
    if (this.rssSource !== null) {
      this.rssSource.redirectPolicy = redirectPolicy;
    }
  }
}
