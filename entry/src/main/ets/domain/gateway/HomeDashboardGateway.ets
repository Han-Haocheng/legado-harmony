import { HomeDashboardSection, HomeReadingBook } from '../model/HomeDashboard';

/**
 * 上游 domain/gateway/HomeDashboardGateway.kt（20 行）的 1:1 落地。
 *
 * 形态差异：上游返回 Flow<T>（持续流）；本端无 Flow 管线，按全仓数据层口径改为 Promise<T>
 * 一次性快照，持续刷新用 SettingsRepository.subscribe / 上层重查（见 docs/known-deviations.md C 类）。
 */
export interface HomeDashboardGateway {
  observeTotalReadBooks(): Promise<number>;

  observeTotalReadTime(): Promise<number>;

  observeReadTime(date: string): Promise<number>;

  observeRecentBooks(limit: number): Promise<HomeReadingBook[]>;

  observeDailyGoal(defaultValue: number): Promise<number>;

  observeSelectedSourceSetUrl(): Promise<string | null>;

  observeVisibleSections(): Promise<Set<HomeDashboardSection>>;

  updateDailyGoal(minutes: number): Promise<void>;

  updateSelectedSourceSetUrl(sourceUrl: string): Promise<void>;

  updateVisibleSections(sections: Set<HomeDashboardSection>): Promise<void>;
}
