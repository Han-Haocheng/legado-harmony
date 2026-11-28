// read-record-repository-codec 的 TS 转写：9 个实体文件里的纯逻辑（规范化 / 别名决定 / 时长合计 / 会话指纹）
// + 5 个纯数据类的字段默认值。Room 注解是编译期，TS 侧不需要。
//
// 语义边界：Kotlin 的 Regex("\p{Z}\s}+") 在 JS 用 /[\p{Z}\s]+/gu 等价（﻿ 等方言差异见 README 未覆盖清单）。

const WHITESPACE = /[\p{Z}\s]+/gu;
const NUL = String.fromCharCode(0);
const SOH = String.fromCharCode(1);

export class ReadRecordIdentity {
  static bookName(value: string): string {
    return ReadRecordIdentity.normalize(value);
  }

  static author(value: string): string {
    return ReadRecordIdentity.normalize(value);
  }

  static key(bookName: string, author: string): string {
    return ReadRecordIdentity.bookName(bookName) + NUL + ReadRecordIdentity.author(author);
  }

  private static normalize(value: string): string {
    return value.replace(WHITESPACE, " ").trim();
  }
}

export type ReadRecordAliasAction = "MERGE" | "KEEP";

// 用字面量联合 + const 对象代替 enum：Node 的 --experimental-strip-types 不支持 enum（不可擦除语法）
export const ReadRecordAliasAction = {
  MERGE: "MERGE" as ReadRecordAliasAction,
  KEEP: "KEEP" as ReadRecordAliasAction,
};

export class ReadRecordAliasDecision {
  static key(bookName: string, author: string): string {
    return ReadRecordIdentity.key(bookName, author);
  }

  static encode(key: string, action: ReadRecordAliasAction): string {
    return key + SOH + String(action).toLowerCase();
  }

  static decode(line: string, key: string): ReadRecordAliasAction | null {
    const prefix = key + SOH;
    if (!line.startsWith(prefix)) {
      return null;
    }
    const rest = line.substring(prefix.length);
    if (rest === "merge") {
      return ReadRecordAliasAction.MERGE;
    }
    if (rest === "keep") {
      return ReadRecordAliasAction.KEEP;
    }
    return null;
  }

  /** Kotlin lineSequence + filter(isNotBlank && !startsWith) + joinToString("\n") */
  static removeForKey(lines: string, key: string): string {
    const prefix = key + SOH;
    const kept: string[] = [];
    for (const line of lines.split(/\r\n|\r|\n/)) {
      if (line.trim().length === 0) continue;
      if (line.startsWith(prefix)) continue;
      kept.push(line);
    }
    return kept.join("\n");
  }
}

export class ReadRecordTimeTotals {
  static legacy(readTime: number, sessionTime: number): number {
    const value = readTime - sessionTime;
    return value < 0 ? 0 : value;
  }

  static total(sessionTime: number, legacyReadTime: number): number {
    const legacy = legacyReadTime < 0 ? 0 : legacyReadTime;
    return sessionTime + legacy;
  }
}

export class ReadRecordSession {
  id: number = 0;
  deviceId: string = "";
  bookName: string = "";
  bookAuthor: string = "";
  bookUrl: string = "";
  startTime: number = 0;
  endTime: number = 0;
  words: number = 0;

  constructor(id?: number, deviceId?: string, bookName?: string, bookAuthor?: string, bookUrl?: string,
    startTime?: number, endTime?: number, words?: number) {
    this.id = id === undefined ? 0 : id;
    this.deviceId = deviceId === undefined ? "" : deviceId;
    this.bookName = bookName === undefined ? "" : bookName;
    this.bookAuthor = bookAuthor === undefined ? "" : bookAuthor;
    this.bookUrl = bookUrl === undefined ? "" : bookUrl;
    this.startTime = startTime === undefined ? 0 : startTime;
    this.endTime = endTime === undefined ? 0 : endTime;
    this.words = words === undefined ? 0 : words;
  }

  get stableFingerprint(): string {
    return [this.deviceId, this.bookName, this.bookAuthor, this.bookUrl,
      String(this.startTime), String(this.endTime), String(this.words)].join(SOH);
  }

  matchesBook(url: string, name: string, author: string): boolean {
    return this.bookUrl === url && this.bookName === name && this.bookAuthor === author;
  }
}

export class ReadRecord {
  deviceId: string = "";
  bookName: string = "";
  bookAuthor: string = "";
  readTime: number = 0;
}

export class ReadRecordDetail {
  deviceId: string = "";
  bookName: string = "";
  bookAuthor: string = "";
  date: string = "";
  readTime: number = 0;
  readWords: number = 0;
  firstReadTime: number = 0;
  lastReadTime: number = 0;
}

export class ReadRecordRepairReport {
  mergedCount: number = 0;
  exceptionCount: number = 0;
  duplicateSessionCount: number = 0;
  normalizedRecordCount: number = 0;
}

export class ReadRecordTimelineDay {
  date: string = "";
  sessions: ReadRecordSession[] = [];

  constructor(date?: string, sessions?: ReadRecordSession[]) {
    this.date = date === undefined ? "" : date;
    this.sessions = sessions === undefined ? [] : sessions;
  }
}

export class HomeRecentBookRow {
  recordName: string = "";
  recordAuthor: string = "";
  bookUrl: string | null = null;
  origin: string | null = null;
  coverUrl: string | null = null;
  customCoverUrl: string | null = null;
  chapterTitle: string | null = null;
  totalChapterNum: number | null = null;
  chapterIndex: number | null = null;
}
