import { ReadRecordIdentity } from '../../data/entities/readRecord/ReadRecordIdentity';

/**
 * 转写上游 `Restore.kt` 498-591 的阅读记录恢复策略（纯函数）：取 max / minPositive / 去重口径逐行保留。
 * 边界：DAO 查询与 `ReadRecordRepository.mergeIndependentReadRecordsInto`（Room + 仓储）见 README §3。
 */
export const LOCAL_READ_RECORD_DEVICE_ID: string = '';

export interface ReadRecordPatch {
  deviceId?: string;
  bookName?: string;
  bookAuthor?: string;
  readTime?: number;
  lastRead?: number;
}

export class ReadRecord {
  deviceId: string;
  bookName: string;
  bookAuthor: string;
  readTime: number;
  lastRead: number;

  constructor(
    deviceId: string = '',
    bookName: string = '',
    bookAuthor: string = '',
    readTime: number = 0,
    lastRead: number = 0,
  ) {
    this.deviceId = deviceId;
    this.bookName = bookName;
    this.bookAuthor = bookAuthor;
    this.readTime = readTime;
    this.lastRead = lastRead;
  }

  copy(patch: ReadRecordPatch): ReadRecord {
    return new ReadRecord(
      patch.deviceId === undefined ? this.deviceId : patch.deviceId,
      patch.bookName === undefined ? this.bookName : patch.bookName,
      patch.bookAuthor === undefined ? this.bookAuthor : patch.bookAuthor,
      patch.readTime === undefined ? this.readTime : patch.readTime,
      patch.lastRead === undefined ? this.lastRead : patch.lastRead,
    );
  }

  /** 上游 restoreReadRecord 的 readRecord.copy(deviceId = "", bookName/author 规范化) */
  localize(): ReadRecord {
    return this.copy({
      deviceId: LOCAL_READ_RECORD_DEVICE_ID,
      bookName: ReadRecordIdentity.bookName(this.bookName),
      bookAuthor: ReadRecordIdentity.author(this.bookAuthor),
    });
  }

  /** 取已有与导入两者中的较大时长，保证重复导入幂等 */
  mergedWith(existing: ReadRecord): ReadRecord {
    return existing.copy({
      readTime: Math.max(existing.readTime, this.readTime),
      lastRead: Math.max(existing.lastRead, this.lastRead),
    });
  }
}

export interface ReadRecordDetailPatch {
  deviceId?: string;
  bookName?: string;
  bookAuthor?: string;
  date?: string;
  readTime?: number;
  readWords?: number;
  firstReadTime?: number;
  lastReadTime?: number;
}

export class ReadRecordDetail {
  deviceId: string;
  bookName: string;
  bookAuthor: string;
  date: string;
  readTime: number;
  readWords: number;
  firstReadTime: number;
  lastReadTime: number;

  constructor(
    deviceId: string = '',
    bookName: string = '',
    bookAuthor: string = '',
    date: string = '',
    readTime: number = 0,
    readWords: number = 0,
    firstReadTime: number = 0,
    lastReadTime: number = 0,
  ) {
    this.deviceId = deviceId;
    this.bookName = bookName;
    this.bookAuthor = bookAuthor;
    this.date = date;
    this.readTime = readTime;
    this.readWords = readWords;
    this.firstReadTime = firstReadTime;
    this.lastReadTime = lastReadTime;
  }

  copy(patch: ReadRecordDetailPatch): ReadRecordDetail {
    return new ReadRecordDetail(
      patch.deviceId === undefined ? this.deviceId : patch.deviceId,
      patch.bookName === undefined ? this.bookName : patch.bookName,
      patch.bookAuthor === undefined ? this.bookAuthor : patch.bookAuthor,
      patch.date === undefined ? this.date : patch.date,
      patch.readTime === undefined ? this.readTime : patch.readTime,
      patch.readWords === undefined ? this.readWords : patch.readWords,
      patch.firstReadTime === undefined ? this.firstReadTime : patch.firstReadTime,
      patch.lastReadTime === undefined ? this.lastReadTime : patch.lastReadTime,
    );
  }

