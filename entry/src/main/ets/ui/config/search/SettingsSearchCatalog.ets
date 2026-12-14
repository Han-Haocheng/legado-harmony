import { ConfigRoutes } from '../ConfigNav';
import { SettingPageBucket, SettingPageInfo, SettingSearchEntry, SettingSpec } from './SettingSpec';
import { PENDING_BUCKETS } from './PendingSpecs';
import { READ_SETTING_SPECS } from '../readConfig/ReadConfigScreen';
import { THEME_SETTING_SPECS } from '../themeConfig/ThemeConfigScreen';
import { OTHER_SETTING_SPECS } from '../otherConfig/OtherConfigScreen';
import { DOWNLOAD_CACHE_SETTING_SPECS } from '../downloadCacheConfig/DownloadCacheConfigScreen';
import { BACKUP_SETTING_SPECS } from '../backupConfig/BackupConfigScreen';
import { TRANSLATION_SETTING_SPECS } from '../translation/TranslationConfigScreen';
import { LAB_SETTING_SPECS } from '../labConfig/LabConfigScreen';
import { MANGA_SETTING_SPECS } from '../mangaConfig/MangaConfigScreen';
import { COVER_SETTING_SPECS } from '../coverConfig/CoverConfigScreen';
import { BUBBLE_SETTING_SPECS } from '../bubbleConfig/BubbleConfigScreen';
import { AI_SETTING_SPECS } from '../ai/AiConfigScreen';
import { AI_SUMMARY_SETTING_SPECS } from '../ai/AiSummaryConfigScreen';
import { AI_PROMPT_SETTING_SPECS } from '../ai/AiPromptConfigScreen';
import { THEME_MANAGE_SETTING_SPECS } from '../themeManage/ThemeManageScreen';

/**
 * 设置搜索索引的聚合点。
 * Kotlin 源: feature/settings/search/SettingsSearchCatalog.kt（页面表 + item 表）
 *            + SettingsSearchScreen.kt 里 `reading + fixed` 那一段（path / description / keywords 的拼法）。
 *
 * 索引来源分两半：
 *   1) 已移植页：各屏文件导出的 `XXX_SETTING_SPECS`（清单与渲染同处一文件，新增项只改一处）；
 *   2) 未移植页：PendingSpecs.ets 的 `PENDING_BUCKETS`（从上游 catalog 抄来，页面移植时随之搬走）。
 *
 * path 拼法照上游：
 *   已移植且有分组 → "页面 › 分组"；已移植无分组 → 页面标题；未移植页 → 页面标题（点进去是占位页）。
 * keywords 照上游：Theme/CustomTheme/ThemeManage 三页统一给 settings_search_theme_keywords，
 *   Other 页给 settings_search_advanced_keywords，其余为空。
 */
export class SettingsSearchCatalog {
  /** 上游 R.string.settings_search_theme_keywords：外观 主题 皮肤 界面 个性化 */
  private static readonly THEME_KEYWORDS: string = '外观 主题 皮肤 界面 个性化';
  /** 上游 R.string.settings_search_advanced_keywords：高级 其他 通用 语言 更新 网页服务 */
  private static readonly ADVANCED_KEYWORDS: string = '高级 其他 通用 语言 更新 网页服务';
  /** 上游 R.string.settings_search_path = "%1$s › %2$s" */
  private static readonly PATH_SEPARATOR: string = ' › ';

