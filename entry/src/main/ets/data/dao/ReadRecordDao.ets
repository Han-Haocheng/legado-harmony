import { ReadRecord } from '../entities/ReadRecord';
import { ReadRecordDetail } from '../entities/ReadRecordDetail';
import { ReadRecordSession } from '../entities/ReadRecordSession';
import { HomeRecentBookRow } from '../entities/readRecord/HomeRecentBookRow';

/**
 * 阅读记录 DAO 契约（上游 `data/dao/ReadRecordDao.kt`，392 行）。
 * 实现见 `data/ReadRecordDaoImpl.ets`（RDB，SQL 逐条照抄上游 @Query，列名沿用 1.0 camelCase 表）。
 *
 * 1:1 口径：
 *   - 方法名、参数名、参数顺序与上游一致；上游两个 getReadTime 重载在 ArkTS 里不能同名，
 *     按 URL 键版本改名 getReadTimeByKey（沿用 BookDao 的 `...By` 后缀约定），语义不变。
 *   - Flow<T> / List<T> 属性 → Promise<T[]>（本端无 Flow 通道，RDB 读异步）。
 *   - @Insert(onConflict = REPLACE) → INSERT OR REPLACE；@Update 按主键更新；@Delete 按主键删行。
 *
 * 只落本端仓储真实调用的方法面（与 cases/read-record-repository-* 的转写面一致）；
 * 首页看板的四个 Flow 查询（observeRecentHomeBooks / observeReadTimeByDate / getTotalReadTime /
 * observeTotalReadBookCount）已落（见接口末段「首页看板」），日历页其余查询仍未落，见文末「未落方法」；
 * 副本迁移的两个查询（getSessionsByBookUrl / reassignSessionOwnership）由
 * ReadRecordRepository.reassignBookReadSessions（换源改挂阅读时段）落地。
 */
export interface ReadRecordDao {
  // ---------------- 读全表（上游 @get:Query("select * from ...") 属性）

  /** 上游 val all: List<ReadRecord> */
  all(): Promise<ReadRecord[]>;

  /** 上游 val allDetail: List<ReadRecordDetail> */
  allDetail(): Promise<ReadRecordDetail[]>;

  /** 上游 val allSession: List<ReadRecordSession> */
  allSession(): Promise<ReadRecordSession[]>;

  // ---------------- 汇总记录 readRecord

  /** 上游 getReadRecord(deviceId, bookName, bookAuthor)：按主键取一行 */
  getReadRecord(deviceId: string, bookName: string, bookAuthor: string): Promise<ReadRecord | null>;

  /** 上游 getReadRecordsByName(bookName, bookAuthor)：同名同作者的全部设备记录 */
  getReadRecordsByName(bookName: string, bookAuthor: string): Promise<ReadRecord[]>;

  /** 上游 @Insert(REPLACE) insert(vararg readRecord)：本端按单条落 */
  insert(record: ReadRecord): Promise<void>;

  /** 上游 @Update update(vararg record)：按主键更新一行 */
  update(record: ReadRecord): Promise<void>;

  /** 上游 @Delete delete(vararg record)：按主键删一行 */
  deleteReadRecord(record: ReadRecord): Promise<void>;

  /** 上游 deleteByName(bookName, bookAuthor) */
  deleteByName(bookName: string, bookAuthor: string): Promise<void>;

  /** 上游 clear()：die from readRecord */
  clear(): Promise<void>;

  /** 上游 getAllReadRecordsSortedByLastRead()（Flow → Promise） */
  getAllReadRecordsSortedByLastRead(): Promise<ReadRecord[]>;

  /** 上游 searchReadRecordsByLastRead(query)（Flow → Promise） */
  searchReadRecordsByLastRead(query: string): Promise<ReadRecord[]>;

  /** 上游 getReadTimeFlow(bookName, bookAuthor)：作品维度累计时长（Flow → Promise） */
  getReadTimeFlow(bookName: string, bookAuthor: string): Promise<number | null>;

  // ---------------- 每日明细 readRecordDetail

  /** 上游 @Insert(REPLACE) insertDetail(detail) */
  insertDetail(detail: ReadRecordDetail): Promise<void>;

  /** 上游 getDetail(deviceId, bookName, bookAuthor, date) */
  getDetail(deviceId: string, bookName: string, bookAuthor: string, date: string): Promise<ReadRecordDetail | null>;

  /** 上游 getDetailsByBook(deviceId, bookName, bookAuthor) */
  getDetailsByBook(deviceId: string, bookName: string, bookAuthor: string): Promise<ReadRecordDetail[]>;

  /** 上游 @Delete deleteDetail(detail)：按主键删一行 */
  deleteDetail(detail: ReadRecordDetail): Promise<void>;

  /** 上游 deleteDetailByName(bookName, bookAuthor) */
  deleteDetailByName(bookName: string, bookAuthor: string): Promise<void>;

  /** 上游 deleteDetailByNameAndDate(bookName, bookAuthor, date) */
  deleteDetailByNameAndDate(bookName: string, bookAuthor: string, date: string): Promise<void>;

  /** 上游 deleteDetailsByBook(deviceId, bookName, bookAuthor) */
  deleteDetailsByBook(deviceId: string, bookName: string, bookAuthor: string): Promise<void>;

