import { relationalStore } from '@kit.ArkData';
import { Book } from './entities/Book';
import { ReadRecord } from './entities/ReadRecord';
import { ReadRecordDetail } from './entities/ReadRecordDetail';
import { CONTINUOUS_READ_SESSION_GAP_MILLIS, ReadRecordSession } from './entities/ReadRecordSession';
import { ReadRecordIdentity } from './entities/readRecord/ReadRecordIdentity';
import { ReadRecordAliasAction, ReadRecordAliasDecision } from './entities/readRecord/ReadRecordAliasDecision';
import { ReadRecordRepairReport } from './entities/readRecord/ReadRecordRepairReport';
import { ReadRecordTimeTotals } from './entities/readRecord/ReadRecordTimeTotals';
import { ReadRecordTimelineDay } from './entities/readRecord/ReadRecordTimelineDay';
import { BookDao } from './dao/BookDao';
import { ReadRecordDao } from './dao/ReadRecordDao';
import { ReadRecordDaoImpl } from './ReadRecordDaoImpl';
import { InMemoryReadRecordPreferences, ReadRecordPreferences,
  ReadRecordRepository } from './repository/ReadRecordRepository';
import { BookMatchKey } from '../domain/model/BookMatchKey';
import { ShelfBookSummary } from './entities/ShelfBookSummary';
import { Logger } from '../utils/AppLog';

/**
 * ReadRecordRepository 的产品实现（上游 data/repository/ReadRecordRepository.kt，990 行）。
 *
 * 1:1 口径：方法名/参数名/参数顺序与上游逐条对齐；Flow → Promise、vararg → 数组（与
 * BookGroupRepository / BookSourceRepository 接入同口径）。算法（含跨午夜深挖、连续会话分组、
 * 历史时长扣除、合并去重）逐行照抄上游，证据见 cases/read-record-repository-{stats,save,delete,repair}
 * 四条切片（fidelity 100%，共 42/46/42/… 项）。
 *
 * 事务：上游 `database.withTransaction { }` 在这里是 `store.beginTransaction/commit/rollBack`，
 * 失败回滚后原样抛出（与 BookSourceRepositoryImpl 的事务写法一致）。
 *
 * 未落方法见 contract 文件文末「未落方法」；本条不补设置项与首页 Flow。
 */

const KEY_SEPARATOR: string = '\u0000';

/** 上游 SettingsRepository 的键名（LocalPreferencesKeys 的字符串值，本端只在端口注入时用） */
const KEY_READ_RECORD_ENABLED: string = 'ENABLE_READ_RECORD';
const KEY_SKIP_DELETE_CONFIRM: string = 'READ_RECORD_SKIP_DELETE_CONFIRM';
const KEY_ALIAS_DECISIONS: string = 'READ_RECORD_ALIAS_DECISIONS';

function pad2(value: number): string {
  return value < 10 ? '0' + value : '' + value;
}

/** 上游 Long.toDateString()：本地时区 "YYYY-MM-DD" */
function toDateString(epochMillis: number): string {
  const date = new Date(epochMillis);
  return date.getFullYear() + '-' + pad2(date.getMonth() + 1) + '-' + pad2(date.getDate());
}

/** 上游 LocalDate.parse(date).atStartOfDay(zone)：本端按本地时区取当天 0 点 */
function dayStartMillis(date: string): number {
  const parts: string[] = date.split('-');
  const year: number = parseInt(parts[0], 10);
  const month: number = parseInt(parts[1], 10);
  const day: number = parseInt(parts[2], 10);
  return new Date(year, month - 1, day, 0, 0, 0, 0).getTime();
}

/** 当天下一日 0 点（上游 date.plusDays(1).atStartOfDay(zone)） */
function nextDayStartMillis(date: string): number {
  const parts: string[] = date.split('-');
  const year: number = parseInt(parts[0], 10);
  const month: number = parseInt(parts[1], 10);
  const day: number = parseInt(parts[2], 10);
  return new Date(year, month - 1, day + 1, 0, 0, 0, 0).getTime();
}

/** 上游 ReadRecordSession.durationByDate()：按本地午夜拆分，键按出现顺序 */
function sessionDurationByDate(session: ReadRecordSession): Map<string, number> {
  const result: Map<string, number> = new Map<string, number>();
  if (session.endTime <= session.startTime) return result;
  let cursor: number = session.startTime;
  while (cursor < session.endTime) {
    const date: string = toDateString(cursor);
    const nextMidnight: number = nextDayStartMillis(date);
    const segmentEnd: number = Math.min(session.endTime, nextMidnight);
    const current: number | undefined = result.get(date);
    result.set(date, (current === undefined ? 0 : current) + (segmentEnd - cursor));
    cursor = segmentEnd;
  }
  return result;
}

/** 上游 List<ReadRecordSession>.durationByDate() */
function listDurationByDate(sessions: ReadRecordSession[]): Map<string, number> {
  const result: Map<string, number> = new Map<string, number>();
  for (const session of sessions) {
    sessionDurationByDate(session).forEach((duration: number, date: string) => {
      const current: number | undefined = result.get(date);
      result.set(date, (current === undefined ? 0 : current) + duration);
    });
  }
  return result;
}

/** 上游 List<ReadRecordSession>.wordsByStartDate() */
function wordsByStartDate(sessions: ReadRecordSession[]): Map<string, number> {
  const result: Map<string, number> = new Map<string, number>();
  for (const session of sessions) {
    const date: string = toDateString(session.startTime);
    const current: number | undefined = result.get(date);
    result.set(date, (current === undefined ? 0 : current) + session.words);
  }
  return result;
}

/** 上游 ReadRecordSession.boundsOnDate(date)：返回 [segmentStart, segmentEnd]，不重叠返回 null */
function boundsOnDate(session: ReadRecordSession, date: string): number[] | null {
  const dayStart: number = dayStartMillis(date);
  const dayEnd: number = nextDayStartMillis(date);
  const segmentStart: number = Math.max(session.startTime, dayStart);
  const segmentEnd: number = Math.min(session.endTime, dayEnd);
  if (segmentStart < segmentEnd) return [segmentStart, segmentEnd];
  return null;
}

/** 上游 minPositive(left, right) */
function minPositive(left: number, right: number): number {
  if (left <= 0) return right;
  if (right <= 0) return left;
  return Math.min(left, right);
}

/** 上游 BookMatchKey.authorCompatible：任一方为空视为可能同作品 */
function authorCompatible(left: string, right: string): boolean {
  return left.length === 0 || right.length === 0 || left === right;
}

function recordKey(deviceId: string, bookName: string, bookAuthor: string): string {
  return deviceId + KEY_SEPARATOR + bookName + KEY_SEPARATOR + bookAuthor;
}

/** getAllSessions 的去重键：含 bookUrl（上游 distinctBy 的口径） */
function sessionDeviceKey(session: ReadRecordSession): string {
  return session.bookName + KEY_SEPARATOR + session.bookAuthor + KEY_SEPARATOR + session.bookUrl
    + KEY_SEPARATOR + session.startTime + KEY_SEPARATOR + session.endTime + KEY_SEPARATOR + session.words;
}

/** getBookSessions / getBookCopySessions 的去重键：不含 bookUrl（作品维度/副本内合并口径） */
function sessionBookKey(session: ReadRecordSession): string {
  return session.bookName + KEY_SEPARATOR + session.bookAuthor
    + KEY_SEPARATOR + session.startTime + KEY_SEPARATOR + session.endTime + KEY_SEPARATOR + session.words;
}

function copyRecord(record: ReadRecord, deviceId: string, bookName: string, bookAuthor: string,
                    readTime: number, lastRead: number): ReadRecord {
  const copy = new ReadRecord();
  copy.deviceId = deviceId;
  copy.bookName = bookName;
  copy.bookAuthor = bookAuthor;
  copy.readTime = readTime;
  copy.lastRead = lastRead;
  return copy;
}

