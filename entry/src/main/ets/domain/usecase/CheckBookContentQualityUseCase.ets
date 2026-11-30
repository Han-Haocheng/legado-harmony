import { BookChapter } from '../../data/entities/BookChapter';
import { SearchBook } from '../../data/entities/SearchBook';
import { GetChapterContentUseCase, TocBundle } from './GetChapterContentUseCase';

/**
 * 检测配置 —— 上游 domain/model/ContentQuality.kt 的 ContentQualityConfig。
 * 上游是 data class；本端实体类化（字段名、默认值一致）。
 */
export class ContentQualityConfig {
  /** 章节区间描述，如 "1,3,5-8 至 10"（parseChapterIndices 的输入） */
  chapterSpec: string;
  /** 命中关键词表（大小写不敏感计数） */
  keywords: string[];
  /** 正文清洗后跳过开头字符数 */
  skipHeadChars: number;

  constructor(chapterSpec: string, keywords: string[], skipHeadChars: number) {
    this.chapterSpec = chapterSpec;
    this.keywords = keywords;
    this.skipHeadChars = skipHeadChars;
  }
}

/** 进度阶段 —— 上游 ContentQualityStage（enum class，5 个枚举值，顺序与上游一致） */
export enum ContentQualityStage {
  ChapterCount = 'ChapterCount',
  ContentCleaning = 'ContentCleaning',
  KeywordMatching = 'KeywordMatching',
  Excluding = 'Excluding',
  Completed = 'Completed',
}

/** 进度事件 —— 上游 ContentQualityProgress（currentBookName 默认 ""） */
export class ContentQualityProgress {
  stage: ContentQualityStage;
  processedBooks: number;
  totalBooks: number;
  currentBookName: string;

  constructor(stage: ContentQualityStage, processedBooks: number, totalBooks: number, currentBookName: string = '') {
    this.stage = stage;
    this.processedBooks = processedBooks;
    this.totalBooks = totalBooks;
    this.currentBookName = currentBookName;
  }
}

/** 单本检测结果 —— 上游 ContentQualityResult（errorMessage 默认 null） */
export class ContentQualityResult {
  bookKey: string;
  sourceName: string;
  sampledChapterCount: number;
  matchedChapterCount: number;
  keywordHits: number;
  excluded: boolean;
  errorMessage: string | null;

  constructor(bookKey: string, sourceName: string, sampledChapterCount: number, matchedChapterCount: number,
    keywordHits: number, excluded: boolean, errorMessage: string | null = null) {
    this.bookKey = bookKey;
    this.sourceName = sourceName;
    this.sampledChapterCount = sampledChapterCount;
    this.matchedChapterCount = matchedChapterCount;
    this.keywordHits = keywordHits;
    this.excluded = excluded;
    this.errorMessage = errorMessage;
  }
}

/** 进度回调 —— 上游 `suspend (ContentQualityProgress) -> Unit`；本端返回 Promise 并由调用方 await（顺序即语义） */
export type ContentQualityProgressSink = (progress: ContentQualityProgress) => Promise<void>;

/**
 * 内容质量抽样检测用例 —— 上游 domain/usecase/CheckBookContentQualityUseCase.kt（188 行）的接入版。
 *
 * 转写口径：分支与调用顺序逐字对齐上游（execute / checkBook 的步骤、4 个 onProgress 点位、
 * 「章节数不足」「没有可检测的章节」两条提前返回、单章失败只跳过、整本失败不算排除）。
 * 与上游的形状差异（平台边界）：
 *   1) suspend → async/Promise；`suspend lambda` 进度回调 → 返回 Promise 的普通函数，调用点 await。
 *   2) `coroutineContext.ensureActive()` 无对应物：本端没有取消令牌，取消由调用方在循环外承担
 *      （上游该调用只影响「取消是否及时」，不影响结果值）。
 *   3) `runCatching { … }.getOrElse { … }` → try/catch（捕获范围与顺序一致；
 *      单章失败用内层 try/catch 得到 null，与上游 `runCatching{}.getOrNull() ?: return@forEachIndexed` 等价）。
 *   4) 伴生对象方法 parseChapterIndices / cleanContent / countOccurrences → 本类 static 方法（ArkTS 无伴生对象）。
 *   5) 上游 SearchBook.qualityKey() 扩展 → 本类私有 static qualityKey（取值仍是 "$origin:$bookUrl"）。
 */
