/**
 * 阅读记录界面格式化（上游 ui/book/readRecord/ReadRecordFormatter.kt）：
 *   - formatDuration / hourMinuteDuration 等界面 helper 逐行转写；
 *   - formatReadDuration 的 canonical 在 utils/ReadRecordTimeFormatter.ets（utils 批 U2 收口），
 *     本文件只做委托（与上游 ReadRecordFormatter.formatDuration = formatReadDuration(millis) 一致）。
 *
 * 上游用 kotlin.time.Duration 的 toComponents 拆时/分；这里用整数除法，
 * 负数与上游一致地按 0 处理（formatReadDuration 里 millis 为负时各段都是 0，最终落 "0秒"）。
 */
import { formatReadDuration as formatReadDurationOf } from '../../../utils/ReadRecordTimeFormatter';

/** 上游 HourMinuteDuration(hours, minutes) */
export class HourMinuteDuration {
  hours: number = 0;
  minutes: number = 0;

  constructor(hours: number = 0, minutes: number = 0) {
    this.hours = hours;
    this.minutes = minutes;
  }
}

export class ReadRecordFormatter {
  /** 上游 ReadRecordFormatter.formatDuration：委托给 formatReadDuration（canonical 见 utils/ReadRecordTimeFormatter.ets） */
  static formatDuration(millis: number): string {
    return formatReadDurationOf(millis);
  }

  /** 上游 hourMinuteDuration：millis.toComponents { hours, minutes, _, _ -> ... } */
  static hourMinuteDuration(millis: number): HourMinuteDuration {
    if (millis <= 0) {
      return new HourMinuteDuration(0, 0);
    }
    const hours: number = Math.floor(millis / (1000 * 60 * 60));
    const minutes: number = Math.floor(millis % (1000 * 60 * 60) / (1000 * 60));
    return new HourMinuteDuration(hours, minutes);
  }

  /** 上游 hours_minutes_format: "%1$d小时%2$d分钟" */
  static formatHoursMinutes(millis: number): string {
    const hm: HourMinuteDuration = ReadRecordFormatter.hourMinuteDuration(millis);
    return hm.hours.toString() + '小时' + hm.minutes.toString() + '分钟';
  }

  /** 上游 minutes_format: "%1$d分钟" */
  static formatMinutes(millis: number): string {
    return Math.floor(millis / (1000 * 60)).toString() + '分钟';
  }

  /** 上游 chapter_index_format: "第 %1$d 章"（入参为 0 基索引时上游显示 index + 1） */
  static formatChapterIndex(index: number): string {
    return '第 ' + (index + 1).toString() + ' 章';
  }

  /** 上游 read_duration_done: "已读 %1$s" */
  static formatReadDurationDone(millis: number): string {
    return '已读 ' + ReadRecordFormatter.formatDuration(millis);
  }

  /** 上游 reading_time_with_value: "阅读时长：%1$s" */
  static formatReadingTime(millis: number): string {
    return '阅读时长：' + ReadRecordFormatter.formatDuration(millis);
  }

  /** 上游 total_reading_time_format: "共阅读 %1$s" */
  static formatTotalReadingTime(millis: number): string {
    return '共阅读 ' + ReadRecordFormatter.formatDuration(millis);
  }

  /** 时段起止时刻（时间线用）：HH:mm */
  static formatClock(ms: number): string {
    const date: Date = new Date(ms);
    const hour: string = date.getHours() < 10 ? '0' + date.getHours().toString() : date.getHours().toString();
    const minute: string = date.getMinutes() < 10 ? '0' + date.getMinutes().toString() : date.getMinutes().toString();
    return hour + ':' + minute;
  }

  /** 上游 read_record_date_overview: "%1$d月%2$d日阅读概览" */
  static formatDateOverview(day: string): string {
    const month: number = Number(day.substring(5, 7));
    const date: number = Number(day.substring(8, 10));
    return month.toString() + '月' + date.toString() + '日阅读概览';
  }
}