function newDetail(deviceId: string, bookName: string, bookAuthor: string, date: string,
                   readTime: number, readWords: number, firstReadTime: number,
                   lastReadTime: number): ReadRecordDetail {
  const detail = new ReadRecordDetail();
  detail.deviceId = deviceId;
  detail.bookName = bookName;
  detail.bookAuthor = bookAuthor;
  detail.date = date;
  detail.readTime = readTime;
  detail.readWords = readWords;
  detail.firstReadTime = firstReadTime;
  detail.lastReadTime = lastReadTime;
  return detail;
}

function copySession(session: ReadRecordSession, deviceId: string, bookName: string,
                     bookAuthor: string): ReadRecordSession {
  const copy = new ReadRecordSession();
  copy.id = session.id;
  copy.deviceId = deviceId;
  copy.bookName = bookName;
  copy.bookAuthor = bookAuthor;
  copy.bookUrl = session.bookUrl;
  copy.startTime = session.startTime;
  copy.endTime = session.endTime;
  copy.words = session.words;
  return copy;
}

export class ReadRecordRepositoryImpl implements ReadRecordRepository {
  private readonly store: relationalStore.RdbStore;
  private readonly dao: ReadRecordDao;
  private readonly bookDao: BookDao;
  private readonly prefs: ReadRecordPreferences;

  constructor(store: relationalStore.RdbStore, bookDao: BookDao, prefs?: ReadRecordPreferences) {
    this.store = store;
    this.dao = new ReadRecordDaoImpl(store);
    this.bookDao = bookDao;
    this.prefs = prefs === undefined ? new InMemoryReadRecordPreferences() : prefs;
  }

  // ================= 统计（case: stats） =================

  async getLatestReadRecords(query: string): Promise<ReadRecord[]> {
    const records: ReadRecord[] = query.trim().length === 0
      ? await this.dao.getAllReadRecordsSortedByLastRead()
      : await this.dao.searchReadRecordsByLastRead(query);
    const groups: Map<string, ReadRecord[]> = new Map<string, ReadRecord[]>();
    for (const record of records) {
      const key: string = recordKey('', record.bookName, record.bookAuthor);
      const bucket: ReadRecord[] | undefined = groups.get(key);
      if (bucket === undefined) groups.set(key, [record]);
      else bucket.push(record);
    }
    const merged: ReadRecord[] = [];
    groups.forEach((sameBook: ReadRecord[]) => {
      let readTime: number = 0;
      let lastRead: number = 0;
      for (const record of sameBook) {
        readTime += record.readTime;
        lastRead = Math.max(lastRead, record.lastRead);
      }
      const first: ReadRecord = sameBook[0];
      merged.push(copyRecord(first, '', first.bookName, first.bookAuthor, readTime, lastRead));
    });
    merged.sort((a: ReadRecord, b: ReadRecord) => b.lastRead - a.lastRead);
    return merged;
  }

  async getAllRecordDetails(query: string): Promise<ReadRecordDetail[]> {
    const details: ReadRecordDetail[] = query.trim().length === 0
      ? await this.dao.getAllDetails()
      : await this.dao.searchDetails(query);
    const groups: Map<string, ReadRecordDetail[]> = new Map<string, ReadRecordDetail[]>();
    for (const detail of details) {
      const key: string = detail.bookName + KEY_SEPARATOR + detail.bookAuthor + KEY_SEPARATOR + detail.date;
      const bucket: ReadRecordDetail[] | undefined = groups.get(key);
      if (bucket === undefined) groups.set(key, [detail]);
      else bucket.push(detail);
    }
    const merged: ReadRecordDetail[] = [];
    groups.forEach((sameDay: ReadRecordDetail[]) => {
      let readTime: number = 0;
      let readWords: number = 0;
      let firstReadTime: number = 0;
      let lastReadTime: number = 0;
      for (const detail of sameDay) {
        readTime += detail.readTime;
        readWords += detail.readWords;
        if (detail.firstReadTime > 0) {
          firstReadTime = firstReadTime <= 0 ? detail.firstReadTime : Math.min(firstReadTime, detail.firstReadTime);
        }
        lastReadTime = Math.max(lastReadTime, detail.lastReadTime);
      }
      const first: ReadRecordDetail = sameDay[0];
      merged.push(newDetail('', first.bookName, first.bookAuthor, first.date,
        readTime, readWords, firstReadTime, lastReadTime));
    });
    merged.sort((a: ReadRecordDetail, b: ReadRecordDetail) => {
      if (a.date !== b.date) return a.date < b.date ? 1 : -1;
      return b.lastReadTime - a.lastReadTime;
    });
    return merged;
  }

  async getAllSessions(): Promise<ReadRecordSession[]> {
    const sessions: ReadRecordSession[] = await this.dao.getAllSessions();
    const seen: Set<string> = new Set<string>();
    const result: ReadRecordSession[] = [];
    for (const session of sessions) {
      const key: string = sessionDeviceKey(session);
      if (seen.has(key)) continue;
      seen.add(key);
      result.push(session);
    }
    return result;
  }

  async getBookSessions(bookName: string, bookAuthor: string): Promise<ReadRecordSession[]> {
    const sessions: ReadRecordSession[] = await this.dao.getAllSessions();
    const seen: Set<string> = new Set<string>();
    const result: ReadRecordSession[] = [];
    for (const session of sessions) {
      if (session.bookName !== bookName || session.bookAuthor !== bookAuthor) continue;
      const key: string = sessionBookKey(session);
      if (seen.has(key)) continue;
      seen.add(key);
      result.push(session);
    }
    return result;
  }

  async getBookCopySessions(bookUrl: string, bookName: string,
                            bookAuthor: string): Promise<ReadRecordSession[]> {
    if (bookUrl.trim().length === 0) return await this.getBookSessions(bookName, bookAuthor);
    const sessions: ReadRecordSession[] = await this.dao.getAllSessions();
    const owned: ReadRecordSession[] = [];
    const unowned: ReadRecordSession[] = [];
    for (const session of sessions) {
      if (session.bookName !== bookName || session.bookAuthor !== bookAuthor) continue;
      if (session.bookUrl === bookUrl) owned.push(session);
      else if (session.bookUrl.trim().length === 0) unowned.push(session);
    }
    const copies: number = await this.countShelfCopies(bookName, bookAuthor);
    const includeUnowned: boolean = unowned.length > 0 && copies <= 1;
    const scoped: ReadRecordSession[] = includeUnowned ? owned.concat(unowned) : owned;
    const seen: Set<string> = new Set<string>();
    const result: ReadRecordSession[] = [];
    for (const session of scoped) {
      const key: string = sessionBookKey(session);
      if (seen.has(key)) continue;
      seen.add(key);
      result.push(session);
    }
    return result;
  }

  async countShelfCopies(bookName: string, bookAuthor: string): Promise<number> {
    const name: string = BookMatchKey.of(bookName);
    if (name.length === 0) return 0;
    const author: string = BookMatchKey.of(bookAuthor);
    const summaries: ShelfBookSummary[] = await this.bookDao.getShelfBookSummaries();
    let count: number = 0;
    for (const candidate of summaries) {
      if (BookMatchKey.of(candidate.name) === name
        && authorCompatible(author, BookMatchKey.of(candidate.author))) {
        count++;
      }
    }
    return count;
  }

  /** 上游 ReadRecordRepository.kt:234-239 getBookCopyReadTime：sessions 求和（endTime - startTime），与 getBookCopySessions 同口径 */
  async getBookCopyReadTime(bookUrl: string, bookName: string, bookAuthor: string): Promise<number> {
    const sessions: ReadRecordSession[] = await this.getBookCopySessions(bookUrl, bookName, bookAuthor);
    let total: number = 0;
    for (const session of sessions) {
      total += session.endTime - session.startTime;
    }
    return total;
  }

  async getBookCopyTimelineDays(bookUrl: string, bookName: string,
                                bookAuthor: string): Promise<ReadRecordTimelineDay[]> {
    const sessions: ReadRecordSession[] = await this.getBookCopySessions(bookUrl, bookName, bookAuthor);
    return ReadRecordRepositoryImpl.toTimelineDays(sessions);
  }

  async getBookReadTime(bookName: string, bookAuthor: string): Promise<number> {
    const total: number | null = await this.dao.getReadTimeFlow(bookName, bookAuthor);
    return total === null ? 0 : total;
  }

  // ================= 写入（case: progress-save） =================

