import {
  DeletedChapterCache, OrphanedChapterGroup, RecountOutcome, WordCountRecountTarget
} from '../model/CacheMaintenanceIssue';

/**
 * BookCacheMaintenanceGateway —— 上游 domain/gateway/BookCacheMaintenanceGateway.kt（39 行，4 个方法）逐项复刻。
 *
 * 形态差异：suspend -> async；回调参数 (scanned: Int, total: Int) -> Unit 用 ArkTS 函数类型表达；
 * 上游带默认值的回调（= { _, _ -> Unit }）在本端写成可选参数 onProgress?: ...，实现侧按「不传则不回调」处理。
 *
 * 上游注释（语义要保留）：
 *  - scanOrphanedChapters 只读、不删；跳过正在下载或正在阅读的书（缓存目录可能被并发写入）；
 *  - deleteOrphanedChapters 执行前按当前章节列表重新判定一次，只删此刻仍是孤儿的条目
 *    （扫描与执行可能隔很久，而删除不可逆）；正在下载/阅读的书整本跳过，体现在 skippedBooks 上。
 */
export interface BookCacheMaintenanceGateway {
  /** 上游 suspend fun scanOrphanedChapters(onProgress = ...): List<OrphanedChapterGroup> */
  scanOrphanedChapters(
    onProgress?: (scanned: number, total: number) => void): Promise<OrphanedChapterGroup[]>;

  /** 上游 suspend fun deleteOrphanedChapters(bookUrl: String, entryNames: Set<String>): DeletedChapterCache */
  deleteOrphanedChapters(bookUrl: string, entryNames: Set<string>): Promise<DeletedChapterCache>;

  /** 上游 suspend fun scanRecountTargets(onProgress = ...): List<WordCountRecountTarget>（只读） */
  scanRecountTargets(
    onProgress?: (scanned: number, total: number) => void): Promise<WordCountRecountTarget[]>;

  /** 上游 suspend fun recountWordCounts(bookUrls: Set<String>, onProgress = ...): RecountOutcome */
  recountWordCounts(bookUrls: Set<string>,
    onProgress?: (scanned: number, total: number) => void): Promise<RecountOutcome>;
}
