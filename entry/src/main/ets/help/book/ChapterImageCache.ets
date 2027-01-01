/**
 * 上游：app/src/main/java/io/legado/app/help/book/ChapterImageCache.kt（9 行）
 *
 * 一次图片缓存批次是否可视为章节图片缓存完成。纯函数，无依赖。
 * 注意：model/cache/CacheDownloadRepository.ets 里的 isChapterImageCacheComplete 是带 book/chapter
 * 参数的端口方法（不同签名），不是本纯函数。
 */
export function isChapterImageCacheComplete(failures: number, filesCached: boolean): boolean {
  return failures === 0 && filesCached;
}
