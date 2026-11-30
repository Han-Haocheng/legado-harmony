/**
 * 上游 domain/model/HomeDashboard.kt（48 行）的 1:1 落地。
 *
 * 形态差异（C 类，与全仓同口径）：
 *  - Kotlin data class -> class + readonly 字段 + 全参构造（与 data/entities 一致）；
 *  - Kotlin enum class HomeDashboardSection(val storageValue) -> class 静态实例 + readonly storageValue，
 *    `entries` 以静态数组保留（上游 entries 是枚举值列表），`fromStorage` 逐字照抄；
 *  - DEFAULT_HOME_DASHBOARD_SECTIONS: Set<...> 用 Set 保留（上游 Set 语义）。
 *
 * 注意：domain/usecase/HomeDashboardUseCase.ets 里另有一份内联的同名投影（先于本文件落地），
 * 两者内容一致但**不共享**；接线时应让 usecase 改从本文件导入，避免两份真相（见批次报告）。
 */
export class HomeReadingBook {
  readonly bookUrl: string | null;
  readonly name: string;
  readonly author: string;
  readonly origin: string | null;
  readonly coverPath: string | null;
  readonly chapterTitle: string | null;
  readonly chapterProgress: number | null;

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
  readonly totalReadBooks: number;
  readonly totalReadTimeMillis: number;
  readonly todayReadTimeMillis: number;
  readonly dailyGoalMinutes: number;
  readonly recentBooks: HomeReadingBook[];

  constructor(totalReadBooks: number, totalReadTimeMillis: number, todayReadTimeMillis: number,
    dailyGoalMinutes: number, recentBooks: HomeReadingBook[]) {
    this.totalReadBooks = totalReadBooks;
    this.totalReadTimeMillis = totalReadTimeMillis;
    this.todayReadTimeMillis = todayReadTimeMillis;
    this.dailyGoalMinutes = dailyGoalMinutes;
    this.recentBooks = recentBooks;
  }
}

/** 上游 enum class HomeDashboardSection(val storageValue: String) */
export class HomeDashboardSection {
  readonly storageValue: string;

  private constructor(storageValue: string) {
    this.storageValue = storageValue;
  }

  static readonly RECENT_BOOK: HomeDashboardSection = new HomeDashboardSection('recent_book');
  static readonly TOTAL_READ_BOOKS: HomeDashboardSection = new HomeDashboardSection('total_read_books');
  static readonly TOTAL_READ_TIME: HomeDashboardSection = new HomeDashboardSection('total_read_time');
  static readonly RECENT_BOOKS: HomeDashboardSection = new HomeDashboardSection('recent_books');
  static readonly DAILY_GOAL: HomeDashboardSection = new HomeDashboardSection('daily_goal');
  static readonly WEB_DAV_BACKUP: HomeDashboardSection = new HomeDashboardSection('webdav_backup');

  /** 上游 entries：枚举值列表（声明顺序即枚举顺序） */
  static readonly entries: HomeDashboardSection[] = [
    HomeDashboardSection.RECENT_BOOK,
    HomeDashboardSection.TOTAL_READ_BOOKS,
    HomeDashboardSection.TOTAL_READ_TIME,
    HomeDashboardSection.RECENT_BOOKS,
    HomeDashboardSection.DAILY_GOAL,
    HomeDashboardSection.WEB_DAV_BACKUP,
  ];

  /**
   * 上游 companion fun fromStorage(value: String): Set<HomeDashboardSection>
   * 空串/全无匹配 -> 返回全部（上游 ifEmpty { entries.toSet() }）。
   */
  static fromStorage(value: string): Set<HomeDashboardSection> {
    const stored: string[] = value.split(',').map((part: string) => part.trim());
    const sections: Set<HomeDashboardSection> = new Set<HomeDashboardSection>();
    for (const item of stored) {
      for (const section of HomeDashboardSection.entries) {
        if (section.storageValue === item) {
          sections.add(section);
        }
      }
    }
    if (sections.size === 0) {
      for (const section of HomeDashboardSection.entries) {
        sections.add(section);
      }
    }
    return sections;
  }
}

/** 上游 val DEFAULT_HOME_DASHBOARD_SECTIONS: Set<HomeDashboardSection> = entries.toSet() */
export const DEFAULT_HOME_DASHBOARD_SECTIONS: Set<HomeDashboardSection> =
  new Set<HomeDashboardSection>(HomeDashboardSection.entries);

export const DEFAULT_DAILY_READING_GOAL_MINUTES: number = 30;
export const MAX_DAILY_READING_GOAL_MINUTES: number = 24 * 60;
