/**
 * ReadAloudStartPosition —— 上游 domain/model/readaloud/ReadAloudStartPosition.kt（26 行）逐项复刻。
 *
 * 形态差异：顶层函数 -> 导出函数；pageIndexAt/pageStart 回调参数签名保持上游一致。
 */

/** 上游 data class ReadAloudStartPosition。 */
export class ReadAloudStartPosition {
  pageIndex: number = 0;
  offsetInPage: number = 0;

  constructor(pageIndex: number, offsetInPage: number) {
    this.pageIndex = pageIndex;
    this.offsetInPage = offsetInPage;
  }
}

/**
 * 上游 resolveReadAloudStartPosition：把旧服务边界的章内绝对位置换算成 Canvas 侧的
 * 「页 + 页内偏移」。无章内位置时按请求页直通（offset 取 max(0)）。
 * Page-relative callers remain supported until all external entry points migrate.
 */
export function resolveReadAloudStartPosition(requestedPageIndex: number,
  requestedOffsetInPage: number, requestedChapterPosition: number | null,
  pageIndexAt: (chapterPosition: number) => number,
  pageStart: (pageIndex: number) => number): ReadAloudStartPosition {
  if (requestedChapterPosition === null) {
    return new ReadAloudStartPosition(requestedPageIndex, Math.max(0, requestedOffsetInPage));
  }
  const pageIndex: number = pageIndexAt(requestedChapterPosition);
  return new ReadAloudStartPosition(pageIndex,
    Math.max(0, requestedChapterPosition - pageStart(pageIndex)));
}
