/**
 * ReadRecordDetail — 上游 data/entities/readRecord/ReadRecordDetail.kt 的数据类逐项复刻（字段名、顺序、默认值）。
 * Room 表 readRecordDetail；建表语句见 data/AppDatabaseSchema.ets（列名与上游 schema 完全一致，camelCase）。
 * 上游该类的方法体尚未搬入（见 docs/dev/harmony-data-layer-port.md 的「实体方法」遗留项）。
 */
export class ReadRecordDetail {
  deviceId: string = '';
  bookName: string = '';
  bookAuthor: string = '';
  date: string = '';
  readTime: number = 0;
  readWords: number = 0;
  firstReadTime: number = 0;
  lastReadTime: number = 0;
}
