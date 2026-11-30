import { ReadRecordDao } from '../dao/ReadRecordDao';
import { SettingsRepository } from '../SettingsRepository';
import { HomeDashboardGateway } from '../../domain/gateway/HomeDashboardGateway';
import {
  DEFAULT_HOME_DASHBOARD_SECTIONS,
  HomeDashboardSection,
  HomeReadingBook,
} from '../../domain/model/HomeDashboard';
import { HomeRecentBookRow } from '../entities/readRecord/HomeRecentBookRow';
import { LocalPreferenceKeys } from '../../constant/LocalPreferenceKeys';

/**
 * 上游 data/repository/HomeDashboardRepository.kt（95 行）的 1:1 落地。
 *
 * 依赖端口（均已就位，未造假）：
 *  - ReadRecordDao.getTotalReadTime / observeTotalReadBookCount / observeReadTimeByDate /
 *    observeRecentHomeBooks（本轮补进 data/dao/ReadRecordDao.ets + data/ReadRecordDaoImpl.ets）；
 *  - SettingsRepository（data/SettingsRepository.ets）——上游泛型 getPreference/updatePreference
 *    在本端不存在（见该文件头「形态差异」），按值类型换成 getInt/putInt、getString/putString，
 *    键空间仍用 LocalPreferenceKeys 的三个同名键，语义一一对应。
 *
 * Flow→Promise：上游每个 observeXxx 是 Flow，本端一次性快照。
 */
export class HomeDashboardRepository implements HomeDashboardGateway {
  private readonly readRecordDao: ReadRecordDao;
  private readonly localPreferencesRepository: SettingsRepository;

  constructor(readRecordDao: ReadRecordDao, localPreferencesRepository: SettingsRepository) {
    this.readRecordDao = readRecordDao;
    this.localPreferencesRepository = localPreferencesRepository;
  }

  async observeTotalReadBooks(): Promise<number> {
    return await this.readRecordDao.observeTotalReadBookCount();
  }

  async observeTotalReadTime(): Promise<number> {
    const total: number | null = await this.readRecordDao.getTotalReadTime();
    return total === null ? 0 : total;
  }

  async observeReadTime(date: string): Promise<number> {
    const readTime: number | null = await this.readRecordDao.observeReadTimeByDate(date);
    return readTime === null ? 0 : readTime;
  }

  async observeRecentBooks(limit: number): Promise<HomeReadingBook[]> {
    const rows: HomeRecentBookRow[] = await this.readRecordDao.observeRecentHomeBooks(limit);
    const books: HomeReadingBook[] = [];
    for (const row of rows) {
      // 上游：customCoverUrl 非空则用它，否则用 coverUrl（isNullOrEmpty 即空串也算空）
      let coverPath: string | null = row.coverUrl;
      if (row.customCoverUrl !== null && row.customCoverUrl.length > 0) {
        coverPath = row.customCoverUrl;
      }
      // 上游：totalChapterNum 非空且 > 0 且 chapterIndex 非空才有进度，否则 null
      let chapterProgress: number | null = null;
      const totalChapterNum: number | null = row.totalChapterNum;
      const chapterIndex: number | null = row.chapterIndex;
      if (totalChapterNum !== null && totalChapterNum > 0 && chapterIndex !== null) {
        const clamped: number = Math.min(Math.max(chapterIndex + 1, 0), totalChapterNum);
        chapterProgress = clamped / totalChapterNum;
      }
      books.push(new HomeReadingBook(row.bookUrl, row.recordName, row.recordAuthor, row.origin,
        coverPath, row.chapterTitle, chapterProgress));
    }
    return books;
  }

  async observeDailyGoal(defaultValue: number): Promise<number> {
    return await this.localPreferencesRepository.getInt(LocalPreferenceKeys.DAILY_READING_GOAL_MINUTES,
      defaultValue);
  }

  async observeSelectedSourceSetUrl(): Promise<string | null> {
    const value: string = await this.localPreferencesRepository.getString(
      LocalPreferenceKeys.HOME_SOURCE_SET_URL, '');
    // 上游 it.takeIf(String::isNotBlank)：空/空白 -> null（原值不回传，避免空白串冒充已选源）
    return value.trim().length > 0 ? value : null;
  }

  async observeVisibleSections(): Promise<Set<HomeDashboardSection>> {
    const defaultStorage: string = HomeDashboardRepository.defaultSectionsStorage();
    const value: string = await this.localPreferencesRepository.getString(
      LocalPreferenceKeys.HOME_DASHBOARD_SECTIONS, defaultStorage);
    return HomeDashboardSection.fromStorage(value);
  }

  async updateDailyGoal(minutes: number): Promise<void> {
    await this.localPreferencesRepository.putInt(LocalPreferenceKeys.DAILY_READING_GOAL_MINUTES, minutes);
  }

  async updateSelectedSourceSetUrl(sourceUrl: string): Promise<void> {
    await this.localPreferencesRepository.putString(LocalPreferenceKeys.HOME_SOURCE_SET_URL, sourceUrl);
  }

  async updateVisibleSections(sections: Set<HomeDashboardSection>): Promise<void> {
    // 上游：entries.filter(sections::contains).joinToString(",") { it.storageValue }
    const ordered: string[] = [];
    for (const section of HomeDashboardSection.entries) {
      if (sections.has(section)) {
        ordered.push(section.storageValue);
      }
    }
    await this.localPreferencesRepository.putString(LocalPreferenceKeys.HOME_DASHBOARD_SECTIONS, ordered.join(','));
  }

  /** 上游 defaultValue = DEFAULT_HOME_DASHBOARD_SECTIONS.joinToString(",") { it.storageValue } */
  private static defaultSectionsStorage(): string {
    const values: string[] = [];
    for (const section of DEFAULT_HOME_DASHBOARD_SECTIONS) {
      values.push(section.storageValue);
    }
    return values.join(',');
  }
}