  async saveReadSession(newSession: ReadRecordSession): Promise<void> {
    const enabled: boolean = await this.prefs.getBoolean(KEY_READ_RECORD_ENABLED, true);
    if (!enabled) return;
    if (newSession.endTime <= newSession.startTime) return;
    if (newSession.bookUrl.trim().length > 0) {
      const book: Book | null = await this.bookDao.getBook(newSession.bookUrl);
      if (book !== null && book.disableReadRecord === true) return;
    }
    const normalized: ReadRecordSession = copySession(newSession,
      newSession.deviceId,
      ReadRecordIdentity.bookName(newSession.bookName),
      ReadRecordIdentity.author(newSession.bookAuthor));
    this.store.beginTransaction();
    try {
      if (normalized.bookAuthor.trim().length > 0
        && !(await this.hasKeepAliasDecision(normalized.bookName, normalized.bookAuthor))) {
        const unknownAuthorRecord: ReadRecord | null =
          await this.dao.getReadRecord(normalized.deviceId, normalized.bookName, '');
        if (unknownAuthorRecord !== null) {
          const target: ReadRecord = new ReadRecord();
          target.deviceId = normalized.deviceId;
          target.bookName = normalized.bookName;
          target.bookAuthor = normalized.bookAuthor;
          await this.mergeIndependentReadRecords(target, [unknownAuthorRecord]);
        }
      }
      const existingSession: ReadRecordSession | null = await this.dao.getSession(
        normalized.deviceId, normalized.bookName, normalized.bookAuthor, normalized.bookUrl,
        normalized.startTime, normalized.endTime, normalized.words);
      if (existingSession !== null) {
        this.store.commit();
        return;
      }
      const segmentDuration: number = normalized.endTime - normalized.startTime;
      await this.dao.insertSession(normalized);
      const durations: Map<string, number> = sessionDurationByDate(normalized);
      const startDate: string = toDateString(normalized.startTime);
      // 上游 forEach 体是挂起调用：本端改成 entries 顺序 await，保持写入顺序一致
      for (const entry of Array.from(durations.entries())) {
        const date: string = entry[0];
        const duration: number = entry[1];
        await this.updateReadRecordDetail(normalized, duration, date === startDate ? normalized.words : 0, date);
      }
      await this.updateReadRecord(normalized, segmentDuration);
      this.store.commit();
    } catch (err) {
      this.rollbackQuietly();
      throw err as Error;
    }
  }

  private async hasKeepAliasDecision(bookName: string, bookAuthor: string): Promise<boolean> {
    const key: string = ReadRecordIdentity.key(bookName, bookAuthor);
    const stored: string = await this.prefs.getString(KEY_ALIAS_DECISIONS, '');
    for (const line of stored.split('\n')) {
      const action: ReadRecordAliasAction | null = ReadRecordAliasDecision.decode(line, key);
      if (action === ReadRecordAliasAction.KEEP) return true;
    }
    return false;
  }

  private async updateReadRecord(session: ReadRecordSession, durationDelta: number): Promise<void> {
    if (durationDelta <= 0) return;
    const existing: ReadRecord | null =
      await this.dao.getReadRecord(session.deviceId, session.bookName, session.bookAuthor);
    if (existing !== null) {
      existing.readTime = existing.readTime + durationDelta;
      existing.lastRead = session.endTime;
      await this.dao.update(existing);
    } else {
      await this.dao.insert(copyRecord(new ReadRecord(),
        session.deviceId, session.bookName, session.bookAuthor, durationDelta, session.endTime));
    }
  }

  private async updateReadRecordDetail(session: ReadRecordSession, durationDelta: number,
                                       wordsDelta: number, dateString: string): Promise<void> {
    if (durationDelta <= 0 && wordsDelta <= 0) return;
    const bounds: number[] | null = boundsOnDate(session, dateString);
    if (bounds === null) return;
    const segmentStart: number = bounds[0];
    const segmentEnd: number = bounds[1];
    const existing: ReadRecordDetail | null = await this.dao.getDetail(
      session.deviceId, session.bookName, session.bookAuthor, dateString);
    if (existing !== null) {
      existing.readTime = existing.readTime + durationDelta;
      existing.readWords = existing.readWords + wordsDelta;
      existing.firstReadTime = minPositive(existing.firstReadTime, segmentStart);
      existing.lastReadTime = Math.max(existing.lastReadTime, segmentEnd);
      await this.dao.insertDetail(existing);
    } else {
      await this.dao.insertDetail(newDetail(session.deviceId, session.bookName, session.bookAuthor,
        dateString, durationDelta, wordsDelta, segmentStart, segmentEnd));
    }
  }

  // ================= 删除（case: delete） =================

  async deleteDetail(detail: ReadRecordDetail): Promise<boolean> {
    this.store.beginTransaction();
    try {
      const allDetails: ReadRecordDetail[] = await this.dao.allDetail();
      let existed: boolean = false;
      for (const candidate of allDetails) {
        if (candidate.bookName === detail.bookName && candidate.bookAuthor === detail.bookAuthor
          && candidate.date === detail.date) {
          existed = true;
          break;
        }
      }
      const deviceIds: Set<string> = new Set<string>();
      const allSessions: ReadRecordSession[] = await this.dao.allSession();
      for (const session of allSessions) {
        if (session.bookName === detail.bookName && session.bookAuthor === detail.bookAuthor
          && toDateString(session.startTime) === detail.date) {
          deviceIds.add(session.deviceId);
        }
      }
      const namedRecords: ReadRecord[] =
        await this.dao.getReadRecordsByName(detail.bookName, detail.bookAuthor);
      for (const record of namedRecords) deviceIds.add(record.deviceId);
      const legacyReadTimes: Map<string, number> = new Map<string, number>();
      for (const deviceId of Array.from(deviceIds.values())) {
        const record: ReadRecord | null =
          await this.dao.getReadRecord(deviceId, detail.bookName, detail.bookAuthor);
        const sessions: ReadRecordSession[] =
          await this.dao.getSessionsByBook(deviceId, detail.bookName, detail.bookAuthor);
        let sessionTime: number = 0;
        for (const session of sessions) sessionTime += session.endTime - session.startTime;
        legacyReadTimes.set(deviceId, Math.max(0, (record === null ? 0 : record.readTime) - sessionTime));
      }
      await this.dao.deleteDetailByNameAndDate(detail.bookName, detail.bookAuthor, detail.date);
      for (const deviceId of Array.from(deviceIds.values())) {
        await this.dao.deleteSessionsByBookAndDate(deviceId, detail.bookName, detail.bookAuthor, detail.date);
        const legacy: number | undefined = legacyReadTimes.get(deviceId);
        await this.updateReadRecordTotal(deviceId, detail.bookName, detail.bookAuthor,
          legacy === undefined ? 0 : legacy);
      }
      this.store.commit();
      return existed;
    } catch (err) {
      this.rollbackQuietly();
      throw err as Error;
    }
  }

