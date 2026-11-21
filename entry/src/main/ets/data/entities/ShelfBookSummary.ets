/**
 * 书架作品的轻量投影（上游 data/entities/ShelfBookSummary.kt）。
 * 
 * 加入书架查重只需要「是否重名」与「展示已有作品」两件事，不需要正文/简介/变量等重字段，
 * 所以 BookDao.getShelfBookSummaries 只 SELECT 这 10 列，不是 books 整行。
 * 
 * 字段名与上游 data class 一致（camelCase）；本端 books 是 1.0 历史表，读结果集时按
 * 「snake_case 列名 → 字段名」两段找列（book_url / latest_chapter_title 等），见
 * data/BookDaoImpl.ets 的 idxAny。
 */
export class ShelfBookSummary {
  bookUrl: string = '';
  name: string = '';
  author: string = '';
  coverUrl: string | null = null;
  customCoverUrl: string | null = null;
  origin: string = '';
  originName: string = '';
  totalChapterNum: number = 0;
  latestChapterTitle: string | null = null;
  durChapterTime: number = 0;
}
