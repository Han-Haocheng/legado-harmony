import { ReadRecord } from '../entities/ReadRecord';
import { ReadRecordDetail } from '../entities/ReadRecordDetail';
import { ReadRecordSession } from '../entities/ReadRecordSession';
import { ReadRecordRepairReport } from '../entities/readRecord/ReadRecordRepairReport';
import { ReadRecordTimelineDay } from '../entities/readRecord/ReadRecordTimelineDay';
import { Book } from '../entities/Book';

/**
 * 阅读记录仓储契约（上游 `data/repository/ReadRecordRepository.kt`，990 行 / 42 个方法）。
 * 实现见 `data/ReadRecordRepositoryImpl.ets`。
 *
 * 1:1 口径（与 cases/read-record-repository-{stats,save,delete,repair} 四条切片一致）：
 *   - 方法名、参数名、参数顺序逐条对齐上游；
 *   - Flow<T> → Promise<T>（本端没有 Flow 通道，RDB 读异步）；
 *   - `vararg` / `List<T>` 参数 → 数组参数；Kotlin 命名参数 → 位置参数。
 *
 * 转写面（重要，不许当成全覆盖）：本接口只落四条 golden 切片真实覆盖的 20 个方法；
 * 未落方法与理由见文末「未落方法」。
 */
export interface ReadRecordRepository {
  // ---------------- 统计（case: stats，golden 100%）

  /** 上游 getLatestReadRecords(query = "")：跨设备聚合同一本书（时长求和、lastRead 取最大），按 lastRead 倒序 */
  getLatestReadRecords(query: string): Promise<ReadRecord[]>;

  /** 上游 getAllRecordDetails(query = "")：跨设备聚合同名同作者同日明细，按 date 倒序、lastReadTime 倒序 */
  getAllRecordDetails(query: string): Promise<ReadRecordDetail[]>;

  /** 上游 getAllSessions()：全部设备的时段，按内容去重（不含自增 id） */
  getAllSessions(): Promise<ReadRecordSession[]>;

  /** 上游 getBookSessions(bookName, bookAuthor)：作品维度时段（去重键不含 bookUrl） */
  getBookSessions(bookName: string, bookAuthor: string): Promise<ReadRecordSession[]>;

  /** 上游 getBookCopySessions(bookUrl, bookName, bookAuthor)：副本维度时段，未归属会话按「书架里是否只有一个副本」判定 */
  getBookCopySessions(bookUrl: string, bookName: string, bookAuthor: string): Promise<ReadRecordSession[]>;

  /** 上游 countShelfCopies(bookName, bookAuthor)：书架里算同一部作品的数量（BookMatchKey 口径） */
  countShelfCopies(bookName: string, bookAuthor: string): Promise<number>;

  /** 上游 getBookCopyReadTime(bookUrl, bookName, bookAuthor)（ReadRecordRepository.kt:234-239）：副本维度累计时长（毫秒），口径与 getBookCopySessions 一致 */
  getBookCopyReadTime(bookUrl: string, bookName: string, bookAuthor: string): Promise<number>;

  /** 上游 getBookCopyTimelineDays(...)：副本维度按天聚合的时间线（date 倒序） */
  getBookCopyTimelineDays(bookUrl: string, bookName: string, bookAuthor: string): Promise<ReadRecordTimelineDay[]>;

  /** 上游 getBookReadTime(bookName, bookAuthor)：作品维度累计时长（所有设备） */
  getBookReadTime(bookName: string, bookAuthor: string): Promise<number>;

  // ---------------- 写入（case: progress-save，golden 100%）

  /** 上游 saveReadSession(session)：总开关/单书禁用/非法时段/重复会话五道闸 + 明细与汇总同事务重算 */
  saveReadSession(newSession: ReadRecordSession): Promise<void>;

  // ---------------- 删除（case: delete，golden 100%）

  /** 上游 deleteDetail(detail)：按天删明细并连带删除当天时段，历史时长保留 */
  deleteDetail(detail: ReadRecordDetail): Promise<boolean>;

  /** 上游 deleteSession(requestedSession)：按 id（无 id 时按内容）定位，整段连续会话组一起删 */
  deleteSession(requestedSession: ReadRecordSession): Promise<boolean>;

