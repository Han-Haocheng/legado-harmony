/**
 * BookshelfConflict —— 上游 domain/model/BookshelfConflict.kt（37 行，2 个类型）逐项复刻。
 *
 * 形态差异：@Stable data class -> class（字段顺序与默认值对齐上游）；
 * ImmutableList<ConflictBookSummary> -> ConflictBookSummary[]；
 * String? -> string | null；Int -> number；displayCover 计算属性 -> 同名 getter。
 * 冲突卡片只为展示与判定携带最小字段，不持有完整 Book 实体（上游注释原义）。
 */
export class ConflictBookSummary {
  bookUrl: string;
  name: string;
  author: string;
  coverUrl: string | null;
  customCoverUrl: string | null;
  origin: string;
  sourceName: string;
  totalChapterNum: number;
  latestChapterTitle: string | null;

  constructor(bookUrl: string, name: string, author: string, coverUrl: string | null,
    customCoverUrl: string | null, origin: string, sourceName: string,
    totalChapterNum: number = 0, latestChapterTitle: string | null = null) {
    this.bookUrl = bookUrl;
    this.name = name;
    this.author = author;
    this.coverUrl = coverUrl;
    this.customCoverUrl = customCoverUrl;
    this.origin = origin;
    this.sourceName = sourceName;
    this.totalChapterNum = totalChapterNum;
    this.latestChapterTitle = latestChapterTitle;
  }

  /** 上游 `val displayCover: String? get() = customCoverUrl?.takeIf { it.isNotBlank() } ?: coverUrl?.takeIf { it.isNotBlank() }` */
  get displayCover(): string | null {
    const custom: string | null = ConflictBookSummary.nonBlankOrNull(this.customCoverUrl);
    return custom !== null ? custom : ConflictBookSummary.nonBlankOrNull(this.coverUrl);
  }

  private static nonBlankOrNull(value: string | null): string | null {
    return (value !== null && value.trim().length > 0) ? value : null;
  }
}

/** 加入书架时发现的疑似重复：incoming 是正在加入、尚未入架的作品；candidates 是书架中疑似同一作品的已有作品。 */
export class BookshelfConflict {
  incoming: ConflictBookSummary;
  candidates: ConflictBookSummary[];

  constructor(incoming: ConflictBookSummary, candidates: ConflictBookSummary[]) {
    this.incoming = incoming;
    this.candidates = candidates;
  }
}
