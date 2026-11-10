import { Book } from '../model/Book';
import { BookChapter } from '../model/BookChapter';
import { ReplaceRule } from '../model/ReplaceRule';
import { AppServices } from './AppServices';
import { ContentProcessor } from './ContentProcessor';
import { createContentProcessor } from './BookContentAdapter';
import { Logger } from '../common/Logger';

/** 单条搜索结果 */
export class SearchResult {
  chapterIndex: number = 0;
  chapterTitle: string = '';
  /** 命中位置前后截取的上下文 */
  snippet: string = '';
  /** 命中词在正文中的字符下标 */
  position: number = 0;
}

/** 结果条数上限，防止一本书里搜到几千条 */
const RESULT_LIMIT: number = 80;
/** 上下文前后各取多少字 */
const SNIPPET_PAD: number = 24;

/**
 * 书内搜索。本地书逐章读正文后做 indexOf，命中即截上下文。
 *
 * 不做全文索引：本地书章节是懒加载的，先扫全量会拖慢首屏；
 * 这里顺序扫描并在结果达到上限时提前结束。
 */
export class BookSearchService {
  static async search(book: Book, chapters: BookChapter[], keyword: string): Promise<SearchResult[]> {
    const key: string = keyword.trim();
    if (key.length === 0) {
      return [];
    }
    const parser = AppServices.parserOf(book);
    // 规则只读一次：管线按数组顺序逐条应用（queryAll 已按 sortOrder 升序），搜索期间规则不变
    const rules: ReplaceRule[] = await AppServices.replaceRules.queryAll();
    const results: SearchResult[] = [];
    for (let i = 0; i < chapters.length; i++) {
      if (results.length >= RESULT_LIMIT) {
        break;
      }
      const chapter: BookChapter = chapters[i];
      let content: string = '';
      try {
        // 与阅读页同一条 ContentProcessor 管线（同一份规则、同一套开关），
        // 否则搜索片段会带着阅读页已经去掉的标题/未净化的原文，与正文对不上。
        const raw: string = await parser.loadChapterContent(book, chapter);
        const processor: ContentProcessor = createContentProcessor(book, chapter, rules);
        // 与阅读页一致：章节标题由页面单独渲染，正文不含标题行
        content = processor.getContent(raw, false).contents.join('\n');
      } catch (err) {
        Logger.warn('search loadChapter failed at ' + i.toString() + ': ' + (err as Error).message);
        continue;
      }
      let from: number = 0;
      while (results.length < RESULT_LIMIT) {
        const hit: number = content.indexOf(key, from);
        if (hit < 0) {
          break;
        }
        const item = new SearchResult();
        item.chapterIndex = i;
        item.chapterTitle = chapter.title;
        item.position = hit;
        const start: number = Math.max(hit - SNIPPET_PAD, 0);
        const end: number = Math.min(hit + key.length + SNIPPET_PAD, content.length);
        item.snippet = content.substring(start, end).replace(/\s+/g, ' ');
        results.push(item);
        from = hit + key.length;
      }
    }
    return results;
  }
}
