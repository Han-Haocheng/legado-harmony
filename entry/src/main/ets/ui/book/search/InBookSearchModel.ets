/**
 * 书内搜索模型：上游 `ui/book/read/ReadBookViewModel` 的搜索部分 +
 * `ui/book/searchContent/`（SearchContentRepository / SearchResult.kt）在本端的适配层之上。
 *
 * 真正的匹配/上下文切片/净化已在 service/BookSearchService.ets 里由 SearchContentRepository
 * （.refs/search-case 28 场景 100% 保真）承担；本类只负责：
 *  - 只把**可读章节**交给搜索（卷没有正文，命中一定打不开，这条与 ReaderView 现有实现一致）；
 *  - 关键词不 trim：上游空 pattern 会死循环，这里只在空串时直接返回空结果；
 *  - 结果上限哨兵（BookSearchService 内部 80 条）被命中时不冒泡到 UI，只标记 hitLimitReached；
 *  - 一次搜索的 token：切换书/重搜时丢弃过期结果。
 */
import { Book } from '../../../data/entities/Book';
import { BookChapter } from '../../../data/entities/BookChapter';
import { Logger } from '../../../utils/AppLog';
import { BookSearchService, SearchHit } from '../../../service/BookSearchService';

/** 结果上限：与 service/BookSearchService.ets 的 RESULT_LIMIT 保持一致（80） */
const RESULT_LIMIT: number = 80;

export class InBookSearchModel {
  keyword: string = '';
  committedKeyword: string = '';
  hits: SearchHit[] = [];
  searching: boolean = false;
  hitLimitReached: boolean = false;
  errorMessage: string = '';
  private readonly book: Book;
  private chapters: BookChapter[];
  private token: number = 0;

  constructor(book: Book, chapters: BookChapter[]) {
    this.book = book;
    this.chapters = chapters;
  }

  updateChapters(chapters: BookChapter[]): void {
    this.chapters = chapters;
  }

  /** 只保留可读章节（卷没有正文） */
  private readableChapters(): BookChapter[] {
    const out: BookChapter[] = [];
    for (const chapter of this.chapters) {
      if (!chapter.isVolume) {
        out.push(chapter);
      }
    }
    return out;
  }

  /**
   * 执行搜索。返回 true 表示这次搜索有效（未被更新的一次搜索作废）；
   * 结果直接写进 hits，UI 通过回调重渲染。
   */
  async search(): Promise<boolean> {
    const key: string = this.keyword;
    if (key.length === 0) {
      this.hits = [];
      this.committedKeyword = '';
      this.hitLimitReached = false;
      this.errorMessage = '';
      return true;
    }
    this.token = this.token + 1;
    const token: number = this.token;
    this.searching = true;
    this.errorMessage = '';
    try {
      const hits: SearchHit[] = await BookSearchService.search(this.book, this.readableChapters(), key);
      if (token !== this.token) {
        return false;
      }
      this.hits = hits;
      this.committedKeyword = key;
      this.hitLimitReached = hits.length >= RESULT_LIMIT;
      return true;
    } catch (err) {
      if (token !== this.token) {
        return false;
      }
      const message: string = err instanceof Error ? (err as Error).message : String(err);
      // 上限哨兵是正常的提前结束，不是错误
      if (err instanceof Error && (err as Error).name === 'SearchResultLimitReached') {
        this.hitLimitReached = true;
        return true;
      }
      this.hits = [];
      this.errorMessage = message.length > 0 ? message : '搜索失败';
      Logger.warn('in-book search failed: ' + message);
      return true;
    } finally {
      if (token === this.token) {
        this.searching = false;
      }
    }
  }

  /** 作废正在跑的搜索（关闭面板/换书时调用） */
  cancel(): void {
    this.token = this.token + 1;
    this.searching = false;
  }
}