  async deleteSession(requestedSession: ReadRecordSession): Promise<boolean> {
    this.store.beginTransaction();
    try {
      const allSessions: ReadRecordSession[] = await this.dao.allSession();
      let session: ReadRecordSession | null = null;
      if (requestedSession.id > 0) {
        for (const candidate of allSessions) {
          if (candidate.id === requestedSession.id) {
            session = candidate;
            break;
          }
        }
      } else {
        for (const candidate of allSessions) {
          if (candidate.bookName === requestedSession.bookName
            && candidate.bookAuthor === requestedSession.bookAuthor
            && candidate.startTime === requestedSession.startTime
            && candidate.endTime === requestedSession.endTime
            && candidate.words === requestedSession.words) {
            session = candidate;
            break;
          }
        }
      }
      if (session === null) {
        this.store.commit();
        return false;
      }
      const sessionDate: string = toDateString(session.startTime);
      const daySessions: ReadRecordSession[] = [];
      for (const candidate of allSessions) {
        if (candidate.bookName === session.bookName && candidate.bookAuthor === session.bookAuthor
          && toDateString(candidate.startTime) === sessionDate) {
          daySessions.push(candidate);
        }
      }
      daySessions.sort((a: ReadRecordSession, b: ReadRecordSession) => a.startTime - b.startTime);
      const groups: ReadRecordSession[][] = [];
      for (const current of daySessions) {
        const lastGroup: ReadRecordSession[] | undefined =
          groups.length === 0 ? undefined : groups[groups.length - 1];
        const previous: ReadRecordSession | undefined =
          lastGroup === undefined ? undefined : lastGroup[lastGroup.length - 1];
        if (previous !== undefined && lastGroup !== undefined
          && current.startTime - previous.endTime <= CONTINUOUS_READ_SESSION_GAP_MILLIS) {
          lastGroup.push(current);
        } else {
          groups.push([current]);
        }
      }
      let sessionGroup: ReadRecordSession[] = [];
      for (const group of groups) {
        let hit: boolean = false;
        for (const candidate of group) {
          if (candidate.id === session.id) {
            hit = true;
            break;
          }
        }
        if (hit) {
          sessionGroup = group;
          break;
        }
      }
      if (sessionGroup.length === 0) {
        for (const group of groups) {
          let hit: boolean = false;
          for (const candidate of group) {
            if (candidate.startTime === session.startTime && candidate.endTime === session.endTime
              && candidate.words === session.words) {
              hit = true;
              break;
            }
          }
          if (hit) {
            sessionGroup = group;
            break;
          }
        }
      }
      const deviceIds: Set<string> = new Set<string>();
      for (const member of sessionGroup) deviceIds.add(member.deviceId);
      const legacyReadTimes: Map<string, number> = new Map<string, number>();
      for (const deviceId of Array.from(deviceIds.values())) {
        const record: ReadRecord | null =
          await this.dao.getReadRecord(deviceId, session.bookName, session.bookAuthor);
        const sessions: ReadRecordSession[] =
          await this.dao.getSessionsByBook(deviceId, session.bookName, session.bookAuthor);
        let sessionTime: number = 0;
        for (const item of sessions) sessionTime += item.endTime - item.startTime;
        legacyReadTimes.set(deviceId, Math.max(0, (record === null ? 0 : record.readTime) - sessionTime));
      }
      const detailsBeforeDelete: Map<string, ReadRecordDetail[]> = new Map<string, ReadRecordDetail[]>();
      const sessionsBeforeDelete: Map<string, ReadRecordSession[]> = new Map<string, ReadRecordSession[]>();
      for (const deviceId of Array.from(deviceIds.values())) {
        detailsBeforeDelete.set(deviceId,
          await this.dao.getDetailsByBook(deviceId, session.bookName, session.bookAuthor));
        sessionsBeforeDelete.set(deviceId,
          await this.dao.getSessionsByBook(deviceId, session.bookName, session.bookAuthor));
      }
      for (const member of sessionGroup) await this.dao.deleteSession(member);
      for (const deviceId of Array.from(deviceIds.values())) {
        const detailList: ReadRecordDetail[] | undefined = detailsBeforeDelete.get(deviceId);
        const sessionList: ReadRecordSession[] | undefined = sessionsBeforeDelete.get(deviceId);
        await this.rebuildDetailsAfterSessionMutation(deviceId, session.bookName, session.bookAuthor,
          sessionList === undefined ? [] : sessionList, detailList === undefined ? [] : detailList);
        const legacy: number | undefined = legacyReadTimes.get(deviceId);
        await this.updateReadRecordTotal(deviceId, session.bookName, session.bookAuthor,
          legacy === undefined ? 0 : legacy);
      }
      this.store.commit();
      return sessionGroup.length > 0;
    } catch (err) {
      this.rollbackQuietly();
      throw err as Error;
    }
  }

  private async rebuildDetailsAfterSessionMutation(deviceId: string, bookName: string, bookAuthor: string,
                                                   oldSessions: ReadRecordSession[],
                                                   oldDetails: ReadRecordDetail[]): Promise<void> {
    const newSessions: ReadRecordSession[] = await this.dao.getSessionsByBook(deviceId, bookName, bookAuthor);
    const oldDurations: Map<string, number> = listDurationByDate(oldSessions);
    const newDurations: Map<string, number> = listDurationByDate(newSessions);
    const oldWords: Map<string, number> = wordsByStartDate(oldSessions);
    const newWords: Map<string, number> = wordsByStartDate(newSessions);
    const detailsByDate: Map<string, ReadRecordDetail> = new Map<string, ReadRecordDetail>();
    for (const detail of oldDetails) detailsByDate.set(detail.date, detail);
    const dates: Set<string> = new Set<string>();
    oldDurations.forEach((value: number, key: string) => dates.add(key));
    newDurations.forEach((value: number, key: string) => dates.add(key));
    for (const detail of oldDetails) dates.add(detail.date);
    for (const date of Array.from(dates.values())) {
      const oldDetail: ReadRecordDetail | undefined = detailsByDate.get(date);
      const oldDuration: number | undefined = oldDurations.get(date);
      const oldWordsOnDate: number | undefined = oldWords.get(date);
      const legacyTime: number = Math.max(0,
        (oldDetail === undefined ? 0 : oldDetail.readTime) - (oldDuration === undefined ? 0 : oldDuration));
      const legacyWords: number = Math.max(0,
        (oldDetail === undefined ? 0 : oldDetail.readWords) - (oldWordsOnDate === undefined ? 0 : oldWordsOnDate));
      const newDuration: number | undefined = newDurations.get(date);
      const newWordsOnDate: number | undefined = newWords.get(date);
      const readTime: number = legacyTime + (newDuration === undefined ? 0 : newDuration);
      const readWords: number = legacyWords + (newWordsOnDate === undefined ? 0 : newWordsOnDate);
      if (readTime <= 0 && readWords <= 0) {
        if (oldDetail !== undefined) await this.dao.deleteDetail(oldDetail);
      } else {
        let firstReadTime: number = 0;
        let lastReadTime: number = 0;
        for (const session of newSessions) {
          const bounds: number[] | null = boundsOnDate(session, date);
          if (bounds === null) continue;
          if (firstReadTime === 0 || bounds[0] < firstReadTime) firstReadTime = bounds[0];
          if (bounds[1] > lastReadTime) lastReadTime = bounds[1];
        }
        if (firstReadTime === 0) firstReadTime = oldDetail === undefined ? 0 : oldDetail.firstReadTime;
        if (lastReadTime === 0) lastReadTime = oldDetail === undefined ? 0 : oldDetail.lastReadTime;
        const detail: ReadRecordDetail = oldDetail === undefined
          ? newDetail(deviceId, bookName, bookAuthor, date, readTime, readWords, firstReadTime, lastReadTime)
          : newDetail(deviceId, bookName, bookAuthor, oldDetail.date, readTime, readWords,
            firstReadTime, lastReadTime);
        await this.dao.insertDetail(detail);
      }
    }
  }

  private async updateReadRecordTotal(deviceId: string, bookName: string, bookAuthor: string,
                                      legacyReadTime: number = 0): Promise<void> {
    const remaining: ReadRecordSession[] = await this.dao.getSessionsByBook(deviceId, bookName, bookAuthor);
    const existing: ReadRecord | null = await this.dao.getReadRecord(deviceId, bookName, bookAuthor);
    let sessionTime: number = 0;
    let lastSessionEnd: number = 0;
    for (const session of remaining) {
      sessionTime += session.endTime - session.startTime;
      lastSessionEnd = Math.max(lastSessionEnd, session.endTime);
    }
    if (remaining.length === 0 && legacyReadTime <= 0) {
      if (existing !== null) await this.dao.deleteReadRecord(existing);
      return;
    }
    const totalTime: number = ReadRecordTimeTotals.total(sessionTime, legacyReadTime);
    const lastRead: number = remaining.length === 0
      ? (existing === null ? 0 : existing.lastRead) : lastSessionEnd;
    if (existing === null) {
      await this.dao.insert(copyRecord(new ReadRecord(), deviceId, bookName, bookAuthor, totalTime, lastRead));
    } else {
      existing.readTime = totalTime;
      existing.lastRead = lastRead;
      await this.dao.update(existing);
    }
  }

