/**
 * 逐项取自上游 `data/entities/readRecord/ReadRecordTimeTotals.kt`（10 行）。
 *
 * 口径：汇总里「未被阅读时段覆盖的旧版历史时长」
 *   legacy = max(readTime - sessionTime, 0)
 *   total  = sessionTime + max(legacyReadTime, 0)
 * 主动合并用 total；备份恢复不用这套（见 ReadRecordRepository.reconcileRestoredReadRecordTotals）。
 */
export class ReadRecordTimeTotals {
  /** 上游 legacy(readTime, sessionTime) */
  static legacy(readTime: number, sessionTime: number): number {
    return Math.max(0, readTime - sessionTime);
  }

  /** 上游 total(sessionTime, legacyReadTime) */
  static total(sessionTime: number, legacyReadTime: number): number {
    return sessionTime + Math.max(0, legacyReadTime);
  }
}
