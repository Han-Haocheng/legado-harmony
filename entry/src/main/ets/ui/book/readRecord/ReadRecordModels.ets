import { ReadRecord } from '../../../data/entities/ReadRecord';
import { ReadRecordDetail } from '../../../data/entities/ReadRecordDetail';
import { ReadRecordSession } from '../../../data/entities/ReadRecordSession';

/**
 * 阅读记录页的数据模型与日期工具。
 *
 * 上游对应：
 *   ui/book/readRecord/ReadRecordViewModel.kt（ReadRecordUiState / DisplayMode）
 *   ui/book/readRecord/ReadRecordOverviewViewModel.kt（ReadRecordOverviewUiState / ReadBookRanking / ReadPeriod）
 *   data/entities/readRecord/ReadRecordSession.kt（CONTINUOUS_READ_SESSION_GAP_MILLIS = 20 分钟）
 *
 * 日期处理：上游用 java.time.LocalDate 做「本地日期」运算，鸿蒙端没有 java.time，
 * ReadRecordDate 用 Date 的本地分量实现同样的语义（yyyy-MM-dd 字符串 + 本地时区），
 * 逐项对齐：parse 失败返回 null（上游 runCatching 返回 false/null），周起始为周一。
 */

/** 上游 displayMode 的三种视图；值就是枚举名，持久化到 READ_RECORD_DISPLAY_MODE */
export class DisplayMode {
  static readonly AGGREGATE: string = 'AGGREGATE';
  static readonly TIMELINE: string = 'TIMELINE';
  static readonly LATEST: string = 'LATEST';

  /** 上游 DisplayMode.valueOf(saved).getOrDefault(AGGREGATE) */
  static fromStored(value: string | null): string {
    if (value === DisplayMode.TIMELINE) {
      return DisplayMode.TIMELINE;
    }
    if (value === DisplayMode.LATEST) {
      return DisplayMode.LATEST;
    }
    return DisplayMode.AGGREGATE;
  }
}

/** 上游 ReadPeriod（统计周期） */
export class ReadPeriod {
  static readonly DAY: string = 'DAY';
  static readonly WEEK: string = 'WEEK';
  static readonly MONTH: string = 'MONTH';
  static readonly YEAR: string = 'YEAR';
  static readonly ALL: string = 'ALL';
}

/** 上游连续阅读时段的合并阈值：20 分钟内的同书同作者会话视为一次连续阅读 */
export const CONTINUOUS_READ_SESSION_GAP_MILLIS: number = 20 * 60 * 1000;

/** 上游 ReadRecordRepairReport（扫描/修复结果） */
export class ReadRecordRepairReport {
  mergedCount: number = 0;
  exceptionCount: number = 0;
  duplicateSessionCount: number = 0;
  normalizedRecordCount: number = 0;
}

/** 上游 ReadBookRanking（总览页阅读排行） */
export class ReadBookRanking {
  bookName: string = '';
  bookAuthor: string = '';
  readTime: number = 0;
  coverPath: string | null = null;

  constructor(bookName: string = '', bookAuthor: string = '', readTime: number = 0) {
    this.bookName = bookName;
    this.bookAuthor = bookAuthor;
    this.readTime = readTime;
  }
}

/** 统计卡片的一格（对应上游 component/ReadRecordStats.kt 的 StatItem） */
export class StatItem {
  label: string = '';
  value: string = '';

  constructor(label: string = '', value: string = '') {
    this.label = label;
    this.value = value;
  }
}

/** 上游 ReadRecordUiState */
export class ReadRecordUiState {
  isLoading: boolean = true;
  totalReadTime: number = 0;
  /** 日期(yyyy-MM-dd) -> 当日明细，键按日期倒序 */
  groupedRecords: Map<string, ReadRecordDetail[]> = new Map<string, ReadRecordDetail[]>();
  /** 日期(yyyy-MM-dd) -> 当日时段记录，键按日期倒序 */
  timelineRecords: Map<string, ReadRecordSession[]> = new Map<string, ReadRecordSession[]>();
  latestRecords: ReadRecord[] = [];
  /** 选中的日期过滤（null = 不过滤） */
  selectedDate: string | null = null;
  searchKey: string = '';
  /** 日期 -> 当日明细条数（日历热力图用） */
  dailyReadCounts: Map<string, number> = new Map<string, number>();
  /** 日期 -> 当日阅读时长（日历热力图用） */
  dailyReadTimes: Map<string, number> = new Map<string, number>();
  displayMode: string = DisplayMode.AGGREGATE;
  readRecordEnabled: boolean = true;
  skipDeleteConfirm: boolean = false;
  repairReport: ReadRecordRepairReport | null = null;
}

