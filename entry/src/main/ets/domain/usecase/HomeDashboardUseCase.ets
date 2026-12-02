/**
 * 上游 domain/usecase/HomeDashboardUseCase.kt（91 行）的 1:1 落地。
 *
 * 本轮收口：模型与端口改为从 domain/model/HomeDashboard.ets 与 domain/gateway/HomeDashboardGateway.ets
 * 导入（删掉此前内联的 HomeReadingBook / HomeDashboard / HomeDashboardSection），
 * 并把 observeReadTime 的参数改回上游的「日期字符串」（此前误传当天零点毫秒）。
 *
 * 仍存的语义缺口（登记，不假装）：上游 observe(): Flow<HomeDashboard> 是五路 combine 的持续流
 * （含跨零点自动切日期），本端按 Flow→Promise 降级为一次性快照；需要刷新时由调用方重查。
 */
import {
  DEFAULT_DAILY_READING_GOAL_MINUTES,
  HomeDashboard,
  HomeDashboardSection,
  HomeReadingBook,
  MAX_DAILY_READING_GOAL_MINUTES,
} from '../model/HomeDashboard';
import { HomeDashboardGateway } from '../gateway/HomeDashboardGateway';

export { DEFAULT_DAILY_READING_GOAL_MINUTES, MAX_DAILY_READING_GOAL_MINUTES };

/** 上游 usecase 内的最近阅读本数上限（6） */
export const RECENT_BOOK_LIMIT: number = 6;

export interface HomeDashboardClock {
  nowMillis(): number;
}

export class HomeDashboardUseCase {
  private readonly gateway: HomeDashboardGateway;
  private readonly clock: HomeDashboardClock;

  constructor(gateway: HomeDashboardGateway, clock: HomeDashboardClock) {
    this.gateway = gateway;
    this.clock = clock;
  }

  /** 上游五路 combine 的快照版 */
  async observe(): Promise<HomeDashboard> {
    const today: string = this.currentDateString();
    const totalBooks: number = await this.gateway.observeTotalReadBooks();
    const totalTime: number = await this.gateway.observeTotalReadTime();
    const todayTime: number = await this.gateway.observeReadTime(today);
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

  async observeVisibleSections(): Promise<Set<HomeDashboardSection>> {
    return this.gateway.observeVisibleSections();
  }

  async updateSelectedSourceSetUrl(sourceUrl: string): Promise<void> {
    await this.gateway.updateSelectedSourceSetUrl(sourceUrl);
  }

  async updateVisibleSections(sections: Set<HomeDashboardSection>): Promise<void> {
    await this.gateway.updateVisibleSections(sections);
  }

  /**
   * 上游 currentDate().emit(now.toLocalDateTime(zone).date.toString())：本地时区当天日期，
   * kotlinx LocalDate.toString() 即 ISO yyyy-MM-dd。
   */
  private currentDateString(): string {
    const date: Date = new Date(this.clock.nowMillis());
    const year: number = date.getFullYear();
    const month: number = date.getMonth() + 1;
    const day: number = date.getDate();
    return year + '-' + (month < 10 ? '0' + month : month.toString()) + '-'
      + (day < 10 ? '0' + day : day.toString());
  }
}
