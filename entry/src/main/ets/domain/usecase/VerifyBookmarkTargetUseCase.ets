/**
 * 上游 domain/usecase/VerifyBookmarkTargetUseCase.kt（52 行）的 1:1 落地。
 *
 * 上游 `sealed interface BookmarkTargetVerdict`：ArkTS 无 sealed，改成 kind 常量 + 载荷字段。
 * 说明：`ContentMismatch` 在上游当前实现里从不返回（保留类型以便后续内容指纹校验接入），
 * 本端同样保留但同样不产生。
 */
export class BookmarkTargetVerdict {
  static readonly MATCH: number = 0;
  static readonly CONTENT_MISMATCH: number = 1;
  static readonly SOURCE_CHANGED: number = 2;
  static readonly TITLE_MISMATCH: number = 3;

  readonly kind: number;
  readonly storedBookUrl: string;

  private constructor(kind: number, storedBookUrl: string) {
    this.kind = kind;
    this.storedBookUrl = storedBookUrl;
  }

  static match(): BookmarkTargetVerdict {
    return new BookmarkTargetVerdict(BookmarkTargetVerdict.MATCH, '');
  }

  static sourceChanged(storedBookUrl: string): BookmarkTargetVerdict {
    return new BookmarkTargetVerdict(BookmarkTargetVerdict.SOURCE_CHANGED, storedBookUrl);
  }

  static titleMismatch(): BookmarkTargetVerdict {
    return new BookmarkTargetVerdict(BookmarkTargetVerdict.TITLE_MISMATCH, '');
  }
}

export class VerifyBookmarkTargetUseCase {

  /**
   * @param currentBookUrl 当前书源（当前书行 url）
   * @param targetChapterTitle 当前目录里目标章节标题；拿不到（越界/未加载）传 null 跳过标题校验
   * @param storedBookUrl 创建时的源指纹（旧数据为空 → 跳过源校验）
   * @param storedChapterName 创建时的章节标题
   */
  verify(currentBookUrl: string, targetChapterTitle: string | null, storedBookUrl: string,
    storedChapterName: string): BookmarkTargetVerdict {
    if (storedBookUrl.trim().length > 0 && storedBookUrl !== currentBookUrl) {
      return BookmarkTargetVerdict.sourceChanged(storedBookUrl);
    }
    if (targetChapterTitle !== null && storedChapterName.trim().length > 0 &&
      storedChapterName !== targetChapterTitle) {
      return BookmarkTargetVerdict.titleMismatch();
    }
    return BookmarkTargetVerdict.match();
  }
}
