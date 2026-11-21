/**
 * 阅读时长格式化，逐行转写上游两个文件：
 *   utils/ReadRecordTimeFormatter.kt（formatReadDuration）
 *   ui/book/readRecord/ReadRecordFormatter.kt（ReadRecordFormatter）
 *
 * 上游用 kotlin.time.Duration 的 toComponents 拆时/分；这里用整数除法，
 * 负数与上游一致地按 0 处理（formatReadDuration 里 millis 为负时各段都是 0，最终落 "0秒"）。
 */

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
  /** 上游 formatReadDuration：最多四段中文，全空返回 "0秒" */
  static formatDuration(millis: number): string {
    const days: number = Math.floor(millis / (1000 * 60 * 60 * 24));
    const hours: number = Math.floor(millis % (1000 * 60 * 60 * 24) / (1000 * 60 * 60));
    const minutes: number = Math.floor(millis % (1000 * 60 * 60) / (1000 * 60));
    const seconds: number = Math.floor(millis % (1000 * 60) / 1000);
    const dayPart: string = days > 0 ? days.toString() + '天' : '';
    const hourPart: string = hours > 0 ? hours.toString() + '小时' : '';
    const minutePart: string = minutes > 0 ? minutes.toString() + '分钟' : '';
    const secondPart: string = seconds > 0 ? seconds.toString() + '秒' : '';
    const text: string = dayPart + hourPart + minutePart + secondPart;
    return text.trim().length === 0 ? '0秒' : text;
  }

  /** 上游 ReadRecordFormatter.formatDuration：委托给 formatReadDuration */
  static formatReadDuration(millis: number): string {
    return ReadRecordFormatter.formatDuration(millis);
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
