import { Book } from '../../data/entities/Book';
import { BookSource } from '../../data/entities/BookSource';
import { SearchBook } from '../../data/entities/SearchBook';
import { ResolvedExploreResult, WebBook } from './WebBook';
import { Debug } from '../Debug';
import { Logger } from '../../utils/AppLog';
import { stackTraceStr } from '../../utils/ThrowableExtensions';

/**
 * 上游 model/webBook/RelatedBooks.kt（86 行）的 1:1 落地。
 *
 * 平台差异（C 类）：
 *  - 上游 definitions.mapIndexed { async { ... } }.awaitAll() 是并发；本端顺序 await（结果顺序一致，只是串行）；
 *  - kotlinx CancellationException 分支不适用（无协程取消）；
 *  - AppLog.put → Logger.error（本端 Logger 无 put 面）；
 *  - GSON.fromJsonArray<Definition> → JSON.parse + 逐字段取值（本端 JSON 口径，见 AnalyzeUrl L181）。
 */
export class Module {
  readonly key: string;
  readonly title: string;
  readonly url: string;
  readonly resolvedUrl: string;
  readonly books: SearchBook[];

  constructor(key: string, title: string, url: string, resolvedUrl: string, books: SearchBook[]) {
    this.key = key;
    this.title = title;
    this.url = url;
    this.resolvedUrl = resolvedUrl;
    this.books = books;
  }
}

/** 上游 explore: suspend (String) -> Pair<String, List<SearchBook>> 的命名投影 */
export class ExploreOutcome {
  readonly url: string;
  readonly books: SearchBook[];

  constructor(url: string, books: SearchBook[]) {
    this.url = url;
    this.books = books;
  }
}

/** 上游 private data class Definition(@SerializedName key/title/url) */
class Definition {
  readonly key: string | null;
  readonly title: string | null;
  readonly url: string | null;

  constructor(key: string | null, title: string | null, url: string | null) {
    this.key = key;
    this.title = title;
    this.url = url;
  }
}

/** 详情页与书源调试共用的关联书籍解析。单个模块失败不影响其他模块。 */
export class RelatedBooks {
  /** 上游 suspend fun load(book, source): List<Module> */
  static async load(book: Book, source: BookSource): Promise<Module[]> {
    const rule = source.ruleBookInfo;
    const modulesJson: string | null = rule === null ? null : rule.relatedBooks;
    return await RelatedBooks.loadWith(book, modulesJson,
      async (url: string): Promise<ExploreOutcome> => {
        const resolved: ResolvedExploreResult = await WebBook.exploreBookWithResolvedUrl(source, url, 1, book);
        return new ExploreOutcome(resolved.url, resolved.books);
      },
      (message: string, error: Error | null): void => {
        // 关联模块是可选内容，不能用 state = -1 提前关闭整个调试会话（上游原注释）。
        Debug.log(source.bookSourceUrl, message + (error === null ? '' : '\n' + stackTraceStr(error)));
        if (error !== null) {
          Logger.error(source.bookSourceName + ': ' + message + ' ' + stackTraceStr(error));
        }
      });
  }

  /** 上游 internal suspend fun load(book, modulesJson, explore, log) */
  static async loadWith(book: Book, modulesJson: string | null,
    explore: (url: string) => Promise<ExploreOutcome>,
    log: (message: string, error: Error | null) => void): Promise<Module[]> {
    if (modulesJson === null || modulesJson.trim().length === 0) {
      return [];
    }
    log('︾开始解析关联书籍 relatedBooks', null);
    let definitions: Definition[];
    try {
      definitions = RelatedBooks.parseDefinitions(modulesJson);
    } catch (error) {
      log('关联书籍 relatedBooks 配置解析失败', error as Error);
      return [];
    }
    const modules: Module[] = [];
    for (let index = 0; index < definitions.length; index++) {
      const def: Definition = definitions[index];
      const label: string = '关联书籍 relatedBooks[' + (index + 1) + '] ' + (def.title === null ? '' : def.title);
      // 仅去掉首尾空白，不能删除 JS 字符串、关键字之间的空格（上游原注释）。
      const url: string | null = def.url === null ? null : def.url.trim();
      if (url === null || url.length === 0) {
        log(label + ': url 为空，跳过', new Error('url 不能为空'));
        continue;
      }
      try {
        log(label + ': 开始请求 ' + url, null);
        const outcome: ExploreOutcome = await explore(url);
        const filtered: SearchBook[] = [];
        for (const candidate of outcome.books) {
          if (candidate.bookUrl !== book.bookUrl) {
            filtered.push(candidate);
          }
        }
        log(label + ': 获取 ' + outcome.books.length + ' 本，过滤当前书籍后 ' + filtered.length + ' 本', null);
        if (filtered.length > 0) {
          const key: string = def.key === null ? (def.title === null ? '' : def.title) : def.key;
          const title: string = def.title === null ? '' : def.title;
          modules.push(new Module(key, title, url, outcome.url, filtered));
        }
      } catch (error) {
        log(label + ': 请求或解析失败', error as Error);
      }
    }
    log('︽关联书籍 relatedBooks 解析完成，显示 ' + modules.length + ' 个模块', null);
    return modules;
  }

  /** 上游 GSON.fromJsonArray<Definition>(modulesJson).getOrElse { 失败即空 } */
  private static parseDefinitions(json: string): Definition[] {
    const raw: Object[] = JSON.parse(json) as Object[];
    const definitions: Definition[] = [];
    for (const item of raw) {
      const record: Record<string, Object> = item as Record<string, Object>;
      definitions.push(new Definition(RelatedBooks.stringOrNull(record, 'key'),
        RelatedBooks.stringOrNull(record, 'title'), RelatedBooks.stringOrNull(record, 'url')));
    }
    return definitions;
  }

  private static stringOrNull(record: Record<string, Object>, field: string): string | null {
    const value: Object | undefined = record[field];
    return value === undefined || value === null ? null : String(value);
  }
}
