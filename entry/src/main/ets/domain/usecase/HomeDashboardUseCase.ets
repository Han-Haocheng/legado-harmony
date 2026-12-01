/**
 * 上游 domain/usecase/HomeDashboardUseCase.kt（91 行）的 1:1 落地。
 *
 * TODO(接入) 两处：
 *  1. 上游 domain/gateway/HomeDashboardGateway.kt + domain/model/HomeDashboard.kt 未移植 →
 *     本文件内联模型投影与端口；
 *  2. **语义缺口**：上游 `observe(): Flow<HomeDashboard>` 是五路数据 combine 出来的持续流
 *     （含「今天」跨零点自动切日期），这里按「Flow→Promise」降级成一次性快照。
 *     首页要随数据库变化刷新，必须等 gateway 提供订阅/回调，不能只靠这一发快照。
 */
export class HomeReadingBook {
  bookUrl: string | null;
  name: string;
  author: string;
  origin: string | null;
  coverPath: string | null;
  chapterTitle: string | null;
  chapterProgress: number | null;

  constructor(bookUrl: string | null, name: string, author: string, origin: string | null,
    coverPath: string | null, chapterTitle: string | null, chapterProgress: number | null) {
    this.bookUrl = bookUrl;
    this.name = name;
    this.author = author;
    this.origin = origin;
    this.coverPath = coverPath;
    this.chapterTitle = chapterTitle;
    this.chapterProgress = chapterProgress;
  }
}

export class HomeDashboard {
  totalReadBooks: number;
  totalReadTimeMillis: number;
  todayReadTimeMillis: number;
  dailyGoalMinutes: number;
  recentBooks: HomeReadingBook[];

  constructor(totalReadBooks: number, totalReadTimeMillis: number, todayReadTimeMillis: number,
    dailyGoalMinutes: number, recentBooks: HomeReadingBook[]) {
    this.totalReadBooks = totalReadBooks;
    this.totalReadTimeMillis = totalReadTimeMillis;
    this.todayReadTimeMillis = todayReadTimeMillis;
    this.dailyGoalMinutes = dailyGoalMinutes;
    this.recentBooks = recentBooks;
  }
}

/** 上游 `enum class HomeDashboardSection(val storageValue: String)` */
export class HomeDashboardSection {
  static readonly RECENT_BOOK: string = 'recent_book';
  static readonly TOTAL_READ_BOOKS: string = 'total_read_books';
  static readonly TOTAL_READ_TIME: string = 'total_read_time';
  static readonly RECENT_BOOKS: string = 'recent_books';
  static readonly DAILY_GOAL: string = 'daily_goal';
  static readonly WEBDAV_BACKUP: string = 'webdav_backup';

  static readonly ALL: string[] = ['recent_book', 'total_read_books', 'total_read_time',
    'recent_books', 'daily_goal', 'webdav_backup'];

  /** 上游 `fromStorage`：空白返回空集，未知值丢弃，全空时回退成「全部」 */
  static fromStorage(value: string): Set<string> {
    const sections: Set<string> = new Set<string>();
    if (value.trim().length === 0) {
      return sections;
    }
    for (const stored of value.split(',')) {
      const trimmed: string = stored.trim();
      if (HomeDashboardSection.ALL.indexOf(trimmed) >= 0) {
        sections.add(trimmed);
      }
    }
    if (sections.size === 0) {
      for (const section of HomeDashboardSection.ALL) {
        sections.add(section);
      }
    }
    return sections;
  }
}

export const DEFAULT_DAILY_READING_GOAL_MINUTES: number = 30;
export const MAX_DAILY_READING_GOAL_MINUTES: number = 24 * 60;
export const RECENT_BOOK_LIMIT: number = 6;

export interface HomeDashboardClock {
  nowMillis(): number;
}

export interface HomeDashboardGateway {
  observeReadTime(startOfDayMillis: number): Promise<number>;

  observeTotalReadBooks(): Promise<number>;

  observeTotalReadTime(): Promise<number>;

  observeRecentBooks(limit: number): Promise<HomeReadingBook[]>;

  observeDailyGoal(defaultMinutes: number): Promise<number>;

  updateDailyGoal(minutes: number): Promise<void>;

  observeSelectedSourceSetUrl(): Promise<string | null>;

  updateSelectedSourceSetUrl(sourceUrl: string): Promise<void>;

  observeVisibleSections(): Promise<Set<string>>;

  updateVisibleSections(sections: Set<string>): Promise<void>;
}

export class HomeDashboardUseCase {
  private readonly gateway: HomeDashboardGateway;
  private readonly clock: HomeDashboardClock;

  constructor(gateway: HomeDashboardGateway, clock: HomeDashboardClock) {
    this.gateway = gateway;
    this.clock = clock;
  }

  /** 上游五路 combine 的快照版（见文件头 TODO 2）。 */
  async observe(): Promise<HomeDashboard> {
    const startOfDay: number = this.startOfTodayMillis();
    const totalBooks: number = await this.gateway.observeTotalReadBooks();
    const totalTime: number = await this.gateway.observeTotalReadTime();
    const todayTime: number = await this.gateway.observeReadTime(startOfDay);
    const recentBooks: HomeReadingBook[] = await this.gateway.observeRecentBooks(RECENT_BOOK_LIMIT);
    const dailyGoal: number = await this.gateway.observeDailyGoal(DEFAULT_DAILY_READING_GOAL_MINUTES);
    const goal: number = Math.min(Math.max(dailyGoal, 1), MAX_DAILY_READING_GOAL_MINUTES);
    return new HomeDashboard(totalBooks, totalTime, todayTime, goal, recentBooks);
  }

  async updateDailyGoal(minutes: number): Promise<void> {
    await this.gateway.updateDailyGoal(Math.min(Math.max(minutes, 1), MAX_DAILY_READING_GOAL_MINUTES));
  }

  async observeSelectedSourceSetUrl(): Promise<string | null> {
    return this.gateway.observeSelectedSourceSetUrl();
  }

  async observeVisibleSections(): Promise<Set<string>> {
    return this.gateway.observeVisibleSections();
  }

  async updateSelectedSourceSetUrl(sourceUrl: string): Promise<void> {
    await this.gateway.updateSelectedSourceSetUrl(sourceUrl);
  }

  async updateVisibleSections(sections: Set<string>): Promise<void> {
    await this.gateway.updateVisibleSections(sections);
  }

  /** 上游 currentDate() 的「今天零点」：本地时区当天 00:00。 */
  private startOfTodayMillis(): number {
    const date: Date = new Date(this.clock.nowMillis());
    date.setHours(0, 0, 0, 0);
    return date.getTime();
  }
}