  async deleteReadRecord(record: ReadRecord): Promise<boolean> {
    this.store.beginTransaction();
    try {
      const records: ReadRecord[] = await this.dao.all();
      let existed: boolean = false;
      for (const candidate of records) {
        if (candidate.bookName === record.bookName && candidate.bookAuthor === record.bookAuthor) {
          existed = true;
          break;
        }
      }
      await this.dao.deleteByName(record.bookName, record.bookAuthor);
      await this.dao.deleteDetailByName(record.bookName, record.bookAuthor);
      await this.dao.deleteSessionByName(record.bookName, record.bookAuthor);
      this.store.commit();
      return existed;
    } catch (err) {
      this.rollbackQuietly();
      throw err as Error;
    }
  }

  async clearReadRecords(): Promise<boolean> {
    this.store.beginTransaction();
    try {
      const records: ReadRecord[] = await this.dao.all();
      const details: ReadRecordDetail[] = await this.dao.allDetail();
      const sessions: ReadRecordSession[] = await this.dao.allSession();
      const existed: boolean = records.length > 0 || details.length > 0 || sessions.length > 0;
      await this.dao.clearSessions();
      await this.dao.clearDetails();
      await this.dao.clear();
      this.store.commit();
      return existed;
    } catch (err) {
      this.rollbackQuietly();
      throw err as Error;
    }
  }

  // ================= 合并（case: progress-save / repair） =================

  async mergeIndependentReadRecordsInto(targetRecord: ReadRecord,
                                        sourceRecords: ReadRecord[]): Promise<boolean> {
    this.store.beginTransaction();
    try {
      const merged: boolean = await this.mergeIndependentReadRecords(targetRecord, sourceRecords);
      this.store.commit();
      return merged;
    } catch (err) {
      this.rollbackQuietly();
      throw err as Error;
    }
  }

  private async mergeIndependentReadRecords(targetRecord: ReadRecord,
                                            sourceRecords: ReadRecord[]): Promise<boolean> {
    let resolvedTarget: ReadRecord | null;
    if (targetRecord.deviceId.trim().length === 0) {
      const named: ReadRecord[] =
        await this.dao.getReadRecordsByName(targetRecord.bookName, targetRecord.bookAuthor);
      resolvedTarget = null;
      for (const candidate of named) {
        if (resolvedTarget === null || candidate.lastRead > resolvedTarget.lastRead) resolvedTarget = candidate;
      }
    } else {
      resolvedTarget = await this.dao.getReadRecord(targetRecord.deviceId,
        targetRecord.bookName, targetRecord.bookAuthor);
    }
    let targetDeviceId: string = targetRecord.deviceId;
    if (resolvedTarget !== null) {
      targetDeviceId = resolvedTarget.deviceId;
    } else if (targetDeviceId.trim().length === 0) {
      targetDeviceId = sourceRecords.length > 0 ? sourceRecords[0].deviceId : '';
      if (targetDeviceId.trim().length === 0) return false;
    }
    const target: ReadRecord = resolvedTarget !== null
      ? resolvedTarget
      : copyRecord(targetRecord, targetDeviceId, targetRecord.bookName, targetRecord.bookAuthor, 0, targetRecord.lastRead);
    const sources: ReadRecord[] = [];
    const seenSources: Set<string> = new Set<string>();
    for (const source of sourceRecords) {
      const row: ReadRecord | null =
        await this.dao.getReadRecord(source.deviceId, source.bookName, source.bookAuthor);
      if (row === null) continue;
      const key: string = recordKey(row.deviceId, row.bookName, row.bookAuthor);
      if (seenSources.has(key)) continue;
      seenSources.add(key);
      if (row.deviceId === targetDeviceId && row.bookName === target.bookName
        && row.bookAuthor === target.bookAuthor) continue;
      sources.push(row);
    }
    if (sources.length === 0) return false;

    const targetSessions: ReadRecordSession[] =
      await this.dao.getSessionsByBook(targetDeviceId, target.bookName, target.bookAuthor);
    const targetDetails: ReadRecordDetail[] =
      await this.dao.getDetailsByBook(targetDeviceId, target.bookName, target.bookAuthor);
    const sourceSessions: Map<string, ReadRecordSession[]> = new Map<string, ReadRecordSession[]>();
    const sourceDetails: Map<string, ReadRecordDetail[]> = new Map<string, ReadRecordDetail[]>();
    for (const source of sources) {
      const key: string = recordKey(source.deviceId, source.bookName, source.bookAuthor);
      sourceSessions.set(key, await this.dao.getSessionsByBook(source.deviceId, source.bookName, source.bookAuthor));
      sourceDetails.set(key, await this.dao.getDetailsByBook(source.deviceId, source.bookName, source.bookAuthor));
    }
    let targetSessionTime: number = 0;
    for (const session of targetSessions) targetSessionTime += session.endTime - session.startTime;
    const targetLegacy: number = ReadRecordTimeTotals.legacy(target.readTime, targetSessionTime);
    let sourceLegacy: number = 0;
    let lastReadMax: number = target.lastRead;
    for (const source of sources) {
      const key: string = recordKey(source.deviceId, source.bookName, source.bookAuthor);
      const sessions: ReadRecordSession[] | undefined = sourceSessions.get(key);
      let sessionTime: number = 0;
      if (sessions !== undefined) {
        for (const session of sessions) sessionTime += session.endTime - session.startTime;
      }
      sourceLegacy += ReadRecordTimeTotals.legacy(source.readTime, sessionTime);
      lastReadMax = Math.max(lastReadMax, source.lastRead);
    }

    await this.rebuildMergedDetails(target, targetDetails, targetSessions, sources, sourceDetails, sourceSessions);
    for (const source of sources) {
      const key: string = recordKey(source.deviceId, source.bookName, source.bookAuthor);
      const sessions: ReadRecordSession[] | undefined = sourceSessions.get(key);
      if (sessions !== undefined) {
        for (const session of sessions) {
          await this.dao.updateSession(copySession(session, targetDeviceId, target.bookName, target.bookAuthor));
        }
      }
      await this.dao.deleteReadRecord(source);
    }
    await this.dao.deleteDuplicateSessionsByBook(targetDeviceId, target.bookName, target.bookAuthor);
    await this.dao.insert(copyRecord(target, targetDeviceId, target.bookName, target.bookAuthor,
      target.readTime, lastReadMax));
    await this.updateReadRecordTotal(targetDeviceId, target.bookName, target.bookAuthor,
      targetLegacy + sourceLegacy);
    return true;
  }

