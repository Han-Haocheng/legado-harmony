import { Book } from '../../../data/entities/Book';
import { ReadRecord } from '../../../data/entities/ReadRecord';
import { ReadRecordDetail } from '../../../data/entities/ReadRecordDetail';
import { ReadRecordSession } from '../../../data/entities/ReadRecordSession';
import { AppModule } from '../../../di/AppModule';
import { AppConfigStore } from '../../../help/config/AppConfigStore';
import { compatDsBoolean, compatDsString } from '../../../help/config/ConfigPrefs';
import { LocalPreferenceKeys } from '../../../constant/LocalPreferenceKeys';
import { Logger } from '../../../utils/AppLog';
import { DisplayMode, ReadRecordDate, ReadRecordRepairReport } from './ReadRecordModels';

/**
 * 阅读记录的数据端口 + 当前鸿蒙端的兜底实现。
 *
 * 上游数据层是 data/repository/ReadRecordRepository.kt（约 700 行）+ data/dao/ReadRecordDao.kt，
 * 依赖三张表：readRecord（按书汇总）、readRecordDetail（按日明细）、readRecordSession（阅读时段）。
 * 鸿蒙端这三张表的实体已在 data/entities 落好，但 ReadRecordDao / ReadRecordRepository 尚未移植
 *（见 docs/dev/harmony-data-layer-port.md 的「缺」列表：ReadRecordDao 需要先补投影类型）。
 *
 * 因此本页先把上游的读写契约收成一个端口（下面 interface），当前实现 ReadRecordBookSource
 * 只使用**真实可用的书籍数据**：
 *   - totalReadTime：Σ Book.readTime（BookRepository.addReadTime 累加的毫秒）
 *   - latestRecords：每本书一条（书名/作者/累计时长/最后阅读时间），等价上游 readRecord 表
 *   - details：每本书一条，日期取「最后阅读日」，时长是该书累计时长（不是当日时长）
 *   - sessions：空（时段表没有数据来源，上游由阅读器运行时写入）
 * 不做假数据：时段视图会显式给空态，聚合视图在页头标注口径。
 * 等 ReadRecordDao 落地后，替换本文件里的实现（或再写一个 Repository 实现）即可，
 * 上层 ReadRecordViewModel / 页面一行都不用改。
 */

/** 上游 repository 一次装载的四个流（combine 后的 LoadedData） */
export class ReadRecordSnapshot {
  totalReadTime: number = 0;
  details: ReadRecordDetail[] = [];
  latestRecords: ReadRecord[] = [];
  sessions: ReadRecordSession[] = [];
}

/** 上游 ReadRecordRepository 的读写契约（只保留本页用到的部分） */
export interface ReadRecordDataSource {
  /**
   * 写操作是否可用：上游 repository 直接写三张表；书籍表兜底实现没有写入能力，
   * 页面对删除/清空/合并/修复给出明确提示，不静默失败。ReadRecordDao 落地后改为 true。
   */
  mutationsAvailable: boolean;

  isReadRecordEnabled(): boolean;

  setReadRecordEnabled(enabled: boolean): void;

  isSkipDeleteConfirm(): boolean;

  setSkipDeleteConfirm(enabled: boolean): void;

  getDisplayMode(): string;

  setDisplayMode(mode: string): void;

  loadSnapshot(): Promise<ReadRecordSnapshot>;

  deleteDetail(detail: ReadRecordDetail): Promise<boolean>;

  deleteSession(session: ReadRecordSession): Promise<boolean>;

  deleteRecord(record: ReadRecord): Promise<boolean>;

  clearReadRecords(): Promise<boolean>;

  getMergeCandidates(target: ReadRecord): Promise<ReadRecord[]>;

  mergeRecords(target: ReadRecord, sources: ReadRecord[]): Promise<boolean>;

  scanIssues(): Promise<ReadRecordRepairReport>;

  repair(): Promise<ReadRecordRepairReport>;

  /** 上游 bookRepository.getBookCoverByNameAndAuthor */
  getBookCover(bookName: string, bookAuthor: string): Promise<string | null>;

  /** 上游 bookRepository.getChapterTitle */
  getChapterTitle(bookName: string, bookAuthor: string, chapterIndex: number): Promise<string | null>;
}

/**
 * 基于书籍表的兜底实现（真实数据，口径见文件头）。
 * 设置项走 help/config 的 AppConfigStore（上游用的是 SettingsRepository + LocalPreferencesKeys）。
 */
export class ReadRecordBookSource implements ReadRecordDataSource {
  readonly mutationsAvailable: boolean = false;

  isReadRecordEnabled(): boolean {
    if (!AppConfigStore.initialized) {
      return true;
    }
    return compatDsBoolean(AppConfigStore.preferences, LocalPreferenceKeys.ENABLE_READ_RECORD, true);
  }