  /** 已移植页的 bucket（顺序 = 首页入口顺序，未移植页接在后面） */
  static portedBuckets(): SettingPageBucket[] {
    return [
      // 顺序 = 首页目录顺序（issue #278：对齐上游 ConfigNavScreen.kt 13 入口），未移植页接在后面
      new SettingPageBucket(
        new SettingPageInfo(ConfigRoutes.THEME, '外观', 'ui/config/themeConfig/ThemeConfigScreen.kt', true),
        THEME_SETTING_SPECS),
      new SettingPageBucket(
        new SettingPageInfo(ConfigRoutes.OTHER, '高级', 'ui/config/otherConfig/OtherConfigScreen.kt', true),
        OTHER_SETTING_SPECS),
      new SettingPageBucket(
        new SettingPageInfo(ConfigRoutes.READ, '阅读界面', 'ui/config/readConfig/ReadConfigScreen.kt', true),
        READ_SETTING_SPECS),
      new SettingPageBucket(
        new SettingPageInfo(ConfigRoutes.MANGA, '漫画设置', 'feature/settings/manga/MangaConfigScreen.kt', true),
        MANGA_SETTING_SPECS),
      new SettingPageBucket(
        new SettingPageInfo(ConfigRoutes.COVER, '封面设置', 'ui/config/coverConfig/CoverConfigScreen.kt', true),
        COVER_SETTING_SPECS),
      new SettingPageBucket(
        new SettingPageInfo(ConfigRoutes.BUBBLE, '段评气泡', 'ui/config/bubble/BubbleConfigScreen.kt', true),
        BUBBLE_SETTING_SPECS),
      new SettingPageBucket(
        new SettingPageInfo(ConfigRoutes.DOWNLOAD_CACHE, '下载与缓存',
          'ui/config/downloadCacheConfig/DownloadCacheConfigScreen.kt', true),
        DOWNLOAD_CACHE_SETTING_SPECS),
      new SettingPageBucket(
        new SettingPageInfo(ConfigRoutes.BACKUP, '备份与恢复', 'ui/config/backupConfig/BackupConfigScreen.kt', true),
        BACKUP_SETTING_SPECS),
      new SettingPageBucket(
        new SettingPageInfo(ConfigRoutes.AI, 'AI 设置', 'ui/config/ai/AiConfigScreen.kt', true),
        AI_SETTING_SPECS),
      new SettingPageBucket(
        new SettingPageInfo(ConfigRoutes.TRANSLATION, '翻译设置',
          'ui/config/translation/TranslationConfigScreen.kt', true),
        TRANSLATION_SETTING_SPECS),
      new SettingPageBucket(
        new SettingPageInfo(ConfigRoutes.LAB, '实验室', 'ui/config/labConfig/LabConfigScreen.kt', true),
        LAB_SETTING_SPECS),
    new SettingPageBucket(
        // 2026-12-14（issue #278）：章节梗概 / 提示词两页已移植（真接 AiProfileRepository），
        // bucket 从 PendingSpecs 移入本表，route 直达对应屏（ConfigHost 的 AI_SUMMARY / AI_PROMPT 分支）。
        new SettingPageInfo(ConfigRoutes.AI_SUMMARY, '章节梗概配置', 'ui/config/ai/summary/AiSummaryConfigScreen.kt', true),
        AI_SUMMARY_SETTING_SPECS),
    new SettingPageBucket(
        new SettingPageInfo(ConfigRoutes.AI_PROMPT, '提示词设置', 'ui/config/ai/prompt/AiPromptConfigScreen.kt', true),
        AI_PROMPT_SETTING_SPECS),
    new SettingPageBucket(
        new SettingPageInfo(ConfigRoutes.THEME_MANAGE, '主题管理',
          'ui/config/themeManage/ThemeManageScreen.kt', true),
        THEME_MANAGE_SETTING_SPECS)
    ];
  }

  static buckets(): SettingPageBucket[] {
    const all: SettingPageBucket[] = SettingsSearchCatalog.portedBuckets();
    for (const bucket of PENDING_BUCKETS) {
      all.push(bucket);
    }
    return all;
  }

  /** 上游 SettingsSearchScreen 里 index 的构造：把 bucket 摊平成可搜索条目 */
  static entries(ui: UIContext): SettingSearchEntry[] {
    const result: SettingSearchEntry[] = [];
    for (const bucket of SettingsSearchCatalog.buckets()) {
      const page: SettingPageInfo = bucket.page;
      const pageKeywords: string = SettingsSearchCatalog.keywordsOf(page);
      for (const spec of bucket.specs) {
        result.push(SettingsSearchCatalog.entryOf(page, spec, pageKeywords, ui));
      }
    }
    return result;
  }

  private static entryOf(page: SettingPageInfo, spec: SettingSpec, pageKeywords: string,
    ui: UIContext): SettingSearchEntry {
    // 标题/分组可能是资源（titleRes / groupRes），索引构建时解析成文本，供匹配与展示
    const title: string = spec.resolvedTitle(ui);
    const group: string = spec.resolvedGroup(ui);
    const path: string = page.implemented && group.length > 0
      ? page.title + SettingsSearchCatalog.PATH_SEPARATOR + group
      : page.title;
    const keywords: string = spec.keywords.length > 0
      ? (pageKeywords.length > 0 ? spec.keywords + ' ' + pageKeywords : spec.keywords)
      : pageKeywords;
    return new SettingSearchEntry(spec.id, title, path, spec.description, keywords, page.route);
  }

  private static keywordsOf(page: SettingPageInfo): string {
    if (page.route === ConfigRoutes.OTHER) {
      return SettingsSearchCatalog.ADVANCED_KEYWORDS;
    }
    // 上游把主题相关三页（Theme / CustomTheme / ThemeManage）都归到同一组关键词；
    // 本端 CustomTheme 页已整块删除（2026-12-01），未移植页里只剩「主题管理」吃这组关键词
    if (!page.implemented) {
      return page.title === '主题管理' ? SettingsSearchCatalog.THEME_KEYWORDS : '';
    }
    return page.route === ConfigRoutes.THEME || page.route === ConfigRoutes.THEME_MANAGE
      ? SettingsSearchCatalog.THEME_KEYWORDS : '';
  }

  /** 按 route 找页面信息（占位页要显示上游路径） */
  static pageOfRoute(route: string): SettingPageInfo | null {
    for (const bucket of SettingsSearchCatalog.buckets()) {
      if (bucket.page.route === route) {
        return bucket.page;
      }
    }
    return null;
  }
}