export class CheckBookContentQualityUseCase {
  private readonly chapterContentUseCase: GetChapterContentUseCase;

  constructor(chapterContentUseCase: GetChapterContentUseCase) {
    this.chapterContentUseCase = chapterContentUseCase;
  }

  /** 上游 execute(books, config, onProgress): List<ContentQualityResult> */
  async execute(books: SearchBook[], config: ContentQualityConfig,
    onProgress: ContentQualityProgressSink): Promise<ContentQualityResult[]> {
    const results: ContentQualityResult[] = [];
    for (let index: number = 0; index < books.length; index++) {
      const book: SearchBook = books[index];
      await onProgress(new ContentQualityProgress(ContentQualityStage.ChapterCount, index, books.length, book.name));
      results.push(await this.checkBook(book, config, index, books.length, onProgress));
    }
    await onProgress(new ContentQualityProgress(ContentQualityStage.Completed, books.length, books.length));
    return results;
  }

  /** 上游 checkBook(book, config, processedBooks, totalBooks, onProgress): ContentQualityResult */
  private async checkBook(book: SearchBook, config: ContentQualityConfig, processedBooks: number,
    totalBooks: number, onProgress: ContentQualityProgressSink): Promise<ContentQualityResult> {
    const bookKey: string = CheckBookContentQualityUseCase.qualityKey(book);
    const sourceName: string = book.originName.trim().length > 0 ? book.originName : book.origin;
    try {
      const bundle: TocBundle = await this.chapterContentUseCase.getToc(book.toBook());
      const toc: BookChapter[] = bundle.toc;
      // 上游：Regex("\d+").findAll(config.chapterSpec) 取最大数字，与目录长度比较
      const requestedMaximum: number = CheckBookContentQualityUseCase.maxRequestedChapter(config.chapterSpec);
      if (requestedMaximum > 0 && requestedMaximum > toc.length) {
        return new ContentQualityResult(bookKey, sourceName, 0, 0, 0, true, '章节数不足');
      }
      const chapterIndices: number[] = CheckBookContentQualityUseCase.parseChapterIndices(config.chapterSpec, toc.length);
      if (chapterIndices.length === 0) {
        return new ContentQualityResult(bookKey, sourceName, 0, 0, 0, true, '没有可检测的章节');
      }

      let sampledChapterCount: number = 0;
      let matchedChapterCount: number = 0;
      let keywordHits: number = 0;
      for (let i: number = 0; i < chapterIndices.length; i++) {
        const chapterIndex: number = chapterIndices[i];
        await onProgress(new ContentQualityProgress(ContentQualityStage.ContentCleaning, processedBooks, totalBooks, book.name));
        // 上游 toc.getOrNull(chapterIndex - 1)（1 基序号）与 toc.getOrNull(chapterIndex)?.url 作下一章
        if (chapterIndex - 1 >= toc.length) {
          continue;
        }
        const chapter: BookChapter = toc[chapterIndex - 1];
        const nextChapterUrl: string | null = chapterIndex < toc.length ? toc[chapterIndex].url : null;
        let content: string | null = null;
        try {
          content = await this.chapterContentUseCase.getContent(book.toBook(), chapter, nextChapterUrl);
        } catch (chapterError) {
          // 单章获取失败（网络抖动等瞬时错误）只跳过该章，不把整个书源判为排除
          content = null;
        }
        if (content === null) {
          continue;
        }
        sampledChapterCount += 1;
        const cleaned: string = CheckBookContentQualityUseCase.cleanContent(content, config.skipHeadChars);
        await onProgress(new ContentQualityProgress(ContentQualityStage.KeywordMatching, processedBooks, totalBooks, book.name));
        let chapterHits: number = 0;
        for (let k: number = 0; k < config.keywords.length; k++) {
          chapterHits += CheckBookContentQualityUseCase.countOccurrences(cleaned, config.keywords[k]);
        }
        keywordHits += chapterHits;
        if (chapterHits > 0) {
          matchedChapterCount += 1;
        }
      }

      const excluded: boolean = sampledChapterCount > 0 && keywordHits === 0;
      await onProgress(new ContentQualityProgress(ContentQualityStage.Excluding, processedBooks, totalBooks, book.name));
      return new ContentQualityResult(bookKey, sourceName, sampledChapterCount, matchedChapterCount, keywordHits, excluded);
    } catch (error) {
      // 整本检测失败（如目录拉取异常）：不算「排除」，只记录原因，避免瞬时错误误杀书源
      const failure: Error = error as Error;
      const localized: string = failure.message === undefined || failure.message === null ? '' : failure.message;
      const trimmed: string = localized.trim();
      const reason: string = trimmed.length > 0 ? trimmed : failure.name;
      return new ContentQualityResult(bookKey, sourceName, 0, 0, 0, false, reason);
    }
  }

