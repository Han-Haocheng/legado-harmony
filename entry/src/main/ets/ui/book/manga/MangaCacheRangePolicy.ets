/**
 * MangaCacheRangePolicy —— 漫画缓存动作的区间算法（纯函数，单一实现）。
 *
 * 上游锚点：ui/book/manga/MangaReaderViewModel.kt:1078-1107 `private fun cacheChapters(selection)`
 *   - CURRENT   -> cacheBookChaptersUseCase.execute(bookUrl, listOf(chapterIndex))      等价 [i, i]
 *   - FOLLOWING -> executeRange(bookUrl, chapterIndex + 1, chapterCount - 1)，
 *                  且在 chapterIndex >= chapterCount - 1 时先提示「没有下一章」并返回（不下载）
 *   - ALL       -> executeRange(bookUrl, 0, chapterCount - 1)
 * 即上游 MangaReaderSheets.kt:315 的 CacheActions 三个动作（当前/后续/全部）。
 *
 * 为什么单独成文件：本仓既有做法（`utils/MangaExportNaming.ets`）——把不依赖平台与 DI 的纯逻辑抽出来，
 * 供 cases 直接重放对拍；模型只调它，不写第二份区间算法。
 */

export class MangaCacheRange {
  readonly start: number;
  readonly end: number;

  constructor(start: number, end: number) {
    this.start = start;
    this.end = end;
  }
}

/** 缓存范围选择（上游 enum class MangaCacheSelection { CURRENT, FOLLOWING, ALL }，见 MangaReaderContract） */
export class MangaCacheSelection {
  static readonly CURRENT: number = 0;
  static readonly FOLLOWING: number = 1;
  static readonly ALL: number = 2;
}

/**
 * 上游 :1081-1104 的选择器 + 区间算法。返回 null = 上游「不下载」的两条路径：
 *   - 无章可下（chapterCount <= 0，上游 `state.chapterCount <= 0` 守卫）；
 *   - chapterIndex 越界（上游由 UI 状态保证不越界，这里显式守卫）；
 *   - FOLLOWING 且当前已是末章（上游 :1081 提示 manga_reader_no_next_chapter 后 return）。
 */
export function mangaCacheRangeOf(selection: number, chapterIndex: number,
  chapterCount: number): MangaCacheRange | null {
  if (chapterCount <= 0 || chapterIndex < 0 || chapterIndex >= chapterCount) {
    return null;
  }
  if (selection === MangaCacheSelection.CURRENT) {
    return new MangaCacheRange(chapterIndex, chapterIndex);
  }
  if (selection === MangaCacheSelection.FOLLOWING) {
    if (chapterIndex >= chapterCount - 1) {
      return null;
    }
    return new MangaCacheRange(chapterIndex + 1, chapterCount - 1);
  }
  if (selection === MangaCacheSelection.ALL) {
    return new MangaCacheRange(0, chapterCount - 1);
  }
  return null;
}