  /** 上游 deleteReadRecord(record)：删本书汇总 + 明细 + 时段（跨设备） */
  deleteReadRecord(record: ReadRecord): Promise<boolean>;

  /** 上游 clearReadRecords()：清空三张表 */
  clearReadRecords(): Promise<boolean>;

  // ---------------- 合并（case: progress-save / repair，golden 100%）

  /** 上游 mergeIndependentReadRecordsInto(target, sources)：用户主动合并；返回是否真的合并了 */
  mergeIndependentReadRecordsInto(targetRecord: ReadRecord, sourceRecords: ReadRecord[]): Promise<boolean>;

  // ---------------- 修复（case: repair，golden 100%）

  /**
   * 上游 reassignBookReadSessions(oldBook, newBook)（ReadRecordRepository.kt:264）：副本迁移/换源后
   * 把旧副本名下的阅读时段整体改挂到目标副本（平移 + 重算，不做 sum 合并）。
   *
   * 事务：上游要求调用方已在事务中；实现不自开事务，换源路径由 AppDatabase.withTransaction 保证。
   */
  reassignBookReadSessions(oldBook: Book, newBook: Book): Promise<void>;

  /** 上游 repairDuplicateSessions()：删字段完全相同的时段并重建汇总/明细；返回删除条数 */
  repairDuplicateSessions(): Promise<number>;

  /** 上游 repairReadRecordIdentities()：规范化书名/作者并合并碰撞记录 */
  repairReadRecordIdentities(): Promise<ReadRecordRepairReport>;

  /** 上游 scanReadRecordIssues()：只读扫描，不改库 */
  scanReadRecordIssues(): Promise<ReadRecordRepairReport>;

  /** 上游 reconcileRestoredReadRecordTotals()：备份恢复后按「取大值」重算，保证重复恢复幂等 */
  reconcileRestoredReadRecordTotals(): Promise<void>;
}

/**
 * 阅读记录设置端口（上游 `SettingsRepository` 在本类用到的 4 个动作）。
 *
 * 为什么单独抽出来：上游通过 DataStore 偏好读写总开关/跳过确认/别名决定；本端设置体系
 * （help/config/ConfigPrefs）是整份 JSON 的 ConfigPrefStore，没有等价任意键接口，而本轮
 * 不动 AppModule/设置层。用一个 4 方法的端口把差异限定在注入点，接入时传 ConfigStore 适配器即可。
 */
export interface ReadRecordPreferences {
  getBoolean(key: string, defaultValue: boolean): Promise<boolean>;

  putBoolean(key: string, value: boolean): Promise<void>;

  getString(key: string, defaultValue: string): Promise<string>;

  putString(key: string, value: string): Promise<void>;
}

/** 未注入设置端口时的安全默认：总开关默认开、无别名决定、写操作落内存（不持久化）。 */
export class InMemoryReadRecordPreferences implements ReadRecordPreferences {
  private readonly booleans: Map<string, boolean> = new Map<string, boolean>();
  private readonly strings: Map<string, string> = new Map<string, string>();

  async getBoolean(key: string, defaultValue: boolean): Promise<boolean> {
    const value: boolean | undefined = this.booleans.get(key);
    return value === undefined ? defaultValue : value;
  }

  async putBoolean(key: string, value: boolean): Promise<void> {
    this.booleans.set(key, value);
  }

  async getString(key: string, defaultValue: string): Promise<string> {
    const value: string | undefined = this.strings.get(key);
    return value === undefined ? defaultValue : value;
  }

  async putString(key: string, value: string): Promise<void> {
    this.strings.set(key, value);
  }
}

/**
 * 未落的上游方法（本轮不补，等 UI 接入；不许把这里当成已覆盖）：
 *   - readRecordEnabled / skipDeleteConfirm / setReadRecordEnabled / setSkipDeleteConfirm（设置层未接线）
 *   - getTotalReadTime / observeTotalReadBookCount / observeReadTimeByDate（首页统计 Flow）
 *   - getMergeCandidates / getUnknownAuthorRecords（合并候选弹层）
 */
export {};