/** 上游 ReadRecordOverviewUiState */
export class ReadRecordOverviewUiState {
  period: string = ReadPeriod.DAY;
  referenceDate: string = '';
  totalTime: number = 0;
  readingDays: number = 0;
  totalBooks: number = 0;
  finishedBooks: number = 0;
  readingBooks: number = 0;
  /** 周期内按天/按月的阅读时长（图表数据），键为 yyyy-MM-dd */
  dailyTimeData: DateValuePair[] = [];
  topBooks: ReadBookRanking[] = [];
  /** 日期 -> 当日阅读时长最多的书（书名, 作者） */
  dailyTopBook: Map<string, string[]> = new Map<string, string[]>();
  /** 全部日期的总时长（热力图） */
  allReadTimes: Map<string, number> = new Map<string, number>();
  /** 全部日期的明细条数（热力图） */
  allReadCounts: Map<string, number> = new Map<string, number>();
}

/** 上游 List<Pair<LocalDate, Long>> 的鸿蒙等价物 */
export class DateValuePair {
  date: string = '';
  value: number = 0;

  constructor(date: string = '', value: number = 0) {
    this.date = date;
    this.value = value;
  }
}

/**
 * 本地日期工具，对齐 java.time.LocalDate 在阅读记录里的用法。
 * 所有输入输出都是 yyyy-MM-dd（本地时区），跨时区/字符串比较按字典序即可。
 */
export class ReadRecordDate {
  static pad(value: number): string {
    return value < 10 ? '0' + value.toString() : value.toString();
  }

  /** 毫秒 -> 本地日期字符串（上游 Instant.ofEpochMilli().atZone(systemDefault()).toLocalDate().toString()） */
  static format(ms: number): string {
    const date: Date = new Date(ms);
    return date.getFullYear().toString() + '-' + ReadRecordDate.pad(date.getMonth() + 1) + '-'
      + ReadRecordDate.pad(date.getDate());
  }

  static today(): string {
    return ReadRecordDate.format(Date.now());
  }

  /** yyyy-MM-dd -> 该日本地 0 点的毫秒；格式非法返回 null（上游 LocalDate.parse 抛异常的场景） */
  static parse(day: string): number | null {
    if (day.length !== 10) {
      return null;
    }
    const year: number = Number(day.substring(0, 4));
    const month: number = Number(day.substring(5, 7));
    const date: number = Number(day.substring(8, 10));
    if (!Number.isFinite(year) || !Number.isFinite(month) || !Number.isFinite(date)) {
      return null;
    }
    if (day.charAt(4) !== '-' || day.charAt(7) !== '-') {
      return null;
    }
    if (month < 1 || month > 12 || date < 1 || date > 31) {
      return null;
    }
    const result: Date = new Date(year, month - 1, date);
    if (result.getMonth() !== month - 1 || result.getDate() !== date) {
      return null;
    }
    return result.getTime();
  }

  static isValid(day: string): boolean {
    return ReadRecordDate.parse(day) !== null;
  }

  static addDays(day: string, delta: number): string {
    const ms: number | null = ReadRecordDate.parse(day);
    if (ms === null) {
      return day;
    }
    const date: Date = new Date(ms);
    date.setDate(date.getDate() + delta);
    return ReadRecordDate.format(date.getTime());
  }

  static addMonths(day: string, delta: number): string {
    const ms: number | null = ReadRecordDate.parse(day);
    if (ms === null) {
      return day;
    }
    const date: Date = new Date(ms);
    date.setMonth(date.getMonth() + delta);
    return ReadRecordDate.format(date.getTime());
  }

  static addYears(day: string, delta: number): string {
    const ms: number | null = ReadRecordDate.parse(day);
    if (ms === null) {
      return day;
    }
    const date: Date = new Date(ms);
    date.setFullYear(date.getFullYear() + delta);
    return ReadRecordDate.format(date.getTime());
  }

