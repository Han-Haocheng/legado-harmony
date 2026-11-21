import { ReadRecord } from '../../../data/entities/ReadRecord';
import { ReadRecordDetail } from '../../../data/entities/ReadRecordDetail';
import { ReadRecordSession } from '../../../data/entities/ReadRecordSession';
import { ReadRecordDataSource, ReadRecordSnapshot } from './ReadRecordDataSource';
import {
  CONTINUOUS_READ_SESSION_GAP_MILLIS,
  DisplayMode,
  ReadRecordDate,
  ReadRecordRepairReport,
  ReadRecordUiState,
} from './ReadRecordModels';
import { Logger } from '../../../utils/AppLog';

/**
 * 阅读记录页的状态机，逐段转写上游 ui/book/readRecord/ReadRecordViewModel.kt（385 行）。
 *
 * 上游用 StateFlow + combine 把「搜索词 / 选中日期 / 视图模式 / 数据」合成 UiState；
 * 这里用同样的输入合成一份 ReadRecordUiState（每次重建对象，对应上游 data class 的 copy），
 * 通过 onChange 回调通知 UI 重新读取。上游 intents 一一对应成方法：
 *   Search / SetDisplayMode / SelectDate / DeleteDetail / DeleteSession / DeleteRecord /
 *   ClearRecords / SetEnabled / SetSkipDeleteConfirm / RestoreDeleteConfirmation /
 *   MergeRecords / ScanRepair / RepairDatabase / DismissRepairReport
 *
 * 与上游的差异只在"数据来源"：上游 repository 直接查三张表；这里注入 ReadRecordDataSource，
 * 当前实现是书籍表兜底（见 ReadRecordDataSource 文件头的口径说明），逻辑层不做任何数据伪造。
 */
export class ReadRecordViewModel {
  private readonly source: ReadRecordDataSource;
  private state: ReadRecordUiState = new ReadRecordUiState();
  private snapshot: ReadRecordSnapshot = new ReadRecordSnapshot();
  private onChange: (() => void) | null = null;
  private onMessage: ((message: string) => void) | null = null;

  constructor(source: ReadRecordDataSource) {
    this.source = source;
    this.state.displayMode = source.getDisplayMode();
    this.state.readRecordEnabled = source.isReadRecordEnabled();
    this.state.skipDeleteConfirm = source.isSkipDeleteConfirm();
  }

  /** 对应上游 collectAsStateWithLifecycle 的订阅 */
  bind(onChange: () => void, onMessage: (message: string) => void): void {
    this.onChange = onChange;
    this.onMessage = onMessage;
  }

  get uiState(): ReadRecordUiState {
    return this.state;
  }

  /**
   * 供 ArkUI @State 使用的快照：每次返回新对象（Map/数组也复制），
   * 因为 @State 只在引用变化时重渲染，直接赋同一个实例不会触发刷新。
   * 对应上游 StateFlow 每次都发射新的 data class 实例。
   */
  snapshotState(): ReadRecordUiState {
    const copy: ReadRecordUiState = new ReadRecordUiState();
    copy.isLoading = this.state.isLoading;
    copy.totalReadTime = this.state.totalReadTime;
    copy.groupedRecords = ReadRecordViewModel.copyDetailMap(this.state.groupedRecords);
    copy.timelineRecords = ReadRecordViewModel.copySessionMap(this.state.timelineRecords);
    copy.latestRecords = this.state.latestRecords.slice();
    copy.selectedDate = this.state.selectedDate;
    copy.searchKey = this.state.searchKey;
    copy.dailyReadCounts = ReadRecordViewModel.copyNumberMap(this.state.dailyReadCounts);
    copy.dailyReadTimes = ReadRecordViewModel.copyNumberMap(this.state.dailyReadTimes);
    copy.displayMode = this.state.displayMode;
    copy.readRecordEnabled = this.state.readRecordEnabled;
    copy.skipDeleteConfirm = this.state.skipDeleteConfirm;
    copy.repairReport = this.state.repairReport;
    return copy;
  }

