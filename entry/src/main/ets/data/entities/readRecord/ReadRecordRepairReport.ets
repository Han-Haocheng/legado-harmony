/**
 * 逐项取自上游 `data/entities/readRecord/ReadRecordRepairReport.kt`（13 行）。
 *
 * 字段顺序与上游 data class 一致：
 *   mergedCount            扫描：可合并重复项；修复：实际合并数
 *   exceptionCount         处理中发生异常的记录数
 *   duplicateSessionCount  扫描：字段重复的时段记录数；修复：实际删除数
 *   normalizedRecordCount  被规范化书名/作者的记录数
 */
export class ReadRecordRepairReport {
  mergedCount: number = 0;
  exceptionCount: number = 0;
  duplicateSessionCount: number = 0;
  normalizedRecordCount: number = 0;

  constructor(mergedCount: number = 0, exceptionCount: number = 0,
              duplicateSessionCount: number = 0, normalizedRecordCount: number = 0) {
    this.mergedCount = mergedCount;
    this.exceptionCount = exceptionCount;
    this.duplicateSessionCount = duplicateSessionCount;
    this.normalizedRecordCount = normalizedRecordCount;
  }
}