  setReadRecordEnabled(enabled: boolean): void {
    if (!AppConfigStore.initialized) {
      return;
    }
    AppConfigStore.putBoolean(LocalPreferenceKeys.ENABLE_READ_RECORD, enabled);
  }

  isSkipDeleteConfirm(): boolean {
    if (!AppConfigStore.initialized) {
      return false;
    }
    return compatDsBoolean(AppConfigStore.preferences,
      LocalPreferenceKeys.READ_RECORD_SKIP_DELETE_CONFIRM, false);
  }

  setSkipDeleteConfirm(enabled: boolean): void {
    if (!AppConfigStore.initialized) {
      return;
    }
    AppConfigStore.putBoolean(LocalPreferenceKeys.READ_RECORD_SKIP_DELETE_CONFIRM, enabled);
  }

  getDisplayMode(): string {
    if (!AppConfigStore.initialized) {
      return DisplayMode.AGGREGATE;
    }
    return DisplayMode.fromStored(compatDsString(AppConfigStore.preferences,
      LocalPreferenceKeys.READ_RECORD_DISPLAY_MODE, DisplayMode.AGGREGATE));
  }

  setDisplayMode(mode: string): void {
    if (!AppConfigStore.initialized) {
      return;
    }
    AppConfigStore.putString(LocalPreferenceKeys.READ_RECORD_DISPLAY_MODE, mode);
  }

  async loadSnapshot(): Promise<ReadRecordSnapshot> {
    const snapshot: ReadRecordSnapshot = new ReadRecordSnapshot();
    let books: Book[] = [];
    try {
      books = await AppModule.books.getAll();
    } catch (err) {
      Logger.error('ReadRecordBookSource.loadSnapshot failed: ' + (err as Error).message);
      return snapshot;
    }
    let total: number = 0;
    const latest: ReadRecord[] = [];
    const details: ReadRecordDetail[] = [];
    for (const book of books) {
      const readTime: number = book.readTime > 0 ? book.readTime : 0;
      total += readTime;
      const lastRead: number = book.durChapterTime > 0 ? book.durChapterTime : book.addTime;
      const record: ReadRecord = new ReadRecord();
      record.deviceId = '';
      record.bookName = book.name;
      record.bookAuthor = book.author;
      record.readTime = readTime;
      record.lastRead = lastRead;
      latest.push(record);

      const detail: ReadRecordDetail = new ReadRecordDetail();
      detail.deviceId = '';
      detail.bookName = book.name;
      detail.bookAuthor = book.author;
      detail.date = ReadRecordDate.format(lastRead);
      detail.readTime = readTime;
      detail.readWords = 0;
      detail.firstReadTime = lastRead;
      detail.lastReadTime = lastRead;
      details.push(detail);
    }
    latest.sort((a: ReadRecord, b: ReadRecord) => b.lastRead - a.lastRead);
    snapshot.totalReadTime = total;
    snapshot.latestRecords = latest;
    snapshot.details = details;
    snapshot.sessions = [];
    return snapshot;
  }

  /** 上游 deleteDetail 返回 Boolean（受影响行数 > 0）；时段表未接入，删除类操作一律返回 false */
  async deleteDetail(_detail: ReadRecordDetail): Promise<boolean> {
    return false;
  }

  async deleteSession(_session: ReadRecordSession): Promise<boolean> {
    return false;
  }

  async deleteRecord(_record: ReadRecord): Promise<boolean> {
    return false;
  }

  async clearReadRecords(): Promise<boolean> {
    return false;
  }

  async getMergeCandidates(_target: ReadRecord): Promise<ReadRecord[]> {
    return [];
  }

  async mergeRecords(_target: ReadRecord, _sources: ReadRecord[]): Promise<boolean> {
    return false;
  }

  async scanIssues(): Promise<ReadRecordRepairReport> {
    return new ReadRecordRepairReport();
  }

  async repair(): Promise<ReadRecordRepairReport> {
    return new ReadRecordRepairReport();
  }

  async getBookCover(bookName: string, bookAuthor: string): Promise<string | null> {
    try {
      const books: Book[] = await AppModule.books.getAll();
      for (const book of books) {
        if (book.name === bookName && book.author === bookAuthor) {
          if (book.customCoverUrl !== null && book.customCoverUrl.length > 0) {
            return book.customCoverUrl;
          }
          return book.coverUrl;
        }
      }
    } catch (err) {
      Logger.error('getBookCover failed: ' + (err as Error).message);
    }
    return null;
  }

  async getChapterTitle(bookName: string, bookAuthor: string, chapterIndex: number): Promise<string | null> {
    try {
      const books: Book[] = await AppModule.books.getAll();
      for (const book of books) {
        if (book.name === bookName && book.author === bookAuthor
          && book.durChapterIndex === chapterIndex) {
          return book.durChapterTitle;
        }
      }
    } catch (err) {
      Logger.error('getChapterTitle failed: ' + (err as Error).message);
    }
    return null;
  }
}
