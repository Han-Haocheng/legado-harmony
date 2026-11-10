import { Book, BookReadConfig } from '../model/Book';
import { BookChapter } from '../model/BookChapter';
import { Logger } from '../common/Logger';
import { ContentHelp } from './ContentHelp';

/**
 * 正文处理管线的统一入口。
 *
 * 对应上游 `help/book/ContentProcessor.kt` 里的段落重排这一步：
 * `if (reSegment && book.getReSegment()) mContent = ContentHelp.reSegment(mContent, chapter.title)`。
 * 上游顺序是「去重复标题 → 段落重排 → 简繁转换 → 替换净化规则」，所以调用方必须在
 * 应用替换规则之前调用 `process`，否则规则可能作用在被重排改写过的文本上（顺序不一致）。
 *
 * 接入点收敛在这里：正文加载方（当前是 ReaderView.loadChapter）在 parser.loadChapterContent 之后
 * 统一走一次，txt/epub 两套解析器不用各写一遍，开关语义也只有这一处实现。
 */
export class ContentPipeline {
  /**
   * 每本书的段落重排开关，读 `Book.config.reSegment`（默认 false）。
   * readConfig 为空表示这本书还没有任何阅读配置，等同于关闭。
   */
  static isReSegmentEnabled(book: Book): boolean {
    const config: BookReadConfig | null = book.readConfig;
    if (config === null || config === undefined) {
      return false;
    }
    return config.reSegment === true;
  }

  /**
   * 按书的开关处理一章正文：开启时重排段落，否则原样返回（同一引用）。
   *
   * 与上游的差异只有一处：上游不捕获 reSegment 异常（整章加载失败），这里失败时记日志并回退原文，
   * 避免单个章节的排版缺陷导致整章不可读。
   */
  static process(book: Book, chapter: BookChapter, content: string): string {
    if (content.length === 0 || !ContentPipeline.isReSegmentEnabled(book)) {
      return content;
    }
    const chapterName: string = chapter === undefined || chapter === null ? '' : chapter.title;
    try {
      return ContentHelp.reSegment(content, chapterName);
    } catch (err) {
      Logger.error('ContentHelp.reSegment failed: ' + (err as Error).message);
      return content;
    }
  }
}