  private async rebuildMergedDetails(target: ReadRecord, targetDetails: ReadRecordDetail[],
                                     targetSessions: ReadRecordSession[], sources: ReadRecord[],
                                     sourceDetails: Map<string, ReadRecordDetail[]>,
                                     sourceSessions: Map<string, ReadRecordSession[]>): Promise<void> {
    const allDetails: ReadRecordDetail[] = targetDetails.slice();
    sourceDetails.forEach((rows: ReadRecordDetail[]) => {
      for (const row of rows) allDetails.push(row);
    });
    const originalSessions: ReadRecordSession[] = targetSessions.slice();
    sourceSessions.forEach((rows: ReadRecordSession[]) => {
      for (const row of rows) originalSessions.push(row);
    });
    const durationsByRecord: Map<string, Map<string, number>> = new Map<string, Map<string, number>>();
    const wordsByRecord: Map<string, Map<string, number>> = new Map<string, Map<string, number>>();
    const sessionsByRecord: Map<string, ReadRecordSession[]> = new Map<string, ReadRecordSession[]>();
    for (const session of originalSessions) {
      const key: string = recordKey(session.deviceId, session.bookName, session.bookAuthor);
      const bucket: ReadRecordSession[] | undefined = sessionsByRecord.get(key);
      if (bucket === undefined) sessionsByRecord.set(key, [session]);
      else bucket.push(session);
    }
    sessionsByRecord.forEach((rows: ReadRecordSession[], key: string) => {
      durationsByRecord.set(key, listDurationByDate(rows));
      wordsByRecord.set(key, wordsByStartDate(rows));
    });
    const seenSession: Set<string> = new Set<string>();
    const normalizedSessions: ReadRecordSession[] = [];
    for (const session of originalSessions) {
      const normalized: ReadRecordSession = copySession(session, target.deviceId, target.bookName, target.bookAuthor);
      const key: string = sessionBookKey(normalized);
      if (seenSession.has(key)) continue;
      seenSession.add(key);
      normalizedSessions.push(normalized);
    }
    const sessionsByDate: Map<string, ReadRecordSession[]> = new Map<string, ReadRecordSession[]>();
    for (const session of normalizedSessions) {
      sessionDurationByDate(session).forEach((duration: number, date: string) => {
        const bucket: ReadRecordSession[] | undefined = sessionsByDate.get(date);
        if (bucket === undefined) sessionsByDate.set(date, [session]);
        else bucket.push(session);
      });
    }
    const detailsByDate: Map<string, ReadRecordDetail[]> = new Map<string, ReadRecordDetail[]>();
    for (const detail of allDetails) {
      const bucket: ReadRecordDetail[] | undefined = detailsByDate.get(detail.date);
      if (bucket === undefined) detailsByDate.set(detail.date, [detail]);
      else bucket.push(detail);
    }
    await this.dao.deleteDetailsByBook(target.deviceId, target.bookName, target.bookAuthor);
    for (const source of sources) {
      await this.dao.deleteDetailsByBook(source.deviceId, source.bookName, source.bookAuthor);
    }
    const dates: Set<string> = new Set<string>();
    sessionsByDate.forEach((value: ReadRecordSession[], key: string) => dates.add(key));
    detailsByDate.forEach((value: ReadRecordDetail[], key: string) => dates.add(key));
    for (const date of Array.from(dates.values())) {
      const sessions: ReadRecordSession[] | undefined = sessionsByDate.get(date);
      const details: ReadRecordDetail[] | undefined = detailsByDate.get(date);
      const daySessions: ReadRecordSession[] = sessions === undefined ? [] : sessions;
      const dayDetails: ReadRecordDetail[] = details === undefined ? [] : details;
      let legacyTime: number = 0;
      for (const detail of dayDetails) {
        const key: string = recordKey(detail.deviceId, detail.bookName, detail.bookAuthor);
        const durations: Map<string, number> | undefined = durationsByRecord.get(key);
        const duration: number | undefined = durations === undefined ? undefined : durations.get(date);
        legacyTime += ReadRecordTimeTotals.legacy(detail.readTime, duration === undefined ? 0 : duration);
      }
      let legacyWords: number = 0;
      for (const detail of dayDetails) {
        const key: string = recordKey(detail.deviceId, detail.bookName, detail.bookAuthor);
        const words: Map<string, number> | undefined = wordsByRecord.get(key);
        const sessionWords: number | undefined = words === undefined ? undefined : words.get(date);
        legacyWords += Math.max(0, detail.readWords - (sessionWords === undefined ? 0 : sessionWords));
      }
      let sessionTime: number = 0;
      for (const session of daySessions) {
        const durations: Map<string, number> = sessionDurationByDate(session);
        const duration: number | undefined = durations.get(date);
        sessionTime += duration === undefined ? 0 : duration;
      }
      let sessionWords: number = 0;
      for (const session of daySessions) {
        if (toDateString(session.startTime) === date) sessionWords += session.words;
      }
      const readTime: number = sessionTime + legacyTime;
      const readWords: number = sessionWords + legacyWords;
      if (readTime > 0 || readWords > 0) {
        let firstReadTime: number = 0;
        for (const detail of dayDetails) {
          if (detail.firstReadTime > 0 && (firstReadTime === 0 || detail.firstReadTime < firstReadTime)) {
            firstReadTime = detail.firstReadTime;
          }
        }
        for (const session of daySessions) {
          if (session.startTime > 0 && (firstReadTime === 0 || session.startTime < firstReadTime)) {
            firstReadTime = session.startTime;
          }
        }
        let lastReadTime: number = 0;
        for (const detail of dayDetails) lastReadTime = Math.max(lastReadTime, detail.lastReadTime);
        for (const session of daySessions) lastReadTime = Math.max(lastReadTime, session.endTime);
        await this.dao.insertDetail(newDetail(target.deviceId, target.bookName, target.bookAuthor,
          date, readTime, readWords, firstReadTime, lastReadTime));
      }
    }
  }

  // ================= 修复（case: repair） =================

  async repairDuplicateSessions(): Promise<number> {
    this.store.beginTransaction();
    try {
      const sessionsBefore: ReadRecordSession[] = await this.dao.allSession();
      const recordsBefore: ReadRecord[] = await this.dao.all();
      const detailsBefore: ReadRecordDetail[] = await this.dao.allDetail();
      const recordsByKey: Map<string, ReadRecord> = new Map<string, ReadRecord>();
      for (const record of recordsBefore) {
        recordsByKey.set(recordKey(record.deviceId, record.bookName, record.bookAuthor), record);
      }
      const detailsByKey: Map<string, ReadRecordDetail[]> = new Map<string, ReadRecordDetail[]>();
      for (const detail of detailsBefore) {
        const key: string = recordKey(detail.deviceId, detail.bookName, detail.bookAuthor);
        const bucket: ReadRecordDetail[] | undefined = detailsByKey.get(key);
        if (bucket === undefined) detailsByKey.set(key, [detail]);
        else bucket.push(detail);
      }
      const affectedKeys: Set<string> = new Set<string>();
      for (const session of sessionsBefore) {
        affectedKeys.add(recordKey(session.deviceId, session.bookName, session.bookAuthor));
      }
      await this.dao.deleteDuplicateSessions();
      for (const key of Array.from(affectedKeys.values())) {
        const parts: string[] = key.split(KEY_SEPARATOR);
        const deviceId: string = parts[0];
        const bookName: string = parts[1];
        const bookAuthor: string = parts[2];
        const oldSessions: ReadRecordSession[] = [];
        for (const session of sessionsBefore) {
          if (session.deviceId === deviceId && session.bookName === bookName
            && session.bookAuthor === bookAuthor) {
            oldSessions.push(session);
          }
        }
        const record: ReadRecord | undefined = recordsByKey.get(key);
        let sessionTime: number = 0;
        for (const session of oldSessions) sessionTime += session.endTime - session.startTime;
        const legacyReadTime: number = record === undefined
          ? 0 : ReadRecordTimeTotals.legacy(record.readTime, sessionTime);
        await this.updateReadRecordTotal(deviceId, bookName, bookAuthor, legacyReadTime);
        const details: ReadRecordDetail[] | undefined = detailsByKey.get(key);
        await this.rebuildDetailsAfterSessionRepair(deviceId, bookName, bookAuthor, oldSessions,
          details === undefined ? [] : details);
      }
      const sessionsAfter: ReadRecordSession[] = await this.dao.allSession();
      this.store.commit();
      return sessionsBefore.length - sessionsAfter.length;
    } catch (err) {
      this.rollbackQuietly();
      throw err as Error;
    }
  }

