/**
 * 朗读域接线适配器：把数据层 / 正文管线装成朗读侧端口。
 *
 * 上游对照（UPSTREAM.lock pin 2e2c63c3）：
 *   - HTTP 源查询：model/ReadAloud.kt:87-94 getReadAloudClass 的 appDb.httpTTSDao.get(id)；
 *   - 章节正文：service/readaloud/ReadAloudBookSession.kt 的 ReaderChapterInput（净化 + 语义投影），
 *     本端复用阅读页与书内搜索同一条管线（service/BookContentAdapter.ets 的 createContentProcessor /
 *     filterTitleRules + help/book/SemanticChapterBridge.ets 的 semanticBody），不另写第二份正文处理；
 *   - 进度落盘：service/readaloud/ReadAloudBookSession.kt:213-223 globalExecutor 里的
 *     appDb.bookDao.upReadAloudProgress(bookUrl, durChapterIndex, durChapterPos, durChapterTitle, durChapterTime)。
 *
 * 依赖方向说明（为什么不把实现搬进 di/AppModule.ets）：本文件 import service/BookContentAdapter，
 * 而它 import di/AppModule 取当前阅读设置。这与既有 di → data/repository/BackupRestoreRepository → di
 * 同形：两侧都只在调用期读 AppModule，模块求值期不碰它，故不构成求值环。
 *
 * 为什么端口实现要放在 service/audio 而不是 di：端口（HttpTtsSourceStore / ReadAloudChapterLoader /
 * ReadAloudProgressSink）的定义都在 service/audio 内，这里只做「端口 → 数据层」的适配，装配行仍在
 * 组合根 di/AppModule.ets（AppModule.init 末尾一次）。
 */
import { Book } from '../../data/entities/Book';
import { BookChapter } from '../../data/entities/BookChapter';
import { ReplaceRule } from '../../data/entities/ReplaceRule';
import { HttpTTS } from '../../data/entities/HttpTTS';
import { ReadBookConfig } from '../../help/config/ReadBookConfig';
import { BookContent, ContentProcessor } from '../../help/book/ContentProcessor';
import { SemanticChapterBridge } from '../../help/book/SemanticChapterBridge';
import { Logger } from '../../utils/AppLog';
import { createContentProcessor, filterTitleRules } from '../BookContentAdapter';
import { ReadAloudChapterContent, ReadAloudChapterLoader, ReadAloudProgressSink } from './BaseReadAloudService';
import { HttpTtsSourceStore } from './HttpReadAloudService';

/** HttpTtsSourceStore 的实现。上游 model/ReadAloud.kt:88 appDb.httpTTSDao.get(ttsEngine.toLong())。 */
export class HttpTtsSourceStoreImpl implements HttpTtsSourceStore {
  private readonly lookup: (id: number) => Promise<HttpTTS | null>;

  constructor(lookup: (id: number) => Promise<HttpTTS | null>) {
    this.lookup = lookup;
  }

  findById(id: number): Promise<HttpTTS | null> {
    return this.lookup(id);
  }
}

/** ReadAloudProgressSink 的实现：一次进度写交给数据层（上游 appDb.bookDao.upReadAloudProgress）。 */
export class WriteFunctionProgressSink implements ReadAloudProgressSink {
  private readonly write: (bookUrl: string, chapterIndex: number, chapterPosition: number,
    chapterTitle: string, updatedAt: number) => Promise<void>;

  constructor(write: (bookUrl: string, chapterIndex: number, chapterPosition: number,
    chapterTitle: string, updatedAt: number) => Promise<void>) {
    this.write = write;
  }

  upReadAloudProgress(bookUrl: string, chapterIndex: number, chapterPosition: number,
    chapterTitle: string, updatedAt: number): Promise<void> {
    return this.write(bookUrl, chapterIndex, chapterPosition, chapterTitle, updatedAt);
  }
}

/**
 * 章节正文来源的实现（ReadAloudChapterLoader）。
 *
 * 与阅读页 loadChapter 的关系：同一份管线（parser.loadChapterContent → createContentProcessor →
 * getContent），但只取朗读要的两样东西（展示标题 + 语义正文），不做分页 / 渲染块 / 图片字节；
 * 取不到书/章节/正文时返回 null 并记日志，由 BaseReadAloudService.newReadAloud 显式暂停（不静默假播）。
 */
export function createReadAloudChapterLoader(
  bookOf: (bookUrl: string) => Promise<Book | null>,
  chapterOf: (bookUrl: string, chapterIndex: number) => Promise<BookChapter | null>,
  rawContentOf: (book: Book, chapter: BookChapter) => Promise<string>,
  readConfigOf: () => ReadBookConfig,
  rulesOf: () => Promise<ReplaceRule[]>,
): ReadAloudChapterLoader {
  return async (bookUrl: string, chapterIndex: number): Promise<ReadAloudChapterContent | null> => {
    const book: Book | null = await bookOf(bookUrl);
    if (book === null) {
      Logger.error('ReadAloud: 取正文失败，书不在库 bookUrl=' + bookUrl);
      return null;
    }
    const chapter: BookChapter | null = await chapterOf(bookUrl, chapterIndex);
    if (chapter === null || chapter.isVolume) {
      Logger.error('ReadAloud: 取正文失败，章节不存在或为卷 index=' + chapterIndex);
      return null;
    }
    const raw: string = await rawContentOf(book, chapter);
    const rules: ReplaceRule[] = await rulesOf();
    const readConfig: ReadBookConfig = readConfigOf();
    const processor: ContentProcessor = createContentProcessor(
      book, chapter, rules, readConfig.paragraphIndent, null);
    // includeTitle = false：标题单独放进 ReadAloudChapterContent.title（上游 ReaderChapterInput.displayTitle 的位置）。
    // 「朗读是否念标题」由上游 shouldReadChapterTitle 决定，本端未移植（缺口 #7），这里不把标题拼进正文冒充它。
    const bookContent: BookContent = processor.getContent(raw, false);
    const content = new ReadAloudChapterContent();
    content.index = chapter.index;
    content.title = chapter.getDisplayTitle(filterTitleRules(rules, book),
      book.getUseReplaceRule(true), true, readConfig.chineseConverterType);
    content.semanticContent =
      SemanticChapterBridge.semanticBody(bookContent.contents, readConfig.adaptSpecialStyle);
    return content;
  };
}
