/**
 * HomeRecentBookRow — 上游 data/entities/readRecord/HomeRecentBookRow.kt 逐项复刻（9 个字段）。
 * 纯查询投影（首页「最近阅读」行），无 Room 表、无 DAO。
 */
export class HomeRecentBookRow {
  recordName: string = '';
  recordAuthor: string = '';
  bookUrl: string | null = null;
  origin: string | null = null;
  coverUrl: string | null = null;
  customCoverUrl: string | null = null;
  chapterTitle: string | null = null;
  totalChapterNum: number | null = null;
  chapterIndex: number | null = null;
}