  /**
   * 上游 companion parseChapterIndices(spec, totalChapterCount)：
   * 抓 "数字" 或 "数字[-~至到]数字"，展开区间，过滤到 1..totalChapterCount，去重（保序）。
   */
  static parseChapterIndices(spec: string, totalChapterCount: number): number[] {
    if (totalChapterCount <= 0) {
      return [];
    }
    const pattern: RegExp = new RegExp('\\d+(?:\\s*[-~至到]\\s*\\d+)?', 'g');
    const separator: RegExp = new RegExp('\\s*[-~至到]\\s*');
    const collected: number[] = [];
    let match: RegExpExecArray | null = pattern.exec(spec);
    while (match !== null) {
      const parts: string[] = match[0].split(separator);
      const start: number = Number.parseInt(parts[0], 10);
      if (!Number.isNaN(start)) {
        const endParsed: number = parts.length > 1 ? Number.parseInt(parts[1], 10) : Number.NaN;
        const end: number = Number.isNaN(endParsed) ? start : endParsed;
        const low: number = Math.min(start, end);
        const high: number = Math.max(start, end);
        for (let value: number = low; value <= high; value++) {
          collected.push(value);
        }
      }
      match = pattern.exec(spec);
    }
    const seen: Set<number> = new Set<number>();
    const out: number[] = [];
    for (let i: number = 0; i < collected.length; i++) {
      const value: number = collected[i];
      if (value >= 1 && value <= totalChapterCount && !seen.has(value)) {
        seen.add(value);
        out.push(value);
      }
    }
    return out;
  }

  /** 上游 cleanContent(content, skipHeadChars)：去标签 → 压缩空白 → trim → 丢前 N 字符 */
  static cleanContent(content: string, skipHeadChars: number): string {
    const stripped: string = content.replace(new RegExp('<[^>]*>', 'g'), ' ').replace(new RegExp('\\s+', 'g'), ' ').trim();
    return stripped.slice(Math.max(0, skipHeadChars));
  }

  /** 上游 countOccurrences(content, keyword)：大小写不敏感、允许重叠推进（步长 = max(1, keyword.length)） */
  static countOccurrences(content: string, keyword: string): number {
    if (keyword.trim().length === 0) {
      return 0;
    }
    const haystack: string = content.toLowerCase();
    const needle: string = keyword.toLowerCase();
    const step: number = Math.max(1, keyword.length);
    let count: number = 0;
    let start: number = 0;
    while (start < content.length) {
      const index: number = haystack.indexOf(needle, start);
      if (index < 0) {
        break;
      }
      count += 1;
      start = index + step;
    }
    return count;
  }

  /** 上游 companion 里 Regex("\\d+") 取最大值；没有数字时返回 0（上游是 null，调用点判 null） */
  private static maxRequestedChapter(chapterSpec: string): number {
    const pattern: RegExp = new RegExp('\\d+', 'g');
    let maximum: number = 0;
    let match: RegExpExecArray | null = pattern.exec(chapterSpec);
    while (match !== null) {
      const parsed: number = Number.parseInt(match[0], 10);
      if (!Number.isNaN(parsed) && parsed > maximum) {
        maximum = parsed;
      }
      match = pattern.exec(chapterSpec);
    }
    return maximum;
  }

  /** 上游 `private fun SearchBook.qualityKey(): String = "$origin:$bookUrl"` */
  private static qualityKey(book: SearchBook): string {
    return book.origin + ':' + book.bookUrl;
  }
}