  /**
   * 上游 `reassignBookReadSessions`（ReadRecordRepository.kt:264）：副本迁移/换源后把旧副本名下的
   * 阅读时段整体改挂到目标副本。只为「同一段历史换了一个副本」服务：会话平移 + 重算，绝不做 sum 合并。
   *
   * 事务：上游要求「调用方必须已经处于事务中」，本方法不自开事务——换源先删旧书再插新书，会话必须同生共死；
   * 调用方放在 `AppDatabase.withTransaction` 里（见 ui/book/info/ChangeSourcePorts.ets 的装配）。
   * 单独调用时每条语句各自提交，不具备原子性。
   */
  async reassignBookReadSessions(oldBook: Book, newBook: Book): Promise<void> {
    if (oldBook.bookUrl === newBook.bookUrl) {
      return;
    }
    const oldName: string = ReadRecordIdentity.bookName(oldBook.name);
    const oldAuthor: string = ReadRecordIdentity.author(oldBook.author);
    const newName: string = ReadRecordIdentity.bookName(newBook.name);
    const newAuthor: string = ReadRecordIdentity.author(newBook.author);
    const oldUrlSessions: ReadRecordSession[] = await this.dao.getSessionsByBookUrl(oldBook.bookUrl);
    const deviceIds: string[] = [];
    for (const session of oldUrlSessions) {
      if (deviceIds.indexOf(session.deviceId) < 0) {
        deviceIds.push(session.deviceId);
      }
    }
    // 书名作者不变时，会话改挂只换了副本归属，作品维度的聚合完全不变，无需重算明细。
    const sameIdentity: boolean = oldName === newName && oldAuthor === newAuthor;
    // 明细里已计入旧会话的时间只能靠改挂前的快照还原，因此必须在 UPDATE 前取数。
    const oldKeySessions: Map<string, ReadRecordSession[]> = new Map<string, ReadRecordSession[]>();
    const oldKeyDetails: Map<string, ReadRecordDetail[]> = new Map<string, ReadRecordDetail[]>();
    const newKeySessions: Map<string, ReadRecordSession[]> = new Map<string, ReadRecordSession[]>();
    const newKeyDetails: Map<string, ReadRecordDetail[]> = new Map<string, ReadRecordDetail[]>();
    const oldKeyRecords: Map<string, ReadRecord> = new Map<string, ReadRecord>();
    const newKeyRecords: Map<string, ReadRecord> = new Map<string, ReadRecord>();
    for (const deviceId of deviceIds) {
      oldKeySessions.set(deviceId, await this.dao.getSessionsByBook(deviceId, oldName, oldAuthor));
      oldKeyDetails.set(deviceId, await this.dao.getDetailsByBook(deviceId, oldName, oldAuthor));
      newKeySessions.set(deviceId, await this.dao.getSessionsByBook(deviceId, newName, newAuthor));
      newKeyDetails.set(deviceId, await this.dao.getDetailsByBook(deviceId, newName, newAuthor));
      const oldRecord: ReadRecord | null = await this.dao.getReadRecord(deviceId, oldName, oldAuthor);
      if (oldRecord !== null) {
        oldKeyRecords.set(deviceId, oldRecord);
      }
      const newRecord: ReadRecord | null = await this.dao.getReadRecord(deviceId, newName, newAuthor);
      if (newRecord !== null) {
        newKeyRecords.set(deviceId, newRecord);
      }
    }
    await this.dao.reassignSessionOwnership(oldBook.bookUrl, newBook.bookUrl, newName, newAuthor);
    if (deviceIds.length === 0 || sameIdentity) {
      return;
    }
    for (const deviceId of deviceIds) {
      await this.dao.deleteDuplicateSessionsByBook(deviceId, newName, newAuthor);
      await this.rebuildDetailsAfterSessionRepair(deviceId, oldName, oldAuthor,
        this.listOrEmpty(oldKeySessions, deviceId), this.listOrEmptyDetail(oldKeyDetails, deviceId));
      await this.rebuildDetailsAfterSessionRepair(deviceId, newName, newAuthor,
        this.listOrEmpty(newKeySessions, deviceId), this.listOrEmptyDetail(newKeyDetails, deviceId));
      const oldSessionTime: number = ReadRecordRepositoryImpl.sumDurations(this.listOrEmpty(oldKeySessions, deviceId));
      const newSessionTime: number = ReadRecordRepositoryImpl.sumDurations(this.listOrEmpty(newKeySessions, deviceId));
      const oldRecord: ReadRecord | undefined = oldKeyRecords.get(deviceId);
      const newRecord: ReadRecord | undefined = newKeyRecords.get(deviceId);
      await this.updateReadRecordTotal(deviceId, oldName, oldAuthor,
        ReadRecordTimeTotals.legacy(oldRecord === undefined ? 0 : oldRecord.readTime, oldSessionTime));
      await this.updateReadRecordTotal(deviceId, newName, newAuthor,
        ReadRecordTimeTotals.legacy(newRecord === undefined ? 0 : newRecord.readTime, newSessionTime));
    }
  }

  private listOrEmpty(map: Map<string, ReadRecordSession[]>, deviceId: string): ReadRecordSession[] {
    const value: ReadRecordSession[] | undefined = map.get(deviceId);
    return value === undefined ? [] : value;
  }

  private listOrEmptyDetail(map: Map<string, ReadRecordDetail[]>, deviceId: string): ReadRecordDetail[] {
    const value: ReadRecordDetail[] | undefined = map.get(deviceId);
    return value === undefined ? [] : value;
  }

  private static sumDurations(sessions: ReadRecordSession[]): number {
    let total: number = 0;
    for (const session of sessions) {
      total += session.endTime - session.startTime;
    }
    return total;
  }

  private async rebuildDetailsAfterSessionRepair(deviceId: string, bookName: string, bookAuthor: string,
                                                 oldSessions: ReadRecordSession[],
                                                 oldDetails: ReadRecordDetail[]): Promise<void> {
    const newSessions: ReadRecordSession[] = await this.dao.getSessionsByBook(deviceId, bookName, bookAuthor);
    const oldSessionsByDate: Map<string, number> = listDurationByDate(oldSessions);
    const newSessionsByDate: Map<string, number> = listDurationByDate(newSessions);
    const oldWordsByDate: Map<string, number> = wordsByStartDate(oldSessions);
    const newWordsByDate: Map<string, number> = wordsByStartDate(newSessions);
    const detailsByDate: Map<string, ReadRecordDetail> = new Map<string, ReadRecordDetail>();
    for (const detail of oldDetails) detailsByDate.set(detail.date, detail);
    const dates: Set<string> = new Set<string>();
    oldSessionsByDate.forEach((value: number, key: string) => dates.add(key));
    newSessionsByDate.forEach((value: number, key: string) => dates.add(key));
    detailsByDate.forEach((value: ReadRecordDetail, key: string) => dates.add(key));
    for (const date of Array.from(dates.values())) {
      const oldDetail: ReadRecordDetail | undefined = detailsByDate.get(date);
      const oldSessionTime: number | undefined = oldSessionsByDate.get(date);
      const oldSessionWords: number | undefined = oldWordsByDate.get(date);
      const legacyTime: number = oldDetail === undefined ? 0
        : Math.max(0, oldDetail.readTime - (oldSessionTime === undefined ? 0 : oldSessionTime));
      const legacyWords: number = oldDetail === undefined ? 0
        : Math.max(0, oldDetail.readWords - (oldSessionWords === undefined ? 0 : oldSessionWords));
      const newSessionTime: number | undefined = newSessionsByDate.get(date);
      const newSessionWords: number | undefined = newWordsByDate.get(date);
      const readTime: number = (newSessionTime === undefined ? 0 : newSessionTime) + legacyTime;
      const readWords: number = (newSessionWords === undefined ? 0 : newSessionWords) + legacyWords;
      if (readTime <= 0 && readWords <= 0) {
        if (oldDetail !== undefined) await this.dao.deleteDetail(oldDetail);
      } else {
        let firstReadTime: number = 0;
        let lastReadTime: number = 0;
        for (const session of newSessions) {
          if (toDateString(session.startTime) !== date) continue;
          if (session.startTime > 0 && (firstReadTime === 0 || session.startTime < firstReadTime)) {
            firstReadTime = session.startTime;
          }
          lastReadTime = Math.max(lastReadTime, session.endTime);
        }
        if (oldDetail !== undefined) {
          if (oldDetail.firstReadTime > 0) firstReadTime = minPositive(firstReadTime, oldDetail.firstReadTime);
          lastReadTime = Math.max(lastReadTime, oldDetail.lastReadTime);
        }
        await this.dao.insertDetail(newDetail(deviceId, bookName, bookAuthor, date,
          readTime, readWords, firstReadTime, lastReadTime));
      }
    }
  }

