import { ReadRecordSession } from '../ReadRecordSession';

/**
 * 逐项取自上游 `data/entities/readRecord/ReadRecordTimelineDay.kt`（6 行）。
 * 一天的时间线：date 为本地日期 "YYYY-MM-DD"，sessions 为该天开始的全部时段（startTime 倒序）。
 */
export class ReadRecordTimelineDay {
  date: string = '';
  sessions: ReadRecordSession[] = [];

  constructor(date: string = '', sessions: ReadRecordSession[] = []) {
    this.date = date;
    this.sessions = sessions;
  }
}