  localize(): ReadRecordDetail {
    return this.copy({
      deviceId: LOCAL_READ_RECORD_DEVICE_ID,
      bookName: ReadRecordIdentity.bookName(this.bookName),
      bookAuthor: ReadRecordIdentity.author(this.bookAuthor),
    });
  }

  mergedWith(existing: ReadRecordDetail): ReadRecordDetail {
    return existing.copy({
      readTime: Math.max(existing.readTime, this.readTime),
      readWords: Math.max(existing.readWords, this.readWords),
      firstReadTime: minPositive(existing.firstReadTime, this.firstReadTime),
      lastReadTime: Math.max(existing.lastReadTime, this.lastReadTime),
    });
  }
}

export interface ReadRecordSessionPatch {
  deviceId?: string;
  bookName?: string;
  bookAuthor?: string;
  bookUrl?: string;
  startTime?: number;
  endTime?: number;
  words?: number;
}

export class ReadRecordSession {
  deviceId: string;
  bookName: string;
  bookAuthor: string;
  bookUrl: string;
  startTime: number;
  endTime: number;
  words: number;

  constructor(
    deviceId: string = '',
    bookName: string = '',
    bookAuthor: string = '',
    bookUrl: string = '',
    startTime: number = 0,
    endTime: number = 0,
    words: number = 0,
  ) {
    this.deviceId = deviceId;
    this.bookName = bookName;
    this.bookAuthor = bookAuthor;
    this.bookUrl = bookUrl;
    this.startTime = startTime;
    this.endTime = endTime;
    this.words = words;
  }

  copy(patch: ReadRecordSessionPatch): ReadRecordSession {
    return new ReadRecordSession(
      patch.deviceId === undefined ? this.deviceId : patch.deviceId,
      patch.bookName === undefined ? this.bookName : patch.bookName,
      patch.bookAuthor === undefined ? this.bookAuthor : patch.bookAuthor,
      patch.bookUrl === undefined ? this.bookUrl : patch.bookUrl,
      patch.startTime === undefined ? this.startTime : patch.startTime,
      patch.endTime === undefined ? this.endTime : patch.endTime,
      patch.words === undefined ? this.words : patch.words,
    );
  }

  localize(): ReadRecordSession {
    return this.copy({
      deviceId: LOCAL_READ_RECORD_DEVICE_ID,
      bookName: ReadRecordIdentity.bookName(this.bookName),
      bookAuthor: ReadRecordIdentity.author(this.bookAuthor),
    });
  }
}

/** 上游 minPositive：0 或负数视为「没有」，否则取较小值 */
export function minPositive(left: number, right: number): number {
  if (left <= 0) {
    return right;
  }
  if (right <= 0) {
    return left;
  }
  return Math.min(left, right);
}

/** 上游 reconcileReadRecordAliases：作者唯一时返回规范作者，否则 null（上游 return@forEach） */
export function reconcileReadRecordAuthor(authorsOfSameName: string[]): string | null {
  const authors: string[] = [];
  for (const raw of authorsOfSameName) {
    const trimmed = trimSpace(raw);
    if (trimmed.length === 0) {
      continue;
    }
    if (authors.indexOf(trimmed) < 0) {
      authors.push(trimmed);
    }
  }
  return authors.length === 1 ? authors[0] : null;
}

/** Kotlin `String.trim()`：去掉首尾 <= ' ' 的字符 */
function trimSpace(value: string): string {
  let start = 0;
  let end = value.length;
  while (start < end && value.charCodeAt(start) <= 0x20) {
    start++;
  }
  while (end > start && value.charCodeAt(end - 1) <= 0x20) {
    end--;
  }
  return value.substring(start, end);
}