  private static copyNumberMap(source: Map<string, number>): Map<string, number> {
    const copy: Map<string, number> = new Map<string, number>();
    source.forEach((value: number, key: string) => {
      copy.set(key, value);
    });
    return copy;
  }

  private static copyDetailMap(source: Map<string, ReadRecordDetail[]>): Map<string, ReadRecordDetail[]> {
    const copy: Map<string, ReadRecordDetail[]> = new Map<string, ReadRecordDetail[]>();
    source.forEach((value: ReadRecordDetail[], key: string) => {
      copy.set(key, value.slice());
    });
    return copy;
  }

  private static copySessionMap(source: Map<string, ReadRecordSession[]>): Map<string, ReadRecordSession[]> {
    const copy: Map<string, ReadRecordSession[]> = new Map<string, ReadRecordSession[]>();
    source.forEach((value: ReadRecordSession[], key: string) => {
      copy.set(key, value.slice());
    });
    return copy;
  }

  get dataSource(): ReadRecordDataSource {
    return this.source;
  }

  /** 首次进入 / 数据变更后的重载 */
  async reload(): Promise<void> {
    try {
      this.snapshot = await this.source.loadSnapshot();
      this.state.readRecordEnabled = this.source.isReadRecordEnabled();
      this.state.skipDeleteConfirm = this.source.isSkipDeleteConfirm();
      this.rebuild();
    } catch (err) {
      Logger.error('ReadRecordViewModel.reload failed: ' + (err as Error).message);
      this.state.isLoading = false;
      this.notify();
    }
  }

  setSearchKey(query: string): void {
    this.state.searchKey = query;
    this.rebuild();
  }

  /** 上游 setDisplayMode：切换并持久化到 READ_RECORD_DISPLAY_MODE */
  setDisplayMode(mode: string): void {
    this.state.displayMode = mode;
    this.source.setDisplayMode(mode);
    this.notify();
  }

  setSelectedDate(date: string | null): void {
    this.state.selectedDate = date;
    this.rebuild();
  }

  setReadRecordEnabled(enabled: boolean): void {
    try {
      this.source.setReadRecordEnabled(enabled);
      this.state.readRecordEnabled = this.source.isReadRecordEnabled();
      this.notify();
    } catch (err) {
      this.emitMessage('操作失败');
    }
  }

  setSkipDeleteConfirm(enabled: boolean): void {
    try {
      this.source.setSkipDeleteConfirm(enabled);
      this.state.skipDeleteConfirm = this.source.isSkipDeleteConfirm();
      this.notify();
    } catch (err) {
      this.emitMessage('操作失败');
    }
  }

  /** 上游 restoreDeleteConfirmation：恢复删除确认并提示 */
  restoreDeleteConfirmation(): void {
    try {
      this.source.setSkipDeleteConfirm(false);
      this.state.skipDeleteConfirm = false;
      this.notify();
      this.emitMessage('已恢复删除确认');
    } catch (err) {
      this.emitMessage('操作失败');
    }
  }

  async deleteDetail(detail: ReadRecordDetail): Promise<void> {
    await this.mutate(async (): Promise<boolean> => this.source.deleteDetail(detail), '已删除阅读记录');
  }

  async deleteSession(session: ReadRecordSession): Promise<void> {
    await this.mutate(async (): Promise<boolean> => this.source.deleteSession(session), '已删除阅读记录');
  }

  async deleteRecord(record: ReadRecord): Promise<void> {
    await this.mutate(async (): Promise<boolean> => this.source.deleteRecord(record), '已删除阅读记录');
  }

  async clearReadRecords(): Promise<void> {
    await this.mutate(async (): Promise<boolean> => this.source.clearReadRecords(), '已清空阅读记录');
  }

  /** 上游 mergeReadRecords：候选为空直接报错，不进入写操作 */
  async mergeReadRecords(target: ReadRecord, sources: ReadRecord[]): Promise<void> {
    if (sources.length === 0) {
      this.emitMessage('操作失败');
      return;
    }
    await this.mutate(async (): Promise<boolean> => this.source.mergeRecords(target, sources), '已合并阅读记录');
  }

