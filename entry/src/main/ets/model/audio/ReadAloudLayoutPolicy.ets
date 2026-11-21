/**
 * 朗读排版策略（纯函数）。
 *
 * 上游对照：model/ReadAloudLayoutPolicy.kt（12 行，两个 internal 函数）。
 * ArkTS 没有 internal / 顶层函数导出差异，这里按导出的普通函数搬运，语义逐行一致。
 */

/**
 * 内容加载完成后是否需要重启朗读。
 *
 * 上游：shouldRestartReadAloudAfterContentLoad(preserveReadAloudPosition, serviceChapterIndex,
 * loadedChapterIndex)：不保留位置、或服务所在章节与刚加载的章节不一致时都要重启。
 */
export function shouldRestartReadAloudAfterContentLoad(
  preserveReadAloudPosition: boolean,
  serviceChapterIndex: number,
  loadedChapterIndex: number,
): boolean {
  return !preserveReadAloudPosition || serviceChapterIndex !== loadedChapterIndex;
}

/**
 * 当前应展示的朗读进度：未在播放或进度为 0 时返回 null（上游 Int?）。
 *
 * 上游：activeReadAloudProgress(isPlaying, currentProgress) = currentProgress.takeIf {
 * isPlaying && it > 0 }。
 */
export function activeReadAloudProgress(isPlaying: boolean, currentProgress: number): number | null {
  if (isPlaying && currentProgress > 0) {
    return currentProgress;
  }
  return null;
}
