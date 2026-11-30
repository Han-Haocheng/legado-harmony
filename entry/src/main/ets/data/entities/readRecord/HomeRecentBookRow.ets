/**
 * 上游 data/entities/readRecord/HomeRecentBookRow.kt（13 行）的 1:1 落地。
 *
 * 只作为 ReadRecordDao.observeRecentHomeBooks 的投影行（readRecord × books 联查结果），
 * 不入库、无主键；字段可空性照抄上游（recordName/recordAuthor 非空，其余可空）。
 */
export class HomeRecentBookRow {
  readonly recordName: string;
  readonly recordAuthor: string;
  readonly bookUrl: string | null;
  readonly origin: string | null;
  readonly coverUrl: string | null;
  readonly customCoverUrl: string | null;
  readonly chapterTitle: string | null;
  readonly totalChapterNum: number | null;
  readonly chapterIndex: number | null;

  constructor(recordName: string, recordAuthor: string, bookUrl: string | null, origin: string | null,
    coverUrl: string | null, customCoverUrl: string | null, chapterTitle: string | null,
    totalChapterNum: number | null, chapterIndex: number | null) {
    this.recordName = recordName;
    this.recordAuthor = recordAuthor;
    this.bookUrl = bookUrl;
    this.origin = origin;
    this.coverUrl = coverUrl;
    this.customCoverUrl = customCoverUrl;
    this.chapterTitle = chapterTitle;
    this.totalChapterNum = totalChapterNum;
    this.chapterIndex = chapterIndex;
  }
}