  async getMergeCandidates(target: ReadRecord): Promise<ReadRecord[]> {
    try {
      return await this.source.getMergeCandidates(target);
    } catch (err) {
      return [];
    }
  }

  /** 上游 scanRepair：只读扫描，结果放进 UiState */
  async scanRepair(): Promise<void> {
    try {
      this.state.repairReport = await this.source.scanIssues();
      this.notify();
    } catch (err) {
      this.emitMessage('操作失败');
    }
  }

  /** 上游 repairDatabase：事务内修复，结果放进 UiState */
  async repairDatabase(): Promise<void> {
    try {
      this.state.repairReport = await this.source.repair();
      this.notify();
      await this.reload();
    } catch (err) {
      this.emitMessage('操作失败');
    }
  }

  dismissRepairReport(): void {
    this.state.repairReport = null;
    this.notify();
  }

  /** 上游 emitMutationResult：只有成功才提示（没找到记录是过期列表项的正常竞态） */
  private async mutate(action: () => Promise<boolean>, successMessage: string): Promise<void> {
    try {
      const succeeded: boolean = await action();
      if (succeeded) {
        this.emitMessage(successMessage);
        await this.reload();
      }
    } catch (err) {
      Logger.error('ReadRecordViewModel.mutate failed: ' + (err as Error).message);
      this.emitMessage('操作失败');
    }
  }

  /**
   * 上游 combine(loadedDataFlow, selectedDate, searchKey, displayMode, readRecordEnabled) 的等价计算。
   * 分组 / 过滤 / 时段合并逐条照抄；差异只有日期解析失败时跳过（上游会抛异常，这里防御）。
   */
  private rebuild(): void {
    const data: ReadRecordSnapshot = this.snapshot;
    const searchKey: string = this.state.searchKey;
    const dateFilter: string | null = this.state.selectedDate;

    const dailyCounts: Map<string, number> = new Map<string, number>();
    for (const detail of data.details) {
      if (!ReadRecordDate.isValid(detail.date)) {
        continue;
      }
      const current: number = dailyCounts.get(detail.date) ?? 0;
      dailyCounts.set(detail.date, current + 1);
    }

    const dailyTimes: Map<string, number> = new Map<string, number>();
    for (const session of data.sessions) {
      const byDate: Map<string, number> = ReadRecordViewModel.durationByDate(session);
      byDate.forEach((value: number, key: string) => {
        dailyTimes.set(key, (dailyTimes.get(key) ?? 0) + value);
      });
    }

    const filteredDetails: ReadRecordDetail[] = [];
    for (const detail of data.details) {
      if (dateFilter !== null && detail.date !== dateFilter) {
        continue;
      }
      if (searchKey.length > 0 && !ReadRecordViewModel.matches(detail.bookName, detail.bookAuthor, searchKey)) {
        continue;
      }
      filteredDetails.push(detail);
    }

    const filteredLatest: ReadRecord[] = [];
    for (const record of data.latestRecords) {
      if (searchKey.length > 0 && !ReadRecordViewModel.matches(record.bookName, record.bookAuthor, searchKey)) {
        continue;
      }
      filteredLatest.push(record);
    }

    const timelineMap: Map<string, ReadRecordSession[]> = new Map<string, ReadRecordSession[]>();
    const grouped: Map<string, ReadRecordSession[]> = new Map<string, ReadRecordSession[]>();
    for (const session of data.sessions) {
      const sessionDate: string = ReadRecordDate.format(session.startTime);
      if (dateFilter !== null && sessionDate !== dateFilter) {
        continue;
      }
      if (searchKey.length > 0
        && !ReadRecordViewModel.matches(session.bookName, session.bookAuthor, searchKey)) {
        continue;
      }
      const bucket: ReadRecordSession[] = grouped.get(sessionDate) ?? [];
      bucket.push(session);
      grouped.set(sessionDate, bucket);
    }
    const timelineDates: string[] = [];
    grouped.forEach((_value: ReadRecordSession[], key: string) => {
      timelineDates.push(key);
    });
    timelineDates.sort((a: string, b: string) => a < b ? 1 : (a > b ? -1 : 0));
    for (const dateKey of timelineDates) {
      const sessions: ReadRecordSession[] = grouped.get(dateKey) ?? [];
      const merged: ReadRecordSession[] = ReadRecordViewModel.mergeContinuousSessions(sessions);
      merged.reverse();
      timelineMap.set(dateKey, merged);
    }

    const groupedDetails: Map<string, ReadRecordDetail[]> = new Map<string, ReadRecordDetail[]>();
    for (const detail of filteredDetails) {
      const bucket: ReadRecordDetail[] = groupedDetails.get(detail.date) ?? [];
      bucket.push(detail);
      groupedDetails.set(detail.date, bucket);
    }

    this.state.isLoading = false;
    this.state.totalReadTime = data.totalReadTime;
    this.state.groupedRecords = groupedDetails;
    this.state.timelineRecords = timelineMap;
    this.state.latestRecords = filteredLatest;
    this.state.dailyReadCounts = dailyCounts;
    this.state.dailyReadTimes = dailyTimes;
    this.state.readRecordEnabled = this.source.isReadRecordEnabled();
    this.notify();
  }

