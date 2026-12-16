// Kotlin 源: app/src/main/java/io/legado/app/ui/book/searchContent/SearchResult.kt（数据部分）
//
// Kotlin data class → 只读字段 + 手写 withProgress（等价于 copy(progressPercent = ...)）。
// Compose 的 getTitleAnnotatedString / getContentAnnotatedString 是 UI 渲染边界，未翻译。
//
// 落点（2026-12-16 前后端解耦第一步）：原定义在 ui/book/searchContent/SearchResult.ets，
// 但数据层 SearchContentRepository 与服务层 BookSearchService 都引用它，形成反向依赖；
// 本类型只是纯数据形状（无 ArkUI 依赖），按三层判据迁到 domain/model，成为唯一真源。

export class SearchResult {
  readonly bookUrl: string;
  /** 本章内的第几条命中，阅读页定位用它做"出现序号"回退锚点。 */
  readonly resultCountWithinChapter: number;
  readonly resultText: string;
  readonly chapterTitle: string;
  readonly query: string;
  readonly chapterIndex: number;
  readonly queryIndexInResult: number;
  readonly queryIndexInChapter: number;
  readonly matchLength: number;
  readonly isRegex: boolean;
  readonly progressPercent: number;

  constructor(
    bookUrl: string = "",
    resultCountWithinChapter: number = 0,
    resultText: string = "",
    chapterTitle: string = "",
    query: string = "",
    chapterIndex: number = 0,
    queryIndexInResult: number = 0,
    queryIndexInChapter: number = 0,
    matchLength: number = -1,
    isRegex: boolean = false,
    progressPercent: number = 0,
  ) {
    this.bookUrl = bookUrl;
    this.resultCountWithinChapter = resultCountWithinChapter;
    this.resultText = resultText;
    this.chapterTitle = chapterTitle;
    this.query = query;
    this.chapterIndex = chapterIndex;
    this.queryIndexInResult = queryIndexInResult;
    this.queryIndexInChapter = queryIndexInChapter;
    // Kotlin 默认值 matchLength = query.length
    this.matchLength = matchLength < 0 ? query.length : matchLength;
    this.isRegex = isRegex;
    this.progressPercent = progressPercent;
  }

  /** 等价于 Kotlin `copy(progressPercent = value)` */
  withProgress(value: number): SearchResult {
    return new SearchResult(
      this.bookUrl,
      this.resultCountWithinChapter,
      this.resultText,
      this.chapterTitle,
      this.query,
      this.chapterIndex,
      this.queryIndexInResult,
      this.queryIndexInChapter,
      this.matchLength,
      this.isRegex,
      value,
    );
  }
}
