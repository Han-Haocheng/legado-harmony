/**
 * ContentQuality —— 上游 domain/model/ContentQuality.kt（32 行，1 个 enum + 3 个 data class）逐项复刻。
 *
 * 形态差异：enum class（无 payload）-> ArkTS enum，值取名字；data class -> 带只读字段与
 * 默认值构造参数的类；List<String> -> string[]；String? -> string | null。
 */
export class ContentQualityConfig {
  readonly chapterSpec: string;
  readonly keywords: string[];
  readonly skipHeadChars: number;

  constructor(chapterSpec: string, keywords: string[], skipHeadChars: number) {
    this.chapterSpec = chapterSpec;
    this.keywords = keywords;
    this.skipHeadChars = skipHeadChars;
  }
}

export enum ContentQualityStage {
  ChapterCount = 'ChapterCount',
  ContentCleaning = 'ContentCleaning',
  KeywordMatching = 'KeywordMatching',
  Excluding = 'Excluding',
  Completed = 'Completed'
}

export class ContentQualityProgress {
  readonly stage: ContentQualityStage;
  readonly processedBooks: number;
  readonly totalBooks: number;
  readonly currentBookName: string;

  constructor(stage: ContentQualityStage, processedBooks: number, totalBooks: number,
    currentBookName: string = '') {
    this.stage = stage;
    this.processedBooks = processedBooks;
    this.totalBooks = totalBooks;
    this.currentBookName = currentBookName;
  }
}

export class ContentQualityResult {
  readonly bookKey: string;
  readonly sourceName: string;
  readonly sampledChapterCount: number;
  readonly matchedChapterCount: number;
  readonly keywordHits: number;
  readonly excluded: boolean;
  readonly errorMessage: string | null;

  constructor(bookKey: string, sourceName: string, sampledChapterCount: number,
    matchedChapterCount: number, keywordHits: number, excluded: boolean,
    errorMessage: string | null = null) {
    this.bookKey = bookKey;
    this.sourceName = sourceName;
    this.sampledChapterCount = sampledChapterCount;
    this.matchedChapterCount = matchedChapterCount;
    this.keywordHits = keywordHits;
    this.excluded = excluded;
    this.errorMessage = errorMessage;
  }
}