  private static matches(bookName: string, bookAuthor: string, query: string): boolean {
    const lower: string = query.toLowerCase();
    return bookName.toLowerCase().indexOf(lower) >= 0 || bookAuthor.toLowerCase().indexOf(lower) >= 0;
  }

  /**
   * 上游 mergeContinuousSessions：同书同作者且相邻间隔 <= 20 分钟的会话合并成一个时段。
   * 输入按开始时间升序（上游 repository 返回顺序即升序）。
   */
  static mergeContinuousSessions(sessions: ReadRecordSession[]): ReadRecordSession[] {
    if (sessions.length === 0) {
      return [];
    }
    const merged: ReadRecordSession[] = [ReadRecordViewModel.copySession(sessions[0])];
    for (let i: number = 1; i < sessions.length; i++) {
      const current: ReadRecordSession = sessions[i];
      const last: ReadRecordSession = merged[merged.length - 1];
      if (current.bookName === last.bookName
        && current.bookAuthor === last.bookAuthor
        && (current.startTime - last.endTime) <= CONTINUOUS_READ_SESSION_GAP_MILLIS) {
        const extended: ReadRecordSession = ReadRecordViewModel.copySession(last);
        extended.endTime = current.endTime;
        merged[merged.length - 1] = extended;
      } else {
        merged.push(ReadRecordViewModel.copySession(current));
      }
    }
    return merged;
  }

  private static copySession(source: ReadRecordSession): ReadRecordSession {
    const copy: ReadRecordSession = new ReadRecordSession();
    copy.id = source.id;
    copy.deviceId = source.deviceId;
    copy.bookName = source.bookName;
    copy.bookAuthor = source.bookAuthor;
    copy.bookUrl = source.bookUrl;
    copy.startTime = source.startTime;
    copy.endTime = source.endTime;
    copy.words = source.words;
    return copy;
  }

  /**
   * 上游 ReadRecordSession.durationByDate：把一段跨午夜的会话按时区切成每天一段。
   * 返回日期 -> 该日时长（毫秒），键顺序为时间先后。
   */
  static durationByDate(session: ReadRecordSession): Map<string, number> {
    const result: Map<string, number> = new Map<string, number>();
    if (session.endTime <= session.startTime) {
      return result;
    }
    let cursor: number = session.startTime;
    let guard: number = 0;
    while (cursor < session.endTime && guard < 1000) {
      const date: string = ReadRecordDate.format(cursor);
      const nextMidnight: number = ReadRecordDate.nextMidnightMs(date);
      const segmentEnd: number = Math.min(session.endTime, nextMidnight > 0 ? nextMidnight : session.endTime);
      result.set(date, (result.get(date) ?? 0) + (segmentEnd - cursor));
      cursor = segmentEnd;
      guard++;
    }
    return result;
  }

  private notify(): void {
    const callback: (() => void) | null = this.onChange;
    if (callback !== null) {
      callback();
    }
  }

  private emitMessage(message: string): void {
    const callback: ((message: string) => void) | null = this.onMessage;
    if (callback !== null) {
      callback(message);
    }
  }
}