  async repairReadRecordIdentities(): Promise<ReadRecordRepairReport> {
    this.store.beginTransaction();
    try {
      let merged: number = 0;
      let normalized: number = 0;
      let exceptions: number = 0;
      const records: ReadRecord[] = await this.dao.all();
      for (const record of records) {
        const name: string = ReadRecordIdentity.bookName(record.bookName);
        const author: string = ReadRecordIdentity.author(record.bookAuthor);
        if (name !== record.bookName || author !== record.bookAuthor) {
          try {
            const target: ReadRecord = new ReadRecord();
            target.deviceId = record.deviceId;
            target.bookName = name;
            target.bookAuthor = author;
            await this.mergeIndependentReadRecords(target, [record]);
            merged++;
            normalized++;
          } catch (err) {
            exceptions++;
          }
        }
      }
      const details: ReadRecordDetail[] = await this.dao.allDetail();
      for (const detail of details) {
        const normalizedDetail: ReadRecordDetail = newDetail(detail.deviceId,
          ReadRecordIdentity.bookName(detail.bookName), ReadRecordIdentity.author(detail.bookAuthor),
          detail.date, detail.readTime, detail.readWords, detail.firstReadTime, detail.lastReadTime);
        if (normalizedDetail.bookName !== detail.bookName || normalizedDetail.bookAuthor !== detail.bookAuthor) {
          const existing: ReadRecordDetail | null = await this.dao.getDetail(normalizedDetail.deviceId,
            normalizedDetail.bookName, normalizedDetail.bookAuthor, normalizedDetail.date);
          if (existing === null) {
            await this.dao.insertDetail(normalizedDetail);
          } else {
            await this.dao.insertDetail(newDetail(existing.deviceId, existing.bookName, existing.bookAuthor,
              existing.date, existing.readTime + detail.readTime, existing.readWords + detail.readWords,
              minPositive(existing.firstReadTime, detail.firstReadTime),
              Math.max(existing.lastReadTime, detail.lastReadTime)));
          }
          await this.dao.deleteDetail(detail);
        }
      }
      const sessions: ReadRecordSession[] = await this.dao.allSession();
      for (const session of sessions) {
        const normalizedSession: ReadRecordSession = copySession(session, session.deviceId,
          ReadRecordIdentity.bookName(session.bookName), ReadRecordIdentity.author(session.bookAuthor));
        if (normalizedSession.bookName !== session.bookName
          || normalizedSession.bookAuthor !== session.bookAuthor) {
          const collision: ReadRecordSession | null = await this.dao.getSession(normalizedSession.deviceId,
            normalizedSession.bookName, normalizedSession.bookAuthor, normalizedSession.bookUrl,
            normalizedSession.startTime, normalizedSession.endTime, normalizedSession.words);
          if (collision === null) await this.dao.updateSession(normalizedSession);
          else await this.dao.deleteSession(session);
        }
      }
      await this.dao.deleteDuplicateSessions();
      this.store.commit();
      return new ReadRecordRepairReport(merged, exceptions, 0, normalized);
    } catch (err) {
      this.rollbackQuietly();
      throw err as Error;
    }
  }

  async scanReadRecordIssues(): Promise<ReadRecordRepairReport> {
    const records: ReadRecord[] = await this.dao.all();
    const details: ReadRecordDetail[] = await this.dao.allDetail();
    const sessions: ReadRecordSession[] = await this.dao.allSession();
    const seenSessions: Set<string> = new Set<string>();
    let distinctSessions: number = 0;
    for (const session of sessions) {
      const key: string = recordKey(session.deviceId, session.bookName, session.bookAuthor) + KEY_SEPARATOR
        + session.startTime + KEY_SEPARATOR + session.endTime + KEY_SEPARATOR + session.words;
      if (seenSessions.has(key)) continue;
      seenSessions.add(key);
      distinctSessions++;
    }
    const duplicateSessions: number = sessions.length - distinctSessions;
    const seenRecords: Set<string> = new Set<string>();
    let distinctRecords: number = 0;
    let normalizedCount: number = 0;
    for (const record of records) {
      const name: string = ReadRecordIdentity.bookName(record.bookName);
      const author: string = ReadRecordIdentity.author(record.bookAuthor);
      if (name !== record.bookName || author !== record.bookAuthor) normalizedCount++;
      const key: string = record.deviceId + KEY_SEPARATOR + name + KEY_SEPARATOR + author;
      if (seenRecords.has(key)) continue;
      seenRecords.add(key);
      distinctRecords++;
    }
    const duplicateRecords: number = records.length - distinctRecords;
    const seenDetails: Set<string> = new Set<string>();
    let distinctDetails: number = 0;
    for (const detail of details) {
      const key: string = detail.deviceId + KEY_SEPARATOR + ReadRecordIdentity.bookName(detail.bookName)
        + KEY_SEPARATOR + ReadRecordIdentity.author(detail.bookAuthor) + KEY_SEPARATOR + detail.date;
      if (seenDetails.has(key)) continue;
      seenDetails.add(key);
      distinctDetails++;
    }
    const duplicateDetails: number = details.length - distinctDetails;
    return new ReadRecordRepairReport(duplicateRecords + duplicateDetails, 0, duplicateSessions, normalizedCount);
  }

  async reconcileRestoredReadRecordTotals(): Promise<void> {
    this.store.beginTransaction();
    try {
      const records: ReadRecord[] = await this.dao.all();
      for (const record of records) {
        const sessions: ReadRecordSession[] =
          await this.dao.getSessionsByBook(record.deviceId, record.bookName, record.bookAuthor);
        if (sessions.length === 0) continue;
        let sessionTime: number = 0;
        let maxEnd: number = 0;
        for (const session of sessions) {
          sessionTime += session.endTime - session.startTime;
          maxEnd = Math.max(maxEnd, session.endTime);
        }
        record.readTime = Math.max(record.readTime, sessionTime);
        record.lastRead = Math.max(record.lastRead, maxEnd);
        await this.dao.update(record);
      }
      const details: ReadRecordDetail[] = await this.dao.allDetail();
      for (const detail of details) {
        const sessions: ReadRecordSession[] =
          await this.dao.getSessionsByBook(detail.deviceId, detail.bookName, detail.bookAuthor);
        const sessionTime: number | undefined = listDurationByDate(sessions).get(detail.date);
        const sessionWords: number | undefined = wordsByStartDate(sessions).get(detail.date);
        if ((sessionTime === undefined ? 0 : sessionTime) <= 0
          && (sessionWords === undefined ? 0 : sessionWords) <= 0) continue;
        let firstCandidate: number = 0;
        let maxEnd: number = 0;
        for (const session of sessions) {
          if (toDateString(session.startTime) === detail.date) {
            if (session.startTime > 0 && (firstCandidate === 0 || session.startTime < firstCandidate)) {
              firstCandidate = session.startTime;
            }
          }
          maxEnd = Math.max(maxEnd, session.endTime);
        }
        await this.dao.insertDetail(newDetail(detail.deviceId, detail.bookName, detail.bookAuthor, detail.date,
          Math.max(detail.readTime, sessionTime === undefined ? 0 : sessionTime),
          Math.max(detail.readWords, sessionWords === undefined ? 0 : sessionWords),
          minPositive(detail.firstReadTime, firstCandidate),
          Math.max(detail.lastReadTime, maxEnd)));
      }
      this.store.commit();
    } catch (err) {
      this.rollbackQuietly();
      throw err as Error;
    }
  }

  // ================= 内部工具 =================

  private rollbackQuietly(): void {
    try {
      this.store.rollBack();
    } catch (rollbackErr) {
      Logger.error('ReadRecordRepositoryImpl rollback failed: ' + (rollbackErr as Error).message);
    }
  }

  /** 上游 List<ReadRecordSession>.toTimelineDays()：date 倒序，日内 startTime 倒序 */
  private static toTimelineDays(sessions: ReadRecordSession[]): ReadRecordTimelineDay[] {
    const grouped: Map<string, ReadRecordSession[]> = new Map<string, ReadRecordSession[]>();
    for (const session of sessions) {
      const date: string = toDateString(session.startTime);
      const bucket: ReadRecordSession[] | undefined = grouped.get(date);
      if (bucket === undefined) grouped.set(date, [session]);
      else bucket.push(session);
    }
    const dates: string[] = Array.from(grouped.keys());
    dates.sort((a: string, b: string) => (a < b ? 1 : (a > b ? -1 : 0)));
    const days: ReadRecordTimelineDay[] = [];
    for (const date of dates) {
      const daySessions: ReadRecordSession[] | undefined = grouped.get(date);
      const list: ReadRecordSession[] = daySessions === undefined ? [] : daySessions;
      list.sort((a: ReadRecordSession, b: ReadRecordSession) => b.startTime - a.startTime);
      days.push(new ReadRecordTimelineDay(date, list));
    }
    return days;
  }
}
