/**
 * 上游 domain/usecase/VerifyBookmarkTargetUseCase.kt（52 行）的 1:1 落地：书签/笔记跳转前的定位校验结果与校验规则。
 *
 * 形态差异（ArkTS 无 sealed interface / data object）：按 ReadStyleMutation / AiStreamEvent 既有口径改为
 * 抽象基类 + 子类（类名 = 外层 + 变体名），kind 保留上游变体名，判型用 instanceof。
 */
export abstract class BookmarkTargetVerdict {
  readonly kind: string;

  constructor(kind: string) {
    this.kind = kind;
  }
}

/** 一切正常，直接跳。 */
export class BookmarkTargetVerdictMatch extends BookmarkTargetVerdict {
  constructor() {
    super('Match');
  }
}

/** Source identity is stable but current semantic text no longer validates the anchor. */
export class BookmarkTargetVerdictContentMismatch extends BookmarkTargetVerdict {
  constructor() {
    super('ContentMismatch');
  }
}

/** 创建于其他书源（源指纹 != 当前源），章节定位很可能偏移。 */
export class BookmarkTargetVerdictSourceChanged extends BookmarkTargetVerdict {
  readonly storedBookUrl: string;

  constructor(storedBookUrl: string) {
    super('SourceChanged');
    this.storedBookUrl = storedBookUrl;
  }
}

/** 目标章节标题与存储的不符（同源目录重排，或换源后章节错位）。 */
export class BookmarkTargetVerdictTitleMismatch extends BookmarkTargetVerdict {
  constructor() {
    super('TitleMismatch');
  }
}

/**
 * 跳转前校验书签/笔记的目标是否仍可靠。
 *
 * 换源后 `bookUrl` 会变、目录会重排，书签/笔记的 `chapterIndex`/`chapterPos` 是创建时
 * 源里的坐标，可能偏移。校验结果决定是否弹「仍跳转」确认框。
 */
export class VerifyBookmarkTargetUseCase {

  /**
   * @param currentBookUrl      当前书源（当前书行 url）
   * @param targetChapterTitle  当前目录里目标章节的标题（调用方按 chapterIndex 解析，
   *                            拿不到（index 越界/未加载）传 null 跳过标题校验）
   * @param storedBookUrl       创建时的源指纹（旧数据为空 → 跳过源校验）
   * @param storedChapterName   创建时的章节标题
   */
  verify(
    currentBookUrl: string,
    targetChapterTitle: string | null,
    storedBookUrl: string,
    storedChapterName: string,
  ): BookmarkTargetVerdict {
    if (storedBookUrl.trim().length > 0 && storedBookUrl !== currentBookUrl) {
      return new BookmarkTargetVerdictSourceChanged(storedBookUrl);
    }
    if (targetChapterTitle !== null &&
      storedChapterName.trim().length > 0 &&
      storedChapterName !== targetChapterTitle
    ) {
      return new BookmarkTargetVerdictTitleMismatch();
    }
    return new BookmarkTargetVerdictMatch();
  }
}