  /** 上游 clearReadRecordDetails() */
  clearDetails(): Promise<void>;

  /** 上游 getAllDetails()：全部明细按 date 倒序、lastReadTime 倒序（Flow → Promise） */
  getAllDetails(): Promise<ReadRecordDetail[]>;

  /** 上游 searchDetails(query)（Flow → Promise） */
  searchDetails(query: string): Promise<ReadRecordDetail[]>;

  // ---------------- 阅读时段 readRecordSession

  /** 上游 insertSession(session)：@Insert(REPLACE)（上游是同步 fun，本端统一 Promise） */
  insertSession(session: ReadRecordSession): Promise<void>;

  /** 上游 @Update updateSession(session)：按自增 id 更新一行 */
  updateSession(session: ReadRecordSession): Promise<void>;

  /** 上游 @Delete deleteSession(session)：按自增 id 删一行 */
  deleteSession(session: ReadRecordSession): Promise<void>;

  /** 上游 deleteSessionByName(bookName, bookAuthor) */
  deleteSessionByName(bookName: string, bookAuthor: string): Promise<void>;

  /** 上游 deleteSessionsByBook(deviceId, bookName, bookAuthor) */
  deleteSessionsByBook(deviceId: string, bookName: string, bookAuthor: string): Promise<void>;

  /** 上游 deleteSessionsByBookAndDate(...)：按本地日期删该书当天的时段 */
  deleteSessionsByBookAndDate(deviceId: string, bookName: string, bookAuthor: string, date: string): Promise<void>;

  /** 上游 clearReadRecordSessions() */
  clearSessions(): Promise<void>;

  /** 上游 deleteDuplicateSessions()：忽略 deviceId 的字段级去重 */
  deleteDuplicateSessions(): Promise<void>;

  /** 上游 deleteDuplicateSessionsByBook(deviceId, bookName, bookAuthor) */
  deleteDuplicateSessionsByBook(deviceId: string, bookName: string, bookAuthor: string): Promise<void>;

  /** 上游 getSession(deviceId, bookName, bookAuthor, bookUrl, startTime, endTime, words) */
  getSession(deviceId: string, bookName: string, bookAuthor: string, bookUrl: string,
             startTime: number, endTime: number, words: number): Promise<ReadRecordSession | null>;

  /** 上游 getSessionsByBook(deviceId, bookName, bookAuthor) */
  getSessionsByBook(deviceId: string, bookName: string, bookAuthor: string): Promise<ReadRecordSession[]>;

  /** 上游 getAllSessions()（跨设备，Flow → Promise） */
  getAllSessions(): Promise<ReadRecordSession[]>;

  /** 上游 `@Query("SELECT * FROM readRecordSession WHERE bookUrl = :bookUrl ORDER BY startTime ASC")` */
  getSessionsByBookUrl(bookUrl: string): Promise<ReadRecordSession[]>;

  /** 上游 reassignSessionOwnership(oldBookUrl, newBookUrl, newBookName, newBookAuthor)：副本改挂（换源/迁移用） */
  reassignSessionOwnership(oldBookUrl: string, newBookUrl: string, newBookName: string,
                           newBookAuthor: string): Promise<void>;

  // ---------------- 首页看板（HomeDashboardRepository 依赖，上游 ReadRecordDao.kt L27-78） ----------------

  /** 上游 @Query("SELECT sum(readTime) FROM readRecord") fun getTotalReadTime(): Flow<Long?> */
  getTotalReadTime(): Promise<number | null>;

  /** 上游 @Query("SELECT COUNT(*) FROM (SELECT 1 FROM readRecord GROUP BY bookName, bookAuthor)") observeTotalReadBookCount(): Flow<Int> */
  observeTotalReadBookCount(): Promise<number>;

  /** 上游 @Query("SELECT SUM(readTime) FROM readRecordDetail WHERE date = :date") observeReadTimeByDate(date): Flow<Long?> */
  observeReadTimeByDate(date: string): Promise<number | null>;

  /** 上游 observeRecentHomeBooks(limit): Flow<List<HomeRecentBookRow>>（readRecord × books 联查，SQL 见 ReadRecordDaoImpl） */
  observeRecentHomeBooks(limit: number): Promise<HomeRecentBookRow[]>;
}

/**
 * 未落的上游方法（本端暂无调用方，随 UI 接入再补，不许假装有覆盖）：
 *   - observeTotalReadBookCount / observeReadTimeByDate / observeRecentHomeBooks（首页与日历 Flow）
 *   - getTotalReadTime() / getReadTime(bookName) / getReadTimeByKey(...)（读时长单值，UI 用 getBookReadTime 已覆盖）
 *   - getAllReadDates(deviceId) / getDetailsByDate(deviceId, date) / searchDetailsByDate(...)（日历页）
 *   - getReadRecordsByNameExcludingAuthor / getMergeCandidates* / getUnknownAuthorRecords（合并候选弹层）
 *   - getAllSessions(deviceId)（按设备过滤）/ getSessionsByBookFlow / getLatestSessionByBook
 *   - getSessionsByDate(deviceId, date) / getSessionsByBookAndDate(...)（日历页时段）
 */
export {};
