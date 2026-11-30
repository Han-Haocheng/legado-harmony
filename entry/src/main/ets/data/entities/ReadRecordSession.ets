/**
 * ReadRecordSession — 上游 data/entities/readRecord/ReadRecordSession.kt 的数据类逐项复刻（字段名、顺序、默认值）。
 * Room 表 readRecordSession；建表语句见 data/AppDatabaseSchema.ets（列名与上游 schema 完全一致，camelCase）。
 * 上游该类的方法体尚未搬入（见 docs/dev/harmony-data-layer-port.md 的「实体方法」遗留项）。
 */
/** 上游 `ReadRecordSession.kt` 顶层常量：相邻时段间隔 ≤ 20 分钟视为连续会话（删时段时整组处理）。 */
export const CONTINUOUS_READ_SESSION_GAP_MILLIS: number = 20 * 60 * 1000;

export class ReadRecordSession {
  id: number = 0;
  deviceId: string = '';
  bookName: string = '';
  bookAuthor: string = '';
  bookUrl: string = '';
  startTime: number = 0;
  endTime: number = 0;
  words: number = 0;
}