  /** 周一为一周开始（上游 TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY)） */
  static startOfWeek(day: string): string {
    const ms: number | null = ReadRecordDate.parse(day);
    if (ms === null) {
      return day;
    }
    const weekday: number = new Date(ms).getDay();
    const offset: number = weekday === 0 ? 6 : weekday - 1;
    return ReadRecordDate.addDays(day, -offset);
  }

  static endOfWeek(day: string): string {
    return ReadRecordDate.addDays(ReadRecordDate.startOfWeek(day), 6);
  }

  static startOfMonth(day: string): string {
    return day.substring(0, 8) + '01';
  }

  static endOfMonth(day: string): string {
    const ms: number | null = ReadRecordDate.parse(day);
    if (ms === null) {
      return day;
    }
    const date: Date = new Date(ms);
    const last: Date = new Date(date.getFullYear(), date.getMonth() + 1, 0);
    return ReadRecordDate.format(last.getTime());
  }

  static startOfYear(day: string): string {
    return day.substring(0, 5) + '01-01';
  }

  static endOfYear(day: string): string {
    return day.substring(0, 5) + '12-31';
  }

  /** 上游 getPeriodRange：返回 [start, end]；ALL 返回空区间（用 null 表示"不限"） */
  static periodRange(period: string, referenceDate: string): PeriodRange {
    if (period === ReadPeriod.DAY) {
      return new PeriodRange(referenceDate, referenceDate);
    }
    if (period === ReadPeriod.WEEK) {
      return new PeriodRange(ReadRecordDate.startOfWeek(referenceDate),
        ReadRecordDate.endOfWeek(referenceDate));
    }
    if (period === ReadPeriod.MONTH) {
      return new PeriodRange(ReadRecordDate.startOfMonth(referenceDate),
        ReadRecordDate.endOfMonth(referenceDate));
    }
    if (period === ReadPeriod.YEAR) {
      return new PeriodRange(ReadRecordDate.startOfYear(referenceDate),
        ReadRecordDate.endOfYear(referenceDate));
    }
    return new PeriodRange('', '');
  }

  /** start..end 的逐日列表（含两端）；用于图表补零 */
  static eachDay(start: string, end: string): string[] {
    const days: string[] = [];
    let cursor: string = start;
    let guard: number = 0;
    while (cursor.length === 10 && cursor <= end && guard < 5000) {
      days.push(cursor);
      cursor = ReadRecordDate.addDays(cursor, 1);
      guard++;
    }
    return days;
  }

  /** start..end 的逐月首日列表（含两端）；用于年份图表按月聚合 */
  static eachMonth(start: string, end: string): string[] {
    const months: string[] = [];
    let cursor: string = ReadRecordDate.startOfMonth(start);
    let guard: number = 0;
    while (cursor.length === 10 && cursor <= end && guard < 600) {
      months.push(cursor);
      cursor = ReadRecordDate.addMonths(cursor, 1);
      guard++;
    }
    return months;
  }

  static dayOfMonth(day: string): number {
    return Number(day.substring(8, 10));
  }

  static monthValue(day: string): number {
    return Number(day.substring(5, 7));
  }

  /** 1=周一 ... 7=周日（上游 DayOfWeek.value） */
  static dayOfWeekValue(day: string): number {
    const ms: number | null = ReadRecordDate.parse(day);
    if (ms === null) {
      return 1;
    }
    const weekday: number = new Date(ms).getDay();
    return weekday === 0 ? 7 : weekday;
  }

  /** 该毫秒所在日的 0 点毫秒（时段按日切分用） */
  static startOfDayMs(ms: number): number {
    const date: Date = new Date(ms);
    return new Date(date.getFullYear(), date.getMonth(), date.getDate()).getTime();
  }

  static nextMidnightMs(day: string): number {
    const ms: number | null = ReadRecordDate.parse(day);
    if (ms === null) {
      return 0;
    }
    return ReadRecordDate.startOfDayMs(ms + 24 * 60 * 60 * 1000);
  }
}

/** 周期范围；start/end 为空表示不限（ReadPeriod.ALL） */
export class PeriodRange {
  start: string;
  end: string;

  constructor(start: string, end: string) {
    this.start = start;
    this.end = end;
  }

  isAll(): boolean {
    return this.start.length === 0;
  }
}
