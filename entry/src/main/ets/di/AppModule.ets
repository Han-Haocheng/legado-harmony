import { common } from '@kit.AbilityKit';
import { relationalStore } from '@kit.ArkData';
import { Logger } from '../utils/AppLog';
import { Book } from '../data/entities/Book';
import { WebBook } from '../model/webBook/WebBook';
import { BookHelp } from '../help/book/BookHelp';
import { AudioPlay, audioPlay } from '../model/audio/AudioPlay';
import { AudioPlayService, audioPlayService } from '../service/audio/AudioPlayService';
import { AudioPlayUiState } from '../feature/audio/AudioPlayContract';
import { AudioPlayViewModel } from '../feature/audio/AudioPlayViewModel';
import { AudioPlayBookLookup, createAudioPlayViewModel } from '../feature/audio/AudioPlayWiring';
import { BookType } from '../constant/BookType';
import { BookRepository } from '../data/repository/BookRepository';
import { BookChapterDao } from '../data/dao/BookChapterDao';
import { AppConfigStoreDao } from '../data/dao/AppConfigStoreDao';
import { ConfigValue, compatDsLong } from '../help/config/ConfigPrefs';
import { ReplaceRuleDao } from '../data/dao/ReplaceRuleDao';
import { BookmarkDao } from '../data/dao/BookmarkDao';
import { BookMarkingDao } from '../data/dao/BookMarkingDao';
import { BookGroupDao } from '../data/dao/BookGroupDao';
import { TxtTocRuleDao } from '../data/dao/TxtTocRuleDao';
import { BookSourceRepository } from '../data/repository/BookSourceRepository';
import { BookParser } from '../service/BookParser';
import { PdfBookParser } from '../service/PdfBookParser';
import { MobiBookParser } from '../service/MobiBookParser';
import { AppDatabase } from '../data/AppDatabase';
import { BookRepositoryImpl } from '../data/BookRepositoryImpl';
import { BookChapterDaoImpl } from '../data/BookChapterDaoImpl';
import { AppConfigStoreDaoImpl } from '../data/AppConfigStoreDaoImpl';
import { ReplaceRuleDaoImpl } from '../data/ReplaceRuleDaoImpl';
import { BookmarkDaoImpl } from '../data/BookmarkDaoImpl';
import { BookMarkingDaoImpl } from '../data/BookMarkingDaoImpl';
import { SaveMarkingUseCase } from '../domain/usecase/SaveMarkingUseCase';
import { BookGroupDaoImpl } from '../data/BookGroupDaoImpl';
import { BookGroupRepository } from '../data/BookGroupRepository';
import { ReadSettingsRepository } from '../data/ReadSettingsRepository';
// 同名不同类：data/ 下是「写路径 97 setter」，data/repository/ 下才是 implements ReadSettingsGateway 的读路径。
import { ReadSettingsRepository as ReadSettingsGatewayRepository } from '../data/repository/ReadSettingsRepository';
import { WebDavReadingProgressRepository } from '../data/repository/WebDavReadingProgressRepository';
import { BackupRestoreRepository } from '../data/repository/BackupRestoreRepository';
import { WebDavBackupRepository } from '../data/repository/WebDavBackupRepository';
import { WebDavBackupUseCase } from '../domain/usecase/WebDavBackupUseCase';
import { GetReadingProgressUseCase } from '../domain/usecase/GetReadingProgressUseCase';
import { UploadReadingProgressUseCase } from '../domain/usecase/UploadReadingProgressUseCase';
import { MangaReaderDataRepository } from '../data/repository/manga/MangaReaderDataRepository';
import { ConfigPrefSettingsRepository, SettingsRepository } from '../data/SettingsRepository';
import { TxtTocRuleDaoImpl } from '../data/TxtTocRuleDaoImpl';
import { BookSourceRepositoryImpl } from '../data/BookSourceRepositoryImpl';
import { AiChatDao } from '../data/dao/AiChatDao';
import { AiChatDaoImpl } from '../data/AiChatDaoImpl';
import { AiChatRepository } from '../data/repository/AiChatRepository';
import { AiChatRepositoryPort } from '../data/repository/ai/AiChatRepositoryPort';
import { AiChatPort, AiGenerationPort } from '../domain/gateway/ai/AiChatPorts';
import { AiChatGenerationAdapter } from '../domain/gateway/ai/AiChatGenerationAdapter';
import { CacheDownloadRepository } from '../model/cache/CacheDownloadRepository';
import { RssRepository } from '../data/repository/RssRepository';
import { RssRepositoryImpl } from '../data/RssRepositoryImpl';
import { RssSourceDaoImpl } from '../data/RssSourceDaoImpl';
import { RssArticleDaoImpl } from '../data/RssArticleDaoImpl';
import { ReplaceRuleRepository } from '../data/repository/ReplaceRuleRepository';
import { ReplaceRuleRepositoryImpl } from '../data/repository/ReplaceRuleRepositoryImpl';
import { HomepageModulesRepository } from '../data/repository/HomepageModulesRepository';
import { ReadAloudVoiceRepository } from '../data/repository/ReadAloudVoiceRepository';
import { ReadAloudVoiceRepositoryImpl, ReadAloudVoiceEntityGateway } from '../data/repository/ReadAloudVoiceRepositoryImpl';
import { BookGroupRepositoryImpl } from '../data/repository/BookGroupRepositoryImpl';
import { BookshelfRepositoryImpl } from '../data/repository/BookshelfRepositoryImpl';
import { RssArticleRepositoryImpl } from '../data/repository/RssArticleRepositoryImpl';
import { RssFavoriteRepositoryImpl } from '../data/repository/RssFavoriteRepositoryImpl';
import { RssReadRecordRepositoryImpl } from '../data/repository/RssReadRecordRepositoryImpl';
import { HighlightTagRuleRepositoryImpl } from '../data/repository/HighlightTagRuleRepositoryImpl';
import { ChapterSpeechRepositoryImpl } from '../data/repository/ChapterSpeechRepositoryImpl';
import { HomepageModulesRepositoryImpl } from '../data/repository/HomepageModulesRepositoryImpl';
import { DatabaseMaintenanceRepositoryImpl } from '../data/repository/DatabaseMaintenanceRepositoryImpl';
import { RssArticleRepository } from '../data/repository/RssArticleRepository';
import { RssFavoriteRepository } from '../data/repository/RssFavoriteRepository';
import { RssReadRecordRepository } from '../data/repository/RssReadRecordRepository';
import { DatabaseMaintenanceRepository } from '../data/repository/DatabaseMaintenanceRepository';
import { HttpTtsRepository } from '../data/repository/HttpTtsRepository';
import { HttpTtsRepositoryImpl } from '../data/repository/HttpTtsRepositoryImpl';
import { MultiTtsVoicePackImporter } from '../help/tts/MultiTtsVoicePackImporter';
import { MultiTtsZlibSourceReader } from '../help/tts/MultiTtsZlibSourceReader';
import { ChapterSpeechRepository } from '../data/repository/ChapterSpeechRepository';
import { CloudTtsEngineRepository } from '../data/repository/CloudTtsEngineRepository';
import { CloudTtsCredentialCipher } from '../data/security/CloudTtsCredentialCipher';
import { HighlightTagRuleRepository } from '../data/repository/HighlightTagRuleRepository';
import { CastCapsuleStyleStore } from '../feature/reader/core/cast/CastCapsuleStyleStore';
import { DictRuleRepository } from '../data/repository/DictRuleRepository';
import { TxtTocRuleRepository } from '../data/repository/TxtTocRuleRepository';
import { TagGroupRuleRepository } from '../data/repository/TagGroupRuleRepository';
import { TagGroupRuleRepositoryImpl } from '../data/repository/TagGroupRuleRepositoryImpl';
import { DictRuleRepositoryImpl } from '../data/repository/DictRuleRepositoryImpl';
import { TxtTocRuleRepositoryImpl } from '../data/repository/TxtTocRuleRepositoryImpl';
import { RuleSubscriptionRepositoryImpl } from '../data/repository/RuleSubscriptionRepositoryImpl';
import { SyncHttpTtsCatalogUseCase } from '../domain/usecase/SyncHttpTtsCatalogUseCase';
import { SyncReadAloudVoicesUseCase } from '../domain/usecase/SyncReadAloudVoicesUseCase';
import { TagGroupRuleApplier } from '../data/repository/TagGroupRuleApplier';
import { BookGroupMutationRepository } from '../data/repository/BookGroupMutationRepository';
import { BookGroupMutationRepositoryImpl } from '../data/repository/BookGroupMutationRepositoryImpl';
import { BookImportRepository } from '../data/repository/BookImportRepository';
import { BookImportRepositoryImpl } from '../data/repository/BookImportRepositoryImpl';
import { BookExportSettingsRepository } from '../data/repository/BookExportSettingsRepository';
import { BookExportSettingsRepositoryImpl } from '../data/repository/BookExportSettingsRepositoryImpl';
import { AiTextRepositoryImpl } from '../data/repository/AiTextRepositoryImpl';
import { AiMemoryRepository } from '../data/repository/AiMemoryRepository';
import { BookmarkRepository } from '../data/repository/BookmarkRepository';
import { BookmarkRepositoryImpl } from '../data/repository/BookmarkRepositoryImpl';
import { RemoteBookRepository } from '../data/repository/RemoteBookRepository';
import { AppWebDav } from '../help/AppWebDav';
import { RemoteBook } from '../model/remote/RemoteBook';
import { RemoteBookWebDav } from '../model/remote/RemoteBookWebDav';
import { RemoteBookWebDavPlatformImpl, RemoteBookShelfPortImpl } from '../service/remote/RemoteBookPlatform';
import { RemoteBookImportBridge } from '../service/remote/RemoteBookImportBridge';
import { AppConfigStore } from '../help/config/AppConfigStore';
import { PreferKey } from '../constant/PreferKey';
import { BookContentProcessRepository } from '../data/repository/BookContentProcessRepository';
import { AiPromptPresetRepository } from '../data/repository/AiPromptPresetRepository';
import { RuleSubscriptionRepository } from '../data/repository/RuleSubscriptionRepository';
import { BookMarkingRepository } from '../data/repository/BookMarkingRepository';
import { DirectLinkSettingsRepository } from '../data/repository/OtherConfigAuxiliaryRepositories';
import { ChangeSourceSettingsRepository } from '../data/repository/ChangeSourceSettingsRepository';
import { ReadAloudSettingsRepository } from '../data/repository/ReadAloudSettingsRepository';
import { CheckSourceSettingsRepository } from '../data/repository/CheckSourceSettingsRepository';
import { BookshelfRepository } from '../data/repository/BookshelfRepository';
import { BookSourceCheckRepository } from '../data/repository/BookSourceCheckRepository';
import { ServerDao } from '../data/dao/ServerDao';
import { ServerDaoImpl } from '../data/ServerDaoImpl';
import { RuleSubDao } from '../data/dao/RuleSubDao';
import { RuleSubDaoImpl } from '../data/RuleSubDaoImpl';
import { AiMemoryDao } from '../data/dao/AiMemoryDao';
import { AiMemoryDaoImpl } from '../data/AiMemoryDaoImpl';
import { AiPromptPresetDao } from '../data/dao/AiPromptPresetDao';
import { AiPromptPresetDaoImpl } from '../data/AiPromptPresetDaoImpl';
import { BookContentProcessDao } from '../data/dao/BookContentProcessDao';
import { BookContentProcessDaoImpl } from '../data/BookContentProcessDaoImpl';
import { KeyboardAssistsDao } from '../data/dao/KeyboardAssistsDao';
import { KeyboardAssistsDaoImpl } from '../data/KeyboardAssistsDaoImpl';
import { ExactChapterPageCountDao } from '../data/dao/ExactChapterPageCountDao';
import { ExactChapterPageCountDaoImpl } from '../data/ExactChapterPageCountDaoImpl';
import { HomepageCustomSetDao } from '../data/dao/HomepageCustomSetDao';
import { HomepageCustomSetDaoImpl } from '../data/HomepageCustomSetDaoImpl';
import { ReadAloudAudioDownloadDao } from '../data/dao/ReadAloudAudioDownloadDao';
import { ReadAloudAudioDownloadDaoImpl } from '../data/ReadAloudAudioDownloadDaoImpl';
import { BookCastMemoryDao } from '../data/dao/BookCastMemoryDao';
import { BookCastMemoryDaoImpl } from '../data/BookCastMemoryDaoImpl';
import { BgmPoolDao } from '../data/dao/BgmPoolDao';
import { BgmPoolDaoImpl } from '../data/BgmPoolDaoImpl';
import { VoicePoolDao } from '../data/dao/VoicePoolDao';
import { VoicePoolDaoImpl } from '../data/VoicePoolDaoImpl';
import { ChapterRoleAssignmentDao } from '../data/dao/ChapterRoleAssignmentDao';
import { ChapterRoleAssignmentDaoImpl } from '../data/ChapterRoleAssignmentDaoImpl';
import { HighlightRuleDao } from '../data/dao/HighlightRuleDao';
import { HighlightRuleDaoImpl } from '../data/HighlightRuleDaoImpl';
import { HomepageModuleDao } from '../data/dao/HomepageModuleDao';
import { HomepageModuleDaoImpl } from '../data/HomepageModuleDaoImpl';
import { HttpTTSDao } from '../data/dao/HttpTTSDao';
import { HttpTTSDaoImpl } from '../data/HttpTTSDaoImpl';
import { ChapterSpeechDao } from '../data/dao/ChapterSpeechDao';
import { ChapterSpeechDaoImpl } from '../data/ChapterSpeechDaoImpl';
import { DictRuleDao } from '../data/dao/DictRuleDao';
import { DictRuleDaoImpl } from '../data/DictRuleDaoImpl';
import { TagGroupRuleDao } from '../data/dao/TagGroupRuleDao';
import { TagGroupRuleDaoImpl } from '../data/TagGroupRuleDaoImpl';
import { HighlightTagRuleDao } from '../data/dao/HighlightTagRuleDao';
import { HighlightTagRuleDaoImpl } from '../data/HighlightTagRuleDaoImpl';
import { CacheDaoImpl } from '../data/CacheDaoImpl';
import { BookSourceDao } from '../data/dao/BookSourceDao';
import { BookSource } from '../data/entities/BookSource';
import { BookChapter } from '../data/entities/BookChapter';
import { CacheBook } from '../model/CacheBook';
import { CacheBookServicePlatformHost, CacheBookServiceDataPortImpl } from '../service/cachebook/CacheBookServicePlatform';
import type { CacheBookServiceContext } from '../service/CacheBookService';
import { BookExportService } from '../service/bookexport/BookExportService';
import { BookSourceDaoImpl } from '../data/BookSourceDaoImpl';
import { GetChapterContentUseCase, WebBookPort } from '../domain/usecase/GetChapterContentUseCase';
import { CheckBookContentQualityUseCase } from '../domain/usecase/CheckBookContentQualityUseCase';
import { TxtBookParser } from '../service/TxtBookParser';
import { EpubBookParser } from '../service/EpubBookParser';
import { OnlineBookParser } from '../service/OnlineBookParser';
import { UmdBookParser } from '../lib/umd/UmdBookParser';
import { ImportService } from '../service/ImportService';
import { ReadBookConfig } from '../help/config/ReadBookConfig';
import { ReadStyleResolver } from '../help/config/ReadStyleResolver';
import { ReadSettings } from '../help/config/settings/ReadSettings';
import { ReadStyleRepository } from '../data/repository/ReadStyleRepository';
import { ReadStyleConfigStore } from '../data/repository/ReadStyleConfigStore';
import { BookKnowledgeDao } from '../data/dao/BookKnowledgeDao';
import { BookKnowledgeDaoImpl } from '../data/BookKnowledgeDaoImpl';
import { BookKnowledgeRepository } from '../data/repository/BookKnowledgeRepository';
import { CastCharacterDao } from '../data/dao/CastCharacterDao';
import { CastCharacterDaoImpl } from '../data/CastCharacterDaoImpl';
import { ReadAloudVoiceDao } from '../data/dao/ReadAloudVoiceDao';
import { ReadAloudVoiceDaoImpl } from '../data/ReadAloudVoiceDaoImpl';
import { HttpTtsEngineRepository } from '../data/repository/HttpTtsEngineRepository';
import { ReadAloudDeps } from '../service/audio/ReadAloudDeps';
import { BaseReadAloudService } from '../service/audio/BaseReadAloudService';
import {
  HttpTtsSourceStoreImpl,
  WriteFunctionProgressSink,
  createReadAloudChapterLoader,
} from '../service/audio/ReadAloudWiring';
import { RegexCastRuleDao } from '../data/dao/RegexCastRuleDao';
import { RegexCastRuleDaoImpl } from '../data/RegexCastRuleDaoImpl';
import { VoiceEffectDao } from '../data/dao/VoiceEffectDao';
import { VoiceEffectDaoImpl } from '../data/VoiceEffectDaoImpl';
import { BgmSceneDao } from '../data/dao/BgmSceneDao';
import { BgmSceneDaoImpl } from '../data/BgmSceneDaoImpl';
import { CloudTtsEngineDao } from '../data/dao/CloudTtsEngineDao';
import { CloudTtsEngineDaoImpl } from '../data/CloudTtsEngineDaoImpl';
import { AppShellSettingsRepository, ThemeSettingsRepository, CoverSettingsRepository, OtherSettingsRepository, DownloadCacheSettingsRepository, LabSettingsRepository, TranslationSettingsRepository, BackupSettingsRepository } from '../data/repository/FeatureSettingsRepositories';
import { HomepageSettingsRepository } from '../data/repository/HomepageSettingsRepository';
import { ImportBookSettingsRepository } from '../data/repository/ImportBookSettingsRepository';
import { SearchKeywordDao } from '../data/dao/SearchKeywordDao';
import { SearchKeywordDaoImpl } from '../data/SearchKeywordDaoImpl';
import { SearchContentHistoryDao } from '../data/dao/SearchContentHistoryDao';
import { SearchContentHistoryDaoImpl } from '../data/SearchContentHistoryDaoImpl';
import { SearchBookDao } from '../data/dao/SearchBookDao';
import { SearchBookDaoImpl } from '../data/SearchBookDaoImpl';
import { SearchRepository, SearchRepositoryImpl } from '../data/repository/SearchRepository';
import { AppLocaleRepository } from '../data/repository/AppLocaleRepository';
import { RssStarDao } from '../data/dao/RssStarDao';
import { RssStarDaoImpl } from '../data/RssStarDaoImpl';
import { RssReadRecordDao } from '../data/dao/RssReadRecordDao';
import { RssReadRecordDaoImpl } from '../data/RssReadRecordDaoImpl';
import { RssArticleDao } from '../data/dao/RssArticleDao';
import { ReadRecordDao } from '../data/dao/ReadRecordDao';
import { ReadRecordDaoImpl } from '../data/ReadRecordDaoImpl';
import { CacheDao } from '../data/dao/CacheDao';
import { AiProfileDao } from '../data/dao/AiProfileDao';
import { AiProfileDaoImpl } from '../data/AiProfileDaoImpl';
import { AiProfileRepository } from '../data/repository/AiProfileRepository';
import { BookDao } from '../data/dao/BookDao';
import { BookDaoImpl } from '../data/BookDaoImpl';
import { AiArtifactDao } from '../data/dao/AiArtifactDao';
import { AiArtifactDaoImpl } from '../data/AiArtifactDaoImpl';
import { CookieDao } from '../data/dao/CookieDao';
import { CookieDaoImpl } from '../data/CookieDaoImpl';
import { HomeDashboardRepository } from '../data/repository/HomeDashboardRepository';
import { MangaExportRepository } from '../data/repository/manga/MangaExportRepository';
import { TranslationCacheRepositoryImpl } from '../data/repository/TranslationCacheRepositoryImpl';
import { VideoContentRepository } from '../data/repository/VideoContentRepository';
import { PrivateAccessGateway } from '../domain/gateway/PrivateAccessGateway';
import { PrivateAccessRepository } from '../data/repository/PrivateAccessRepository';
import { PrivateAccessRepositoryImpl } from '../data/repository/PrivateAccessRepositoryImpl';
import { AiToolRepository } from '../data/repository/AiToolRepository';
import { BookCacheMaintenanceRepository } from '../data/repository/BookCacheMaintenanceRepository';
import { BookCacheCleanupRepository } from '../data/repository/BookCacheCleanupRepository';
import { BookCacheCleanupRepositoryImpl } from '../data/repository/BookCacheCleanupRepositoryImpl';
import { BookCacheMaintenanceRepositoryImpl } from '../data/repository/BookCacheMaintenanceRepositoryImpl';
import { BookCacheManageRepositoryImpl } from '../data/repository/BookCacheManageRepositoryImpl';
import { BookContentProcessRepositoryImpl } from '../data/repository/BookContentProcessRepositoryImpl';
import { BookCacheManageRepository } from '../data/repository/BookCacheManageRepository';
import { DictionaryRepositoryImpl } from '../data/repository/DictionaryRepositoryImpl';
import { LocalMangaLoader } from '../data/repository/manga/LocalMangaLoader';
import { ReadRecordRepositoryImpl } from '../data/ReadRecordRepositoryImpl';
import { CacheBookDownloadRepository } from '../data/repository/CacheBookDownloadRepository';
import { BookMigrationSupportImpl } from '../data/repository/BookMigrationSupportImpl';
import { MangaReaderActionRepository } from '../data/repository/manga/MangaReaderActionRepository';
import { configureCacheDir, configureFilesDir } from '../help/DirectLinkUpload';
import { VideoBookPreloader, VideoBookPreloaderDeps } from '../help/book/VideoBookPreloader';
import { installCacheManagerDao, installCacheRoot } from '../help/CacheManager';
import { CookieStore } from '../help/http/CookieStore';
import { HttpHelper, HttpSettings } from '../help/http/HttpHelper';
import { OhosCacheFileSystem } from '../help/http/CacheFileSystemOhos';
import { DownloadCacheSettings } from '../help/config/settings/DownloadCacheSettings';

/**
 * 应用级服务装配点（上游 di/appModule.kt 的鸿蒙对应物）。UI 只依赖这里暴露的接口，不直接 new 实现。
 * 由 EntryAbility.onCreate 调用 init 完成初始化。
 */
export class AppModule {
  /** 听书播放状态机（数据面 1:1：model/AudioPlay.kt；host 由播放服务接线时注入） */
  static readonly audioPlay: AudioPlay = audioPlay;
  /** 听书播放服务（控制层：service/audio/AudioPlayService.ets；上游 AudioPlayService.kt） */
  static readonly audioPlayService: AudioPlayService = audioPlayService;
  /** 听书控制层协议的状态（feature/audio/AudioPlayContract.ets；ViewModel 落地前先由 DI 持有） */
  static readonly audioPlayUiState: AudioPlayUiState = new AudioPlayUiState();
  /** 听书 ViewModel（Coordinator 落地后由宿主注入 coordinator/settings/findBook 再构造） */
  static audioPlayViewModel: AudioPlayViewModel | null = null;
  /** 听书 ViewModel 的书籍查找（进入播放页前 setBook 注入当前书） */
  static readonly audioPlayBookLookup: AudioPlayBookLookup = new AudioPlayBookLookup();

  /** 构造听书 ViewModel（ViewModel/Coordinator/Wiring 由此进入编译面与运行面） */
  static buildAudioPlayViewModel(): AudioPlayViewModel {
    return createAudioPlayViewModel(AppModule.audioPlayBookLookup, AppModule.chapters, AppModule.book);
  }
  private static initialized: boolean = false;
  /** 应用上下文（上游 di/appModule.kt 里由 Android 注入的 applicationContext 的对应物）；init 时赋值 */
  private static appContext: common.UIAbilityContext | null = null;
  private static bookRepo: BookRepository | null = null;
  private static chapterRepo: BookChapterDao | null = null;
  private static settingsRepo: AppConfigStoreDao | null = null;
  private static replaceRuleRepo: ReplaceRuleDao | null = null;
  private static bookmarkRepo: BookmarkDao | null = null;
  private static markingRepo: BookMarkingDao | null = null;
  /** 划线笔记用例（上游 domain/usecase/SaveMarkingUseCase.kt；薄封装它的 DAO） */
  private static saveMarkingUc: SaveMarkingUseCase | null = null;
  private static bookGroupRepo: BookGroupDao | null = null;
  private static txtTocRuleRepo: TxtTocRuleDao | null = null;
  private static knowledgeRepo: BookKnowledgeDao | null = null;
  private static castCharactersRepo: CastCharacterDao | null = null;
  private static readAloudVoicesRepo: ReadAloudVoiceDao | null = null;
  private static regexCastRulesRepo: RegexCastRuleDao | null = null;
  private static voiceEffectsRepo: VoiceEffectDao | null = null;
  private static bgmScenesRepo: BgmSceneDao | null = null;
  private static cloudTtsEnginesRepo: CloudTtsEngineDao | null = null;
  /** 上游 data/security/CloudTtsCredentialCipher.kt 的产品落地；零参构造，HUKS 密钥别名内置 */
  private static cloudTtsCredentialCipherInstance: CloudTtsCredentialCipher | null = null;
  /** 上游 data/repository/CloudTtsEngineRepository.kt 的产品落地（凭据加密落库；implements CloudTtsEngineGateway） */
  private static cloudTtsEngineRepositoryInstance: CloudTtsEngineRepository | null = null;
  private static bookSourceRepo: BookSourceRepository | null = null;
  private static aiChatDao: AiChatDao | null = null;
  /** AI 会话仓储（上游 data/repository/AiChatRepository.kt 的产品落地；全依赖有真身） */
  private static aiChatRepo: AiChatRepository | null = null;
  /** 上面那个仓储的 UI 端口实现（AiChatModel 认的就是这个接口） */
  private static aiChatUiPort: AiChatRepositoryPort | null = null;
  /** AI 对话生成端口单例（AiChatGenerationAdapter；ArkTS 对话页用；见 get aiChatGenerationOrNull） */
  private static aiChatGenerationPort: AiGenerationPort | null = null;
  /**
   * 缓存下载仓储（上游 model/cache/CacheDownloadRepository.kt）。
   * 只装配、暂无调用方，且两个端口（BookCachePort / ContentDownloadPort）还没有产品实现：
   * 用到端口的方法会抛可读错误，不会静默返回假值。
   */
  private static cacheDownloadRepo: CacheDownloadRepository | null = null;
  /** CacheBookService 平台宿主（卡 A，issue #773）：通知/长时任务/wantAgent/内存/日志 + 进程内服务实例生命周期 */
  private static cacheBookServiceHostInstance: CacheBookServicePlatformHost | null = null;
  /** 导出执行面（issue #155；parserOf/isLocalBook 以函数注入避免 di 循环 import） */
  private static bookExportServiceInstance: BookExportService | null = null;
  /** 知识仓库（上游 data/repository/BookKnowledgeRepository.kt；懒构造，装配 BookKnowledgeDao） */
  private static bookKnowledgeRepositoryInstance: BookKnowledgeRepository | null = null;
  /** RSS 源仓储（上游 data/repository/RssRepository.kt；实现见 data/RssRepositoryImpl.ets） */
  private static rssRepo: RssRepository | null = null;
  /** 章节正文用例的书源读取口（上游 GetChapterContentUseCase 的 bookSourceDao） */
  private static chapterSourceDao: BookSourceDao | null = null;
  /** 章节正文用例（上游 domain/usecase/GetChapterContentUseCase.kt） */
  private static chapterContentUc: GetChapterContentUseCase | null = null;
  /** 内容质量检测用例（上游 domain/usecase/CheckBookContentQualityUseCase.kt） */
  private static qualityUc: CheckBookContentQualityUseCase | null = null;
  private static importSvc: ImportService | null = null;
  private static txtParser: BookParser | null = null;
  private static epubParser: BookParser | null = null;
  private static umdParser: BookParser | null = null;
  private static pdfParser: BookParser | null = null;
  private static mobiParser: BookParser | null = null;

  // ── 收口接线 第 1 批（2026-11-30）：20 个 data/*DaoImpl ──────────────────────
  // 这些实现此前没有任何静态 import，reach 根本不编译它们（入边 0）；在此 new 出来
  // 即把文件拉进编译图。构造函数统一是 (store: relationalStore.RdbStore)，无其它依赖。
  // 其中 10 个是历史遗留（2026-11-21 入库、一直未接线）的 DAO 实现。
  /** 上游 data/dao/ServerDao.kt 的实现（data/ServerDaoImpl.ets；RdbStore 直用） */
  private static serverDao: ServerDao | null = null;
  /** 上游 data/dao/RuleSubDao.kt 的实现（data/RuleSubDaoImpl.ets；RdbStore 直用） */
  private static ruleSubDao: RuleSubDao | null = null;
  /** 上游 data/dao/AiMemoryDao.kt 的实现（data/AiMemoryDaoImpl.ets；RdbStore 直用） */
  private static aiMemoryDao: AiMemoryDao | null = null;
  /** 上游 data/dao/AiPromptPresetDao.kt 的实现（data/AiPromptPresetDaoImpl.ets；RdbStore 直用） */
  private static aiPromptPresetDao: AiPromptPresetDao | null = null;
  /** 上游 data/dao/BookContentProcessDao.kt 的实现（data/BookContentProcessDaoImpl.ets；RdbStore 直用） */
  private static bookContentProcessDao: BookContentProcessDao | null = null;
  /** 上游 data/dao/KeyboardAssistsDao.kt 的实现（data/KeyboardAssistsDaoImpl.ets；RdbStore 直用） */
  private static keyboardAssistsDao: KeyboardAssistsDao | null = null;
  /** 上游 data/dao/ExactChapterPageCountDao.kt 的实现（data/ExactChapterPageCountDaoImpl.ets；RdbStore 直用） */
  private static exactChapterPageCountDao: ExactChapterPageCountDao | null = null;
  /** 上游 data/dao/HomepageCustomSetDao.kt 的实现（data/HomepageCustomSetDaoImpl.ets；RdbStore 直用） */
  private static homepageCustomSetDao: HomepageCustomSetDao | null = null;
  /** 上游 data/dao/ReadAloudAudioDownloadDao.kt 的实现（data/ReadAloudAudioDownloadDaoImpl.ets；RdbStore 直用） */
  private static readAloudAudioDownloadDao: ReadAloudAudioDownloadDao | null = null;
  /** 上游 data/dao/BookCastMemoryDao.kt 的实现（data/BookCastMemoryDaoImpl.ets；RdbStore 直用） */
  private static bookCastMemoryDao: BookCastMemoryDao | null = null;
  /** 上游 data/dao/BgmPoolDao.kt 的实现（data/BgmPoolDaoImpl.ets；RdbStore 直用） */
  private static bgmPoolDao: BgmPoolDao | null = null;
  /** 上游 data/dao/VoicePoolDao.kt 的实现（data/VoicePoolDaoImpl.ets；RdbStore 直用） */
  private static voicePoolDao: VoicePoolDao | null = null;
  /** 上游 data/dao/ChapterRoleAssignmentDao.kt 的实现（data/ChapterRoleAssignmentDaoImpl.ets；RdbStore 直用） */
  private static chapterRoleAssignmentDao: ChapterRoleAssignmentDao | null = null;
  /** 上游 data/dao/HighlightRuleDao.kt 的实现（data/HighlightRuleDaoImpl.ets；RdbStore 直用） */
  private static highlightRuleDao: HighlightRuleDao | null = null;
  /** 上游 data/dao/HomepageModuleDao.kt 的实现（data/HomepageModuleDaoImpl.ets；RdbStore 直用） */
  private static homepageModuleDao: HomepageModuleDao | null = null;
  /** 上游 data/dao/HttpTTSDao.kt 的实现（data/HttpTTSDaoImpl.ets；RdbStore 直用） */
  private static httpTtsDao: HttpTTSDao | null = null;
  /** 上游 data/dao/ChapterSpeechDao.kt 的实现（data/ChapterSpeechDaoImpl.ets；RdbStore 直用） */
  private static chapterSpeechDao: ChapterSpeechDao | null = null;
  /** 上游 data/dao/DictRuleDao.kt 的实现（data/DictRuleDaoImpl.ets；RdbStore 直用） */
  private static dictRuleDao: DictRuleDao | null = null;
  /** 上游 data/dao/TagGroupRuleDao.kt 的实现（data/TagGroupRuleDaoImpl.ets；RdbStore 直用） */
  private static tagGroupRuleDao: TagGroupRuleDao | null = null;
  /** 上游 data/dao/HighlightTagRuleDao.kt 的实现（data/HighlightTagRuleDaoImpl.ets；RdbStore 直用） */
  private static highlightTagRuleDao: HighlightTagRuleDao | null = null;


  // ── 收口接线 第 2 批（2026-11-30）：20 个 data/repository/* 实现 ────────────
  // 依赖全部取自已装配槽位（第 1 批的 DAO 与既有仓储）；无端口依赖、无平台上下文依赖。
  // 字段统一 `xxxRepositoryInstance` + 同名 `xxxRepository` getter，避免与第 1 批的 DAO 槽位混名。
  /** 上游 data/repository/ReplaceRuleRepository.kt 的实现（data/repository/ReplaceRuleRepository.ets） */
  private static replaceRuleRepositoryInstance: ReplaceRuleRepository | null = null;
  /** 上游 data/repository/HomepageModulesRepository.kt 的实现（data/repository/HomepageModulesRepository.ets） */
  private static homepageModulesRepositoryInstance: HomepageModulesRepository | null = null;
  /** 上游 data/repository/ReadAloudVoiceRepository.kt 的实现（data/repository/ReadAloudVoiceRepository.ets） */
  private static readAloudVoiceRepositoryInstance: ReadAloudVoiceRepository | null = null;
  /** 上游 data/repository/ChapterSpeechRepository.kt 的产品落地（分析行 + 分段；注册后仍无 UI 消费者） */
  private static chapterSpeechRepositoryInstance: ChapterSpeechRepository | null = null;
  /** 上游 data/repository/HighlightTagRuleRepository.kt 的实现（data/repository/HighlightTagRuleRepository.ets） */
  private static highlightTagRuleRepositoryInstance: HighlightTagRuleRepository | null = null;
  /** 上游 data/repository/DictRuleRepository.kt 的实现（data/repository/DictRuleRepository.ets） */
  private static dictRuleRepositoryInstance: DictRuleRepository | null = null;
  /** 上游 data/repository/TxtTocRuleRepository.kt 的实现（data/repository/TxtTocRuleRepository.ets） */
  private static txtTocRuleRepositoryInstance: TxtTocRuleRepository | null = null;
  /** 上游 data/repository/TagGroupRuleRepository.kt 的实现（data/repository/TagGroupRuleRepository.ets） */
  private static tagGroupRuleRepositoryInstance: TagGroupRuleRepository | null = null;
  /** 上游 data/repository/AiTextRepositoryImpl.kt 的实现（data/repository/AiTextRepositoryImpl.ets） */
  private static aiTextRepositoryInstance: AiTextRepositoryImpl | null = null;
  /** 上游 data/repository/AiMemoryRepository.kt 的实现（data/repository/AiMemoryRepository.ets） */
  private static aiMemoryRepositoryInstance: AiMemoryRepository | null = null;
  /** 上游 data/repository/BookmarkRepository.kt 的实现（data/repository/BookmarkRepository.ets） */
  private static bookmarkRepositoryInstance: BookmarkRepository | null = null;
  /** 上游 data/repository/RemoteBookRepository.kt 的实现（data/repository/RemoteBookRepository.ets） */
  private static remoteBookRepositoryInstance: RemoteBookRepository | null = null;
  /** 上游 data/repository/BookContentProcessRepository.kt 的实现（data/repository/BookContentProcessRepository.ets） */
  private static bookContentProcessRepositoryInstance: BookContentProcessRepository | null = null;
  /** 上游 data/repository/AiPromptPresetRepository.kt 的实现（data/repository/AiPromptPresetRepository.ets） */
  private static aiPromptPresetRepositoryInstance: AiPromptPresetRepository | null = null;
  /** 上游 data/repository/RuleSubscriptionRepository.kt 的实现（data/repository/RuleSubscriptionRepository.ets） */
  private static ruleSubscriptionRepositoryInstance: RuleSubscriptionRepository | null = null;
  /** 上游 data/repository/HttpTtsRepository.kt 的实现（data/repository/HttpTtsRepositoryImpl.ets；朗读源 CRUD + 目录同步） */
  private static httpTtsRepositoryInstance: HttpTtsRepository | null = null;
  /** 上游 data/repository/HttpTtsEngineRepository.kt 的实现（data/repository/HttpTtsEngineRepository.ets；朗读引擎清单的 http 源） */
  private static httpTtsEngineRepositoryInstance: HttpTtsEngineRepository | null = null;
  /** MultiTTS 语音包导入（help/tts/MultiTtsVoicePackImporter.ets + 真实 @ohos.zlib 读取端口；issue #392 接线） */
  private static multiTtsVoicePackImporterInstance: MultiTtsVoicePackImporter | null = null;
  /** 上游 data/repository/RssArticleRepository.kt 的实现 */
  private static rssArticleRepositoryInstance: RssArticleRepository | null = null;
  /** 上游 data/repository/RssFavoriteRepository.kt 的实现 */
  private static rssFavoriteRepositoryInstance: RssFavoriteRepository | null = null;
  /** 上游 data/repository/RssReadRecordRepository.kt 的实现 */
  private static rssReadRecordRepositoryInstance: RssReadRecordRepository | null = null;
  /** 上游 data/repository/DatabaseMaintenanceRepository.kt 的实现 */
  private static databaseMaintenanceRepositoryInstance: DatabaseMaintenanceRepository | null = null;
  /** 上游 data/repository/BookMarkingRepository.kt 的实现（data/repository/BookMarkingRepository.ets） */
  private static bookMarkingRepositoryInstance: BookMarkingRepository | null = null;
  /** 上游 data/repository/DirectLinkSettingsRepository.kt 的实现（data/repository/OtherConfigAuxiliaryRepositories.ets） */
  private static directLinkSettingsRepositoryInstance: DirectLinkSettingsRepository | null = null;
  /** 上游 data/repository/ChangeSourceSettingsRepository.kt 的实现（data/repository/ChangeSourceSettingsRepository.ets） */
  private static changeSourceSettingsRepositoryInstance: ChangeSourceSettingsRepository | null = null;
  /** 上游 data/repository/ReadAloudSettingsRepository.kt 的实现（data/repository/ReadAloudSettingsRepository.ets） */
  private static readAloudSettingsRepositoryInstance: ReadAloudSettingsRepository | null = null;
  /** 上游 data/repository/CheckSourceSettingsRepository.kt 的实现（data/repository/CheckSourceSettingsRepository.ets） */
  private static checkSourceSettingsRepositoryInstance: CheckSourceSettingsRepository | null = null;
  /** 上游 data/repository/BookshelfRepository.kt 的实现（data/repository/BookshelfRepository.ets） */
  private static bookshelfRepositoryInstance: BookshelfRepository | null = null;

  // ── 收口接线 第 3 批（2026-11-30）：10 个零依赖 data/repository 实现（构造器零参）──────────
  /** 上游 data/repository/FeatureSettingsRepositories.ets 的实现；构造器零参，不依赖端口/平台上下文 */
  private static appShellSettingsRepositoryInstance: AppShellSettingsRepository | null = null;
  /** 上游 data/repository/FeatureSettingsRepositories.ets 的实现；构造器零参，不依赖端口/平台上下文 */
  private static themeSettingsRepositoryInstance: ThemeSettingsRepository | null = null;
  /** 上游 data/repository/FeatureSettingsRepositories.ets 的实现；构造器零参，不依赖端口/平台上下文 */
  private static coverSettingsRepositoryInstance: CoverSettingsRepository | null = null;
  /** 上游 data/repository/FeatureSettingsRepositories.ets 的实现；构造器零参，不依赖端口/平台上下文 */
  private static otherSettingsRepositoryInstance: OtherSettingsRepository | null = null;
  /** 上游 data/repository/FeatureSettingsRepositories.ets 的实现；构造器零参，不依赖端口/平台上下文 */
  private static downloadCacheSettingsRepositoryInstance: DownloadCacheSettingsRepository | null = null;
  /** 上游 data/repository/FeatureSettingsRepositories.ets 的实现；构造器零参，不依赖端口/平台上下文 */
  private static labSettingsRepositoryInstance: LabSettingsRepository | null = null;
  /** 上游 data/repository/FeatureSettingsRepositories.ets 的实现；构造器零参，不依赖端口/平台上下文 */
  private static translationSettingsRepositoryInstance: TranslationSettingsRepository | null = null;
  /** 上游 data/repository/FeatureSettingsRepositories.ets 的实现；构造器零参，不依赖端口/平台上下文 */
  private static backupSettingsRepositoryInstance: BackupSettingsRepository | null = null;

  /** WebDAV 备份网关（data/repository/WebDavBackupRepository，implements WebDavBackupGateway）。 */
  private static webDavBackupRepositoryInstance: WebDavBackupRepository | null = null;
  /** 备份/恢复入口（data/repository/BackupRestoreRepository，implements BackupRestoreGateway；上游 di/appModule.kt:535 单例）。 */
  private static backupRestoreRepositoryInstance: BackupRestoreRepository | null = null;

  /** WebDAV 备份用例（薄编排，只转发网关；上游由 Koin 在 UI 侧取，本端落槽位）。 */
  private static webDavBackupUseCaseInstance: WebDavBackupUseCase | null = null;
  /** 上游 data/repository/HomepageSettingsRepository.ets 的实现；构造器零参，不依赖端口/平台上下文 */
  private static homepageSettingsRepositoryInstance: HomepageSettingsRepository | null = null;
  /** 上游 data/repository/ImportBookSettingsRepository.ets 的实现；构造器零参，不依赖端口/平台上下文 */
  private static importBookSettingsRepositoryInstance: ImportBookSettingsRepository | null = null;

  // ── 收口接线 第 4 批（2026-11-30）：书源校验仓储（依赖书源仓储 + 两个设置网关）──────────
  /** 上游 data/repository/BookSourceCheckRepository.kt 的实现（data/repository/BookSourceCheckRepository.ets） */
  private static bookSourceCheckRepositoryInstance: BookSourceCheckRepository | null = null;

  // ── 收口接线 第 5 批（2026-11-30）：12 个已存在但未装配的 data/*DaoImpl ──────────
  // 构造器签名与第 1 批一致（只吃 store: relationalStore.RdbStore），无端口/上下文依赖。
  // 其中 data/RssArticleDaoImpl.ets 与 data/CacheDaoImpl.ets 此前只在 init 里内联 new 过
  // （作为 rssRepo 的构造参数），既无槽位也无 getter；这里补成正式槽位。
  /** 上游 data/dao/SearchKeywordDao.kt 的实现（data/SearchKeywordDaoImpl.ets；RdbStore 直用） */
  private static searchKeywordDao: SearchKeywordDao | null = null;
  /** 上游 data/dao/SearchContentHistoryDao.kt 的实现（data/SearchContentHistoryDaoImpl.ets；RdbStore 直用） */
  private static searchContentHistoryDao: SearchContentHistoryDao | null = null;
  /** 上游 data/dao/SearchBookDao.kt 的实现（data/SearchBookDaoImpl.ets；RdbStore 直用） */
  private static searchBookDao: SearchBookDao | null = null;
  /** 上游 data/repository/SearchRepository.kt 的实现（data/repository/SearchRepository.ets；四个 DAO 装配） */
  private static searchRepositoryInstance: SearchRepository | null = null;
  /** 上游 data/repository/AppLocaleRepository.kt 的实现（data/repository/AppLocaleRepository.ets；零依赖） */
  private static appLocaleRepositoryInstance: AppLocaleRepository | null = null;
  /** 上游 data/dao/RssStarDao.kt 的实现（data/RssStarDaoImpl.ets；RdbStore 直用） */
  private static rssStarDao: RssStarDao | null = null;
  /** 上游 data/dao/RssReadRecordDao.kt 的实现（data/RssReadRecordDaoImpl.ets；RdbStore 直用） */
  private static rssReadRecordDao: RssReadRecordDao | null = null;
  /** 上游 data/dao/RssArticleDao.kt 的实现（data/RssArticleDaoImpl.ets；RdbStore 直用） */
  private static rssArticleDao: RssArticleDao | null = null;
  /** 上游 data/dao/ReadRecordDao.kt 的实现（data/ReadRecordDaoImpl.ets；RdbStore 直用） */
  private static readRecordDao: ReadRecordDao | null = null;
  /** 上游 data/dao/CacheDao.kt 的实现（data/CacheDaoImpl.ets；RdbStore 直用） */
  private static cacheDao: CacheDao | null = null;
  /** 上游 data/dao/AiProfileDao.kt 的实现（data/AiProfileDaoImpl.ets；RdbStore 直用） */
  private static aiProfileDao: AiProfileDao | null = null;
  /** AiProfileRepository 进程内单实例（见 get aiProfileRepository） */
  private static aiProfileRepoInstance: AiProfileRepository | null = null;
  /** 上游 data/dao/BookDao.kt 的实现（data/BookDaoImpl.ets；RdbStore 直用） */
  private static bookDao: BookDao | null = null;
  /** 上游 data/dao/AiArtifactDao.kt 的实现（data/AiArtifactDaoImpl.ets；RdbStore 直用） */
  private static aiArtifactDao: AiArtifactDao | null = null;
  /** 上游 data/dao/CookieDao.kt 的实现（data/CookieDaoImpl.ets；RdbStore 直用） */
  private static cookieDao: CookieDao | null = null;

  // ── 收口接线 第 6 批（2026-11-30）：首页看板 / 漫画导出 / 翻译缓存 ──────────────
  // 三个仓储的依赖分别取：既有 DAO 槽位 + 设置仓储 / 平台上下文 + 既有 DAO / 缓存根目录字符串。
  /** 上游 data/repository/SettingsRepository.kt 的落地（data/SettingsRepository.ets 的 ConfigPrefSettingsRepository）；
   *  复用 AppModule.settings（AppConfigStoreDao）当 ConfigPrefStore，不新造 store */
  private static settingsRepositoryInstance: SettingsRepository | null = null;
  /** 上游 data/repository/HomeDashboardRepository.kt 的实现（data/repository/HomeDashboardRepository.ets） */
  private static homeDashboardRepositoryInstance: HomeDashboardRepository | null = null;
  /** 上游 data/repository/manga/MangaExportRepository.kt 的实现（data/repository/manga/MangaExportRepository.ets） */
  private static mangaExportRepositoryInstance: MangaExportRepository | null = null;
  /** 上游 data/repository/TranslationCacheRepositoryImpl.kt 的实现（data/repository/TranslationCacheRepositoryImpl.ets） */
  private static translationCacheRepositoryInstance: TranslationCacheRepositoryImpl | null = null;
  /** 上游 data/repository/VideoContentRepository.kt 的实现（data/repository/VideoContentRepository.ets） */
  private static videoContentRepositoryInstance: VideoContentRepository | null = null;

  // ── 收口接线 第 7 批（2026-11-30）：私密访问网关 + AI 工具仓储 ─────────────────
  // 依赖顺序：私密访问宿主（设置仓储已就绪）→ 网关实现（只读宿主内存态）→ AI 工具仓储（8 参全齐）。
  /** 上游 data/repository/PrivateAccessRepository.kt 的落地（data/repository/PrivateAccessRepository.ets） */
  private static privateAccessRepositoryInstance: PrivateAccessRepository | null = null;
  /** 上游 domain/gateway/PrivateAccessGateway.kt 的 isGrantedNow 实现（data/repository/PrivateAccessRepositoryImpl.ets） */
  private static privateAccessGatewayInstance: PrivateAccessGateway | null = null;
  /** 上游 data/repository/AiToolRepository.kt 的实现（data/repository/AiToolRepository.ets；8 个构造参数全取自已装配槽位） */
  private static aiToolRepositoryInstance: AiToolRepository | null = null;

  // ── 收口接线 第 8 批（2026-11-30）：漫画本地加载器 / 书缓存维护 / 词典仓储 ────────
  // 三者都只依赖既有槽位或平台路径：LocalMangaLoader 只需缓存根字符串；
  // BookCacheMaintenance 取既有 book / chapters 两个 DAO；Dictionary 只要书缓存根。
  // 书缓存根与上游 BookHelp.cachePath（getExternalFilesDir(null)/book_cache）同口径：context.filesDir + '/book_cache'
  // （C 类偏差，见两文件文件头；必须与阅读链路写缓存的根一致，故本类统一算一次后注入）。
  /** 上游 data/repository/manga/LocalMangaLoader.kt 的实现（data/repository/manga/LocalMangaLoader.ets） */
  private static localMangaLoaderInstance: LocalMangaLoader | null = null;
  /** 上游 data/repository/BookCacheMaintenanceRepository.kt 的实现（data/repository/BookCacheMaintenanceRepository.ets） */
  private static bookCacheMaintenanceRepositoryInstance: BookCacheMaintenanceRepository | null = null;
  /** 上游 data/repository/BookCacheCleanupRepository.kt 的实现（ClearBookCacheUseCase 的网关） */
  private static bookCacheCleanupRepositoryInstance: BookCacheCleanupRepository | null = null;
  /** 上游 data/repository/BookCacheManageRepository.kt 的实现（缓存管理页读面） */
  private static bookCacheManageRepositoryInstance: BookCacheManageRepository | null = null;
  /** 上游 data/repository/DictionaryRepositoryImpl.kt 的实现（data/repository/DictionaryRepositoryImpl.ets） */
  private static dictionaryRepositoryInstance: DictionaryRepositoryImpl | null = null;

  // ── 收口接线 第 9 批（2026-11-30）：漫画动作仓储 + 它的四个依赖槽位 ──────────────
  // MangaReaderActionRepository（上游 data/repository/manga/MangaReaderActionRepository.kt，260 行）要 7 个构造参数：
  // context / book DAO / bookSource DAO / bookChapter DAO / 两个设置网关 / 迁移支持端口。
  // book、chapters、otherSettingsRepository、readSettingsRepository 已有槽位，本批补四个缺槽位。
  // 注意：readRecord 槽位已存在但是 ReadRecordDao（DAO 层），阅读记录**仓储**另起名 readRecordRepository，不覆盖。
  /** 上游 database.bookSourceDao 的对应槽位（data/BookSourceDaoImpl.ets）。与既有 chapterSourceDao 是两件事：
   *  后者是 setWebBookPort 用的 WebBook 章节源句柄；本槽位供漫画动作仓储这类按上游 database 取数的新调用方用 */
  private static bookSourceDaoInstance: BookSourceDao | null = null;
  /** 上游 data/repository/ReadRecordRepository.kt 的实现（data/ReadRecordRepositoryImpl.ets；store + bookDao 装配） */
  private static readRecordRepositoryInstance: ReadRecordRepositoryImpl | null = null;
  /** 上游 data/repository/CacheBookDownloadRepository.kt 的实现（data/repository/CacheBookDownloadRepository.ets；只吃 bookDao） */
  private static cacheBookDownloadInstance: CacheBookDownloadRepository | null = null;
  /** 迁移支持端口（domain/usecase/BookMigration.ets 声明）的产品实现（data/repository/BookMigrationSupportImpl.ets） */
  private static bookMigrationSupportInstance: BookMigrationSupportImpl | null = null;
  /** 上游 data/repository/manga/MangaReaderActionRepository.kt 的实现（data/repository/manga/MangaReaderActionRepository.ets） */
  private static mangaReaderActionRepositoryInstance: MangaReaderActionRepository | null = null;


  /** 在线书解析器：首次取用时按需创建（依赖的三个仓储在 init 里一起就绪） */
  private static onlineParser: BookParser | null = null;
  /**
   * 「当前阅读设置」内存快照。正文管线（help/book/ContentProcessor.ets）是同步的，
   * 而阅读设置持久化在 preferences 里（异步），所以由装配点持有最近一次的
   * `ReadBookConfig`：init 预热一次，之后每次 load / save 由 ReadConfigTrackingStore 刷新。
   * 未初始化时是默认值（chineseConverterType = 0，即不做简繁转换），不会让管线拿到 null。
   */
  private static readConfigCache: ReadBookConfig = new ReadBookConfig();

  static async init(context: common.UIAbilityContext): Promise<void> {
    if (AppModule.initialized) {
      return;
    }
    AppModule.appContext = context;
    // 上游 appCtx.externalFiles → ReadStyleResolver.configure(filesDir)（组合根注入；ReadStyleResolver
    // 不反向 import 本类，避免 AppModule→ReadBookConfig→ReadStyleResolver→AppModule 模块环）
    ReadStyleResolver.configure(context.filesDir);
    // help/DirectLinkUpload 的路径注入：上游 appCtx.filesDir / appCtx.externalCache；本端 externalCache 无对应物，
    // 与 ReadStyleRepository 等既有 C 类口径一致，用 context.cacheDir 顶替（未注入时 getRule/putConfig/压缩上传会抛错）。
    configureFilesDir((): string => context.filesDir);
    configureCacheDir((): string => context.cacheDir);
    // 朗读胶囊样式的 prefs 出口（feature/reader/core/cast/CastCapsuleStyleStore.ets；上游 Koin 里由 appCtx 现取）
    CastCapsuleStyleStore.install(context);
    try {
      await AppDatabase.init(context);
      const store: relationalStore.RdbStore = AppDatabase.getStore();
      AppModule.bookRepo = new BookRepositoryImpl(store);
      AppModule.chapterRepo = new BookChapterDaoImpl(store);
      // #796：远程书平台端口必须在任何 AppWebDav.upConfig()/RemoteBookWebDav.create 之前安装
      // （RemoteBookWebDav 构造时捕获 platformPort，晚装无效；shelf 端口供 RemoteBook.fromWebDavFile 同步查询书架）
      RemoteBookWebDav.installPlatform(new RemoteBookWebDavPlatformImpl(context.filesDir,
        (book: Book): Promise<void> => AppModule.books.update(book)));
      RemoteBook.installShelfPort(new RemoteBookShelfPortImpl(store));
      // 装饰一层：load / save 都把「当前阅读设置」同步到内存快照（正文管线的同步读取口）
      AppModule.settingsRepo = new ReadConfigTrackingStore(new AppConfigStoreDaoImpl(context));
      AppModule.replaceRuleRepo = new ReplaceRuleDaoImpl(store);
      AppModule.bookmarkRepo = new BookmarkDaoImpl(store);
      AppModule.markingRepo = new BookMarkingDaoImpl(store);
      AppModule.saveMarkingUc = new SaveMarkingUseCase(AppModule.markingRepo);
      AppModule.bookGroupRepo = new BookGroupDaoImpl(store);
      AppModule.txtTocRuleRepo = new TxtTocRuleDaoImpl(store);
      AppModule.knowledgeRepo = new BookKnowledgeDaoImpl(store);
      AppModule.castCharactersRepo = new CastCharacterDaoImpl(store);
      AppModule.readAloudVoicesRepo = new ReadAloudVoiceDaoImpl(store);
      AppModule.regexCastRulesRepo = new RegexCastRuleDaoImpl(store);
      AppModule.voiceEffectsRepo = new VoiceEffectDaoImpl(store);
      AppModule.bgmScenesRepo = new BgmSceneDaoImpl(store);
      AppModule.cloudTtsEnginesRepo = new CloudTtsEngineDaoImpl(store);
      AppModule.bookSourceRepo = new BookSourceRepositoryImpl(store);
      AppModule.aiChatDao = new AiChatDaoImpl(store);
      AppModule.aiChatRepo = new AiChatRepository(AppModule.aiChatDao);
      AppModule.aiChatUiPort = new AiChatRepositoryPort(AppModule.aiChatRepo);
      AppModule.cacheDownloadRepo = new CacheDownloadRepository(AppModule.chapterRepo);
      // RSS 源的删除路径（源 + 该源文章 + 该源变量缓存）由 RssRepositoryImpl 委托 help/source/SourceHelp.deleteRssSources
      // （#759/PR #761 已删旧内联）；本行只装配三个 DAO，删源逻辑不在 AppModule。
      AppModule.rssRepo = new RssRepositoryImpl(new RssSourceDaoImpl(store), new RssArticleDaoImpl(store), new CacheDaoImpl(store));
      AppModule.chapterSourceDao = new BookSourceDaoImpl(store);
      // 收口接线 第 1 批：20 个 data/*DaoImpl 的实例化（全部只依赖 store）；必须在第 2 批之前，getter 在未赋值时会抛错
      AppModule.serverDao = new ServerDaoImpl(store);
      AppModule.ruleSubDao = new RuleSubDaoImpl(store);
      AppModule.aiMemoryDao = new AiMemoryDaoImpl(store);
      AppModule.aiPromptPresetDao = new AiPromptPresetDaoImpl(store);
      AppModule.bookContentProcessDao = new BookContentProcessDaoImpl(store);
      AppModule.keyboardAssistsDao = new KeyboardAssistsDaoImpl(store);
      AppModule.exactChapterPageCountDao = new ExactChapterPageCountDaoImpl(store);
      AppModule.homepageCustomSetDao = new HomepageCustomSetDaoImpl(store);
      AppModule.readAloudAudioDownloadDao = new ReadAloudAudioDownloadDaoImpl(store);
      AppModule.bookCastMemoryDao = new BookCastMemoryDaoImpl(store);
      AppModule.bgmPoolDao = new BgmPoolDaoImpl(store);
      AppModule.voicePoolDao = new VoicePoolDaoImpl(store);
      AppModule.chapterRoleAssignmentDao = new ChapterRoleAssignmentDaoImpl(store);
      AppModule.highlightRuleDao = new HighlightRuleDaoImpl(store);
      AppModule.homepageModuleDao = new HomepageModuleDaoImpl(store);
      AppModule.httpTtsDao = new HttpTTSDaoImpl(store);
      AppModule.chapterSpeechDao = new ChapterSpeechDaoImpl(store);
      AppModule.dictRuleDao = new DictRuleDaoImpl(store);
      AppModule.tagGroupRuleDao = new TagGroupRuleDaoImpl(store);
      AppModule.highlightTagRuleDao = new HighlightTagRuleDaoImpl(store);
      // 收口接线 第 2 批：20 个 data/repository/* 实现（参数取自已装配槽位）
      AppModule.replaceRuleRepositoryInstance = new ReplaceRuleRepositoryImpl(AppModule.replaceRules);
      AppModule.homepageModulesRepositoryInstance = new HomepageModulesRepositoryImpl(AppModule.homepageModule, AppModule.homepageCustomSet);
      AppModule.readAloudVoiceRepositoryInstance = new ReadAloudVoiceRepositoryImpl(AppModule.readAloudVoices, AppModule.httpTts);
      AppModule.highlightTagRuleRepositoryInstance = new HighlightTagRuleRepositoryImpl(AppModule.highlightTagRule);
      AppModule.dictRuleRepositoryInstance = new DictRuleRepositoryImpl(AppModule.dictRule);
      AppModule.txtTocRuleRepositoryInstance = new TxtTocRuleRepositoryImpl(AppModule.txtTocRules);
      AppModule.tagGroupRuleRepositoryInstance = new TagGroupRuleRepositoryImpl(AppModule.tagGroupRule);
      AppModule.aiTextRepositoryInstance = new AiTextRepositoryImpl();
      AppModule.aiMemoryRepositoryInstance = new AiMemoryRepository(AppModule.aiMemory);
      AppModule.bookmarkRepositoryInstance = new BookmarkRepositoryImpl(AppModule.bookmarks);
      AppModule.bookContentProcessRepositoryInstance = new BookContentProcessRepositoryImpl(AppModule.bookContentProcess);
      AppModule.aiPromptPresetRepositoryInstance = new AiPromptPresetRepository(AppModule.aiPromptPreset);
      AppModule.ruleSubscriptionRepositoryInstance = new RuleSubscriptionRepositoryImpl(AppModule.ruleSub);
      AppModule.httpTtsRepositoryInstance = new HttpTtsRepositoryImpl(AppModule.httpTts, AppModule.readAloudVoices,
        new SyncHttpTtsCatalogUseCase(new SyncReadAloudVoicesUseCase(
          new ReadAloudVoiceEntityGateway(AppModule.readAloudVoices, AppModule.readAloudVoiceRepositoryInstance!))));
      AppModule.multiTtsVoicePackImporterInstance = new MultiTtsVoicePackImporter(
        new MultiTtsZlibSourceReader(context.cacheDir), AppModule.httpTtsRepositoryInstance!);
      AppModule.bookMarkingRepositoryInstance = new BookMarkingRepository(AppModule.markings);
      AppModule.directLinkSettingsRepositoryInstance = new DirectLinkSettingsRepository();
      AppModule.changeSourceSettingsRepositoryInstance = new ChangeSourceSettingsRepository();
      AppModule.readAloudSettingsRepositoryInstance = new ReadAloudSettingsRepository();
      // 朗读引擎清单的 http 源（上游 HttpTtsEngineRepository.kt；设置页「朗读引擎」下拉的数据来源之一）
      AppModule.httpTtsEngineRepositoryInstance = new HttpTtsEngineRepository(AppModule.httpTts);
      AppModule.checkSourceSettingsRepositoryInstance = new CheckSourceSettingsRepository();
      AppModule.bookshelfRepositoryInstance = new BookshelfRepositoryImpl();
      // issue #163: RSS 三 DAO 必须先于其 getter 装配（getter fail-closed 会抛 AppModule not initialized）
      AppModule.rssStarDao = new RssStarDaoImpl(store);
      AppModule.rssReadRecordDao = new RssReadRecordDaoImpl(store);
      AppModule.rssArticleDao = new RssArticleDaoImpl(store);
      AppModule.rssArticleRepositoryInstance = new RssArticleRepositoryImpl(AppModule.rssArticle);
      AppModule.rssFavoriteRepositoryInstance = new RssFavoriteRepositoryImpl(AppModule.rssStar);
      AppModule.rssReadRecordRepositoryInstance = new RssReadRecordRepositoryImpl(AppModule.rssReadRecord);
      AppModule.databaseMaintenanceRepositoryInstance = new DatabaseMaintenanceRepositoryImpl();

      // 收口接线 第 3 批：10 个零依赖仓储（零参构造，不读 store/端口）
      AppModule.appShellSettingsRepositoryInstance = new AppShellSettingsRepository();
      AppModule.themeSettingsRepositoryInstance = new ThemeSettingsRepository();
      AppModule.coverSettingsRepositoryInstance = new CoverSettingsRepository();
      AppModule.otherSettingsRepositoryInstance = new OtherSettingsRepository();
      AppModule.downloadCacheSettingsRepositoryInstance = new DownloadCacheSettingsRepository();
      AppModule.labSettingsRepositoryInstance = new LabSettingsRepository();
      AppModule.translationSettingsRepositoryInstance = new TranslationSettingsRepository();
      AppModule.backupSettingsRepositoryInstance = new BackupSettingsRepository();
      AppModule.homepageSettingsRepositoryInstance = new HomepageSettingsRepository();
      AppModule.importBookSettingsRepositoryInstance = new ImportBookSettingsRepository();
      // #795：RemoteBookRepository 依赖 AppWebDav（defaultBookWebDav）+ 设置/导入/落库端口；须在 backupSettingsRepository 之后装配
      // #796：LocalBook.importFiles 落库桥（prepare 预解压 → 规划落库 → getBook 回读持久行）
      const remoteImportBridge: RemoteBookImportBridge = new RemoteBookImportBridge(context, AppModule.books);
      AppModule.remoteBookRepositoryInstance = new RemoteBookRepository({
        serverDao: AppModule.server,
        appWebDav: AppWebDav.of(AppModule.backupSettingsRepository),
        remoteServerId: (): number | null => {
          const value: number = compatDsLong(AppConfigStore.preferences, PreferKey.remoteServerId, Number.NaN);
          return Number.isNaN(value) ? null : value;
        },
        importFiles: (uri: string): Promise<Book[]> => remoteImportBridge.importFiles(uri),
        saveBook: async (book: Book): Promise<void> => {
          await AppModule.books.update(book);
        },
      });

      // 收口接线 第 4 批：书源校验仓储（三参齐备：书源仓储已在第 1 批、两个设置网关已在第 2/3 批就绪）
      AppModule.bookSourceCheckRepositoryInstance = new BookSourceCheckRepository(AppModule.bookSources,
        AppModule.checkSourceSettingsRepository, AppModule.downloadCacheSettingsRepository);

      // 收口接线 第 5 批：12 个未装配的 data/*DaoImpl（全部只依赖 store；getter 在未赋值时抛错）
      AppModule.searchKeywordDao = new SearchKeywordDaoImpl(store);
      AppModule.searchContentHistoryDao = new SearchContentHistoryDaoImpl(store);
      AppModule.searchBookDao = new SearchBookDaoImpl(store);
      AppModule.readRecordDao = new ReadRecordDaoImpl(store);
      AppModule.cacheDao = new CacheDaoImpl(store);
      // 源变量缓存注入（上游 BaseSource 走 CacheManager；本端实体不反向依赖 di，走静态注入槽）
      BookSource.setCacheDao(AppModule.cacheDao);
      AppModule.aiProfileDao = new AiProfileDaoImpl(store);
      AppModule.bookDao = new BookDaoImpl(store);
      AppModule.aiArtifactDao = new AiArtifactDaoImpl(store);
      AppModule.cookieDao = new CookieDaoImpl(store);

      // 收口接线 第 6 批：首页看板 / 漫画导出 / 翻译缓存
      // 设置仓储复用 AppModule.settings（AppConfigStoreDao 即 ConfigPrefStore 端口），不新造 store
      AppModule.settingsRepositoryInstance = new ConfigPrefSettingsRepository(AppModule.settings);
      AppModule.homeDashboardRepositoryInstance = new HomeDashboardRepository(AppModule.readRecord,
        AppModule.settingsRepository);
      AppModule.mangaExportRepositoryInstance = new MangaExportRepository(AppModule.context, AppModule.book,
        AppModule.chapters);
      // 缓存根：上游是 File(BookHelp.cachePath)（下载目录下的缓存文件夹），本端 help/book/BookHelp.ets 没有 cachePath，
      // 按 MangaExportRepository.ets:57 的既有惯例取沙箱内 cacheDir 的子目录——C 类偏差（平台替身），登记由 Lead 做。
      AppModule.translationCacheRepositoryInstance =
        new TranslationCacheRepositoryImpl(AppModule.context.cacheDir + '/translation');

      // 上游 appModule.kt:377 singleOf(::VideoContentRepository)：视频书源规则仓储的装配口。
      // 构造参数 cachePath 对应上游 FileUtils.getCachePath()（= appCtx.externalCache，本端无对应物），
      // 取与 translation 缓存根同一处替代（沙箱内 context.cacheDir）；video_temp 子目录由仓储自己拼。
      AppModule.videoContentRepositoryInstance = new VideoContentRepository(AppModule.context.cacheDir);

      // 收口接线 第 7 批：私密访问网关 + AI 工具仓储
      // AiToolRepository 的 8 个构造参数取自已装配槽位：book / chapters / bookmarks / readRecord /
      // aiArtifact / aiMemoryRepository / bookKnowledgeRepository / privateAccessGateway（第 8 个即本批新接）。
      AppModule.privateAccessRepositoryInstance = new PrivateAccessRepository(AppModule.settingsRepository);
      AppModule.privateAccessGatewayInstance =
        new PrivateAccessRepositoryImpl(AppModule.privateAccessRepository);
      AppModule.aiToolRepositoryInstance = new AiToolRepository(AppModule.book, AppModule.chapters,
        AppModule.bookmarks, AppModule.readRecord, AppModule.aiArtifact, AppModule.aiMemoryRepository,
        AppModule.bookKnowledgeRepository, AppModule.privateAccessGateway);

      // 收口接线 第 8 批：漫画本地加载器 / 书缓存维护 / 词典仓储
      // 两个「书缓存」仓储必须注入同一个根（BookCacheMaintenance 扫目录、Dictionary 读写同一批子目录），
      // 这里算一次、分别注入，避免两处各自硬编一份布局。
      const bookCacheRoot: string = AppModule.context.filesDir + '/book_cache';
      AppModule.localMangaLoaderInstance = new LocalMangaLoader(AppModule.context.cacheDir + '/local-manga');
      AppModule.bookCacheMaintenanceRepositoryInstance = new BookCacheMaintenanceRepositoryImpl(AppModule.book,
        AppModule.chapters, bookCacheRoot);
      // 缓存管理页（ROUTE_BOOK_CACHE_MANAGE）的两个仓储：清理仓储只要 bookDao + 同一个缓存根
      // （与维护仓储共用一份布局，别再硬编第二份路径）；管理仓储是上游那 3 个 DAO 依赖。
      AppModule.bookCacheCleanupRepositoryInstance = new BookCacheCleanupRepositoryImpl(AppModule.book, bookCacheRoot);
      AppModule.bookCacheManageRepositoryInstance = new BookCacheManageRepositoryImpl(AppModule.book,
        AppModule.chapters, AppModule.bookGroups);
      // BookHelp 的两个按书缓存目录边界（上游 BookHelp.kt:123-157 clearCache / updateCacheFolder）。
      // help 层不能反向依赖 data/ 与 di/，sink 就是为这条依赖方向存在；装配点放组合根（本 init），
      // 而不是 ImportPlatform —— 后者只在导入本地书时构造，普通用户永远走不到，且它原先把
      // sink 覆盖成空实现（删书/换源「报成功但磁盘不降」的另一半原因）。
      BookHelp.setSinks((book: Book): void => {
        AppModule.bookCacheMaintenanceRepository.clearBookCacheDir(book);
      }, (oldBook: Book, newBook: Book): void => {
        AppModule.bookCacheMaintenanceRepository.moveBookCacheDir(oldBook, newBook);
      });
      // 卡 A（issue #773）：CacheBookService 平台宿主（依赖已就绪：context :580、chapters :594、
      // downloadCacheSettingsRepository :682、book :702）。仅宿主层，下载未恢复（CacheBookModel.install 仍无调用点）。
      AppModule.cacheBookServiceHostInstance = new CacheBookServicePlatformHost(AppModule.context,
        AppModule.downloadCacheSettingsRepository,
        new CacheBookServiceDataPortImpl(AppModule.chapters, AppModule.book));
      // 1:1 协调器装配（issue #757，上游 model/CacheBook.kt）：DAO/设置网关 getter 闭包 + 前台服务上下文。
      // 卡 A（issue #773）：平台宿主已接（service/cachebook/CacheBookServicePlatform.ets），第五参走宿主 getter；
      // 仅宿主层，下载未恢复：CacheBookModel.install 仍无调用点，首次下载会在 CacheBookModel.createRepository 抛错
      // （失效范围见 docs/known-deviations.md「CacheBookService 平台宿主接线四档登记」）。
      CacheBook.install((): BookDao => AppModule.book, (): BookSourceDao => AppModule.bookSourceDao,
        (): BookChapterDao => AppModule.chapters,
        (): DownloadCacheSettingsRepository => AppModule.downloadCacheSettingsRepository,
        (): CacheBookServiceContext | null => AppModule.cacheBookServiceHostInstance);
      // 导出执行面（issue #155）：与 CacheBook 同一函数注入惯用法（parserOf 静态方法、isLocalBook 用
      // 本组合根的判据），tempRoot 用 cacheDir（epub 打包中转，写完即删）。
      AppModule.bookExportServiceInstance = new BookExportService(AppModule.chapters,
        (book: Book): BookParser => AppModule.parserOf(book),
        (book: Book): boolean => AppModule.isLocalBook(book));
      AppModule.bookExportServiceInstance.setTempRoot(AppModule.context.cacheDir);
      AppModule.dictionaryRepositoryInstance = new DictionaryRepositoryImpl(bookCacheRoot);

      // 收口接线 第 9 批：漫画动作仓储（上游 MangaReaderActionRepository.kt）
      // 依赖顺序：三个 DAO 槽位（只依赖 store / bookDao）→ 迁移支持端口（只依赖替换规则 DAO）→ 动作仓储本体。
      // 三个 DAO 与迁移端口都补成正式槽位，不在 init 里把 new 内联进构造参数（其它调用方也能取到同一实例）。
      AppModule.bookSourceDaoInstance = new BookSourceDaoImpl(store);
      // 收口接线（issue #27 下一批）：搜索页数据面。依赖已就绪：searchKeyword/searchBook（542-544）、book（551）、bookSource（603）。
      AppModule.searchRepositoryInstance = new SearchRepositoryImpl(
        AppModule.bookSourceDao, AppModule.book, AppModule.searchKeyword, AppModule.searchBook);
      // 应用语言仓储：零依赖（平台默认 I18nLocalePlatform），语言落 PreferKey.language（与上游 persistLanguage 同键）
      AppModule.appLocaleRepositoryInstance = new AppLocaleRepository();
      AppModule.readRecordRepositoryInstance = new ReadRecordRepositoryImpl(store, AppModule.book);
      AppModule.cacheBookDownloadInstance = new CacheBookDownloadRepository(AppModule.book);
      AppModule.bookMigrationSupportInstance = new BookMigrationSupportImpl(AppModule.replaceRules);
      AppModule.readSettingsGatewayInstance =
        new ReadSettingsGatewayRepository(new ConfigPrefSettingsRepository(AppModule.settings));
      // 进度同步：网关 → 两个用例 → 漫画数据仓储（顺序不能反，用例构造要网关）
      AppModule.readingProgressGatewayInstance =
        new WebDavReadingProgressRepository(AppModule.backupSettingsRepository);
      // WebDAV 备份/恢复：网关 -> 用例（顺序不能反，用例构造要网关）
      AppModule.webDavBackupRepositoryInstance =
        new WebDavBackupRepository(AppModule.backupSettingsRepository);
      // 备份/恢复入口：零参构造，只转发 help/storage 的执行面（上游 di/appModule.kt:535）
      AppModule.backupRestoreRepositoryInstance = new BackupRestoreRepository();
      AppModule.webDavBackupUseCaseInstance =
        new WebDavBackupUseCase(AppModule.webDavBackupRepository);
      AppModule.getReadingProgressUseCaseInstance = new GetReadingProgressUseCase(AppModule.readingProgressGateway);
      AppModule.uploadReadingProgressUseCaseInstance = new UploadReadingProgressUseCase(AppModule.readingProgressGateway);
      AppModule.mangaReaderActionRepositoryInstance = new MangaReaderActionRepository(AppModule.context,
        AppModule.book, AppModule.bookSourceDao, AppModule.chapters, AppModule.otherSettingsRepository,
        AppModule.readSettingsGateway, AppModule.bookMigrationSupport);
      AppModule.mangaReaderDataRepositoryInstance = new MangaReaderDataRepository(AppModule.context,
        AppModule.book, AppModule.bookSourceDao, AppModule.chapters, AppModule.getReadingProgressUseCase,
        AppModule.uploadReadingProgressUseCase, AppModule.backupSettingsRepository,
        AppModule.readRecordRepository, AppModule.cacheBookDownload);

      // 收口接线 第 10 批：朗读域仓储（依赖序同上游 di/appModule.kt:553-555：cipher → 云端引擎仓储 → 章节语音仓储）
      // 三个依赖都已就绪：cipher 零参（HUKS 密钥由系统托管），两个仓储的 DAO 分别在第 1 批装配
      // （cloudTtsEnginesRepo / chapterSpeechDao）；chapterSpeechRepository 暂时没有调用方，仅装配。
      AppModule.cloudTtsCredentialCipherInstance = new CloudTtsCredentialCipher();
      AppModule.cloudTtsEngineRepositoryInstance =
        new CloudTtsEngineRepository(AppModule.cloudTtsEngines, AppModule.cloudTtsCredentialCipher);
      AppModule.chapterSpeechRepositoryInstance = new ChapterSpeechRepositoryImpl(AppModule.chapterSpeech);

      AppModule.txtParser = new TxtBookParser();
      AppModule.epubParser = new EpubBookParser();
      AppModule.umdParser = new UmdBookParser();
      AppModule.pdfParser = new PdfBookParser();
      AppModule.mobiParser = new MobiBookParser();
      AppModule.importSvc = new ImportService(AppModule.bookRepo, AppModule.chapterRepo, context);
      try {
        // 预热内存快照：首帧就可能进阅读页，不能等到第一次保存设置
        const settingsRepo: AppConfigStoreDao = AppModule.settingsRepo;
        await settingsRepo.loadReadConfig();
      } catch (configErr) {
        // 读不到阅读设置不能挡住启动：快照保持默认值（简繁转换关闭），阅读/搜索照常可用
        Logger.warn('AppModule init: 读取阅读设置失败，使用默认值：' + (configErr as Error).message);
      }
      // ── 阅读排版配置接线（上游 App.kt:133 ReadBookConfig.initialize(configStore, readSettingsGateway)）──
      // 上游 di/appModule.kt:461 `singleOf(::ReadStyleConfigStore)`：本组合根装配唯一一份列表所有者。
      // readConfig.json / shareReadConfig.json 在 filesDir（上游 appCtx.filesDir）；上游 externalFiles /
      // externalCache 在鸿蒙无对应物，按本仓既有 C 类口径以 filesDir / cacheDir 顶替
      // （同 CoverAlbumRepository.ets:87-88、BookCacheMaintenanceRepositoryImpl.ets:39-40）。
      const readStyleStore: ReadStyleConfigStore =
        new ReadStyleConfigStore(new ReadStyleRepository(context.filesDir, context.filesDir, context.cacheDir));
      await readStyleStore.initConfigs();
      await readStyleStore.initShareConfig();
      AppModule.readStyleConfigStoreInstance = readStyleStore;
      ReadBookConfig.bindConfigStore(readStyleStore);
      // 上游 ReadBookConfig.readSettings 每次读 readSettingsGateway.currentSettings；本端读取口是同步快照
      // （见 ReadBookConfig.ets:738-743 注释），故启动推一次 + 订阅后续变更。
      const readSettingsGateway: ReadSettingsGatewayRepository = AppModule.readSettingsGateway;
      ReadBookConfig.bindReadSettings(await readSettingsGateway.currentSettings());
      readSettingsGateway.subscribe((settings: ReadSettings) => {
        ReadBookConfig.bindReadSettings(settings);
      });
      // ── 朗读域接线（issue #396 波1：“起播—推进—选引擎”竖切）──────────────────────
      // 上游这些依赖由 Koin 在 ReadAloudPlayerCoordinator.kt:55-63 的构造注入面装配；
      // 本端没有 Koin，装配点只此一处（di 组合根），UI 侧只读 service/audio/ReadAloudDeps.ets。
      //   ① 起播：正文来源（ReadAloudChapterLoader）+ 音色/角色 DAO + HTTP 源查询 + 平台 context；
      //   ② 进度回写：BookDao.upReadAloudProgress（上游 ReadAloudBookSession.kt:213-223）经端口注入朗读服务；
      //   ③ 引擎清单：HttpTtsEngineRepository 作 http 源（system 源 = TtsEngineRegistry 能力项，
      //      见 help/audio/ReadAloudEngineCatalog.ets）。
      ReadAloudDeps.shared().configure(
        AppModule.readAloudVoices,
        AppModule.castCharacters,
        new HttpTtsSourceStoreImpl((id: number) => AppModule.httpTts.get(id)),
        AppModule.httpTtsEngines,
        createReadAloudChapterLoader(
          (bookUrl: string) => AppModule.books.getBook(bookUrl),
          (bookUrl: string, chapterIndex: number) => AppModule.chapters.getChapter(bookUrl, chapterIndex),
          (book: Book, chapter: BookChapter) => AppModule.parserOf(book).loadChapterContent(book, chapter),
          () => AppModule.currentReadConfig,
          () => AppModule.replaceRules.getAll()),
        context);
      BaseReadAloudService.setProgressSink(new WriteFunctionProgressSink(
        (bookUrl: string, chapterIndex: number, chapterPosition: number,
          chapterTitle: string, updatedAt: number): Promise<void> => {
          return AppModule.bookDao!.upReadAloudProgress(bookUrl, chapterIndex, chapterPosition,
            chapterTitle, updatedAt);
        }));

      // ── help 接线（issue #770，收口 #759/PR #761 跨域遗留 + 审计补接）──────────────────────
      // ① 视频书加入书架后的详情/目录预热：上游 help/book/VideoBookPreloader.kt 经 Koin 取
      //    appDb（book / chapter / bookSource DAO）与两仓储；本端收成 VideoBookPreloaderDeps 端口，
      //    装配点只此一处（di 组合根）；AddToBookshelfUseCase 已改调 preload。
      VideoBookPreloader.configure(new VideoBookPreloaderDepsImpl());
      // ② HTTP 客户端（上游 okHttpClient 懒初始化读 appCtx.cacheDir / cacheSettingsGateway）：
      //    cache 根取 context.cacheDir（C 类口径），UA/cronet 开关在客户端创建时现取 DownloadCacheSettings。
      HttpHelper.init(context.cacheDir, new OhosCacheFileSystem(), (): HttpSettings => {
        const settings: DownloadCacheSettings = AppModule.downloadCacheSettingsRepository.currentSettings;
        const out: HttpSettings = new HttpSettings();
        out.userAgent = settings.userAgent;
        out.cronetEnabled = settings.cronetEnabled;
        return out;
      });
      // ③ CacheManager（上游 appDb.cacheDao + ACache.get() 读 appCtx.cacheDir/ACache）：
      //    未注入时 DB/文件段 no-op（BookController webReadConfig、SourceHelp 清变量等会丢落盘）。
      installCacheManagerDao(AppModule.cache);
      installCacheRoot(context.cacheDir);
      // ④ CookieStore（上游 appDb.cookieDao）：未注入时用 MemoryCookieDao，重启丢登录态。
      CookieStore.installCookieDao(AppModule.cookie);

      // #796：上游 App.kt:193-201 在 onCreate 订阅备份设置变化并调 AppWebDav.upConfig()；
      // 本端等价装配点放组合根末尾（fire-and-forget，不阻塞启动）。
      const appWebDav: AppWebDav = AppWebDav.of(AppModule.backupSettingsRepository);
      appWebDav.upConfig().catch((err: Error): void => {
        Logger.warn('AppModule init: WebDAV 配置刷新失败：' + err.message);
      });
      AppModule.backupSettingsRepository.subscribe((): void => {
        appWebDav.upConfig().catch((err: Error): void => {
          Logger.warn('AppModule init: WebDAV 配置变更刷新失败：' + err.message);
        });
      });
      AppModule.initialized = true;
      Logger.info('AppModule initialized');
    } catch (err) {
      Logger.error('AppModule init failed: ' + (err as Error).message + '\n' + (err as Error).stack);
      throw err as Error;
    }
  }

  static get books(): BookRepository {
    if (AppModule.bookRepo === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.bookRepo;
  }

  static get chapters(): BookChapterDao {
    if (AppModule.chapterRepo === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.chapterRepo;
  }

  static get settings(): AppConfigStoreDao {
    if (AppModule.settingsRepo === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.settingsRepo;
  }

  /**
   * 当前阅读设置（同步）。正文管线的简繁阶段按 `chineseConverterType` 决定是否转换，
   * 取值口径与上游 `ReadSettingsGateway.currentSettings.chineseConverterType` 一致。
   * 只读使用：改设置必须走 `AppModule.settings.saveReadConfig`，否则快照不会刷新。
   */
  static get currentReadConfig(): ReadBookConfig {
    return AppModule.readConfigCache;
  }

  /** 由 ReadConfigTrackingStore 在 load / save 后调用，刷新同步读取口 */
  static cacheReadConfig(config: ReadBookConfig): void {
    AppModule.readConfigCache = config;
  }

  static get replaceRules(): ReplaceRuleDao {
    if (AppModule.replaceRuleRepo === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.replaceRuleRepo;
  }

  /** 导出执行面（issue #155）：未初始化时明确报错（与其它槽位同一 fail-closed 口径） */
  static get bookExportService(): BookExportService {
    if (AppModule.bookExportServiceInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.bookExportServiceInstance;
  }

  static get bookmarks(): BookmarkDao {
    if (AppModule.bookmarkRepo === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.bookmarkRepo;
  }

  static get markings(): BookMarkingDao {
    if (AppModule.markingRepo === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.markingRepo;
  }

  static get saveMarkings(): SaveMarkingUseCase {
    if (AppModule.saveMarkingUc === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.saveMarkingUc;
  }

  static get aiChatRepository(): AiChatRepository {
    if (AppModule.aiChatRepo === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.aiChatRepo;
  }

  /**
   * AI 对话页端口（可空）：未初始化时返回 null，让页面走既有「AI 数据层未就绪」占位而不是崩。
   * 这是 AiChatModel 唯一的取用口，也是「原本直调 AiChatPort」的地方改成走新类的接线点。
   */
  static get aiChatPortOrNull(): AiChatPort | null {
    return AppModule.aiChatUiPort;
  }

  /**
   * AI 对话生成端口（可空）：数据层未就绪时返回 null（页面仍走既有「AI 数据层未就绪」占位）。
   * 单例：ArkTS 对话页一次只跑一条生成，cancel() 作用于当前 run；AiGenerationPort 首个真实实现见
   * AiChatGenerationAdapter（复用 AiChatGenerationUseCase + AiProviderRegistry，未配置模型 fail-closed）。
   */
  static get aiChatGenerationOrNull(): AiGenerationPort | null {
    if (AppModule.aiChatUiPort === null) {
      return null;
    }
    if (AppModule.aiChatGenerationPort === null) {
      AppModule.aiChatGenerationPort = new AiChatGenerationAdapter(AppModule.aiChatUiPort,
        AppModule.aiProfileRepository);
    }
    return AppModule.aiChatGenerationPort;
  }

  /**
   * 新建一条独立生成端口（bridge 的 ai.chat.send 每 run 一份，隔离 AiChatGenerationUseCase 的
   * cancel()/activeHandler 状态以支持多 run 并发）；数据层未就绪返回 null。
   */
  static createAiChatGenerationOrNull(): AiGenerationPort | null {
    if (AppModule.aiChatUiPort === null) {
      return null;
    }
    return new AiChatGenerationAdapter(AppModule.aiChatUiPort, AppModule.aiProfileRepository);
  }

  static get cacheDownloads(): CacheDownloadRepository {
    if (AppModule.cacheDownloadRepo === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.cacheDownloadRepo;
  }

  /** CacheBookService 平台宿主（卡 A，issue #773）：init 时构造，未初始化时明确报错 */
  static get cacheBookServiceHost(): CacheBookServicePlatformHost {
    if (AppModule.cacheBookServiceHostInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.cacheBookServiceHostInstance;
  }

  static get bookGroups(): BookGroupDao {
    if (AppModule.bookGroupRepo === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.bookGroupRepo;
  }

  /** 阅读设置仓储·写路径实例（M1；懒构造，用 ConfigPrefStore 装配） */
  private static readSettingsRepositoryInstance: ReadSettingsRepository | null = null;

  /** 阅读设置·读路径（data/repository/ReadSettingsRepository，implements ReadSettingsGateway）。 */
  private static readSettingsGatewayInstance: ReadSettingsGatewayRepository | null = null;

  /**
   * 阅读排版配置列表唯一所有者（上游 di/appModule.kt:461 `singleOf(::ReadStyleConfigStore)`）。
   * 上游 App.kt:133 `ReadBookConfig.initialize(configStore, readSettingsGateway)` 注入的就是这一份；
   * 本组合根在 init 里装配并 `ReadBookConfig.bindConfigStore(...)`，其它调用方必须复用本实例，不另建第二份。
   */
  private static readStyleConfigStoreInstance: ReadStyleConfigStore | null = null;

  /** WebDAV 阅读进度网关（implements ReadingProgressGateway，进度同步）。 */
  private static readingProgressGatewayInstance: WebDavReadingProgressRepository | null = null;

  /** 读/上传阅读进度两个用例（薄编排，只转发网关）。 */
  private static getReadingProgressUseCaseInstance: GetReadingProgressUseCase | null = null;
  private static uploadReadingProgressUseCaseInstance: UploadReadingProgressUseCase | null = null;

  /** 漫画阅读数据仓储（上游 MangaReaderDataRepository.kt）。 */
  private static mangaReaderDataRepositoryInstance: MangaReaderDataRepository | null = null;

  /**
   * 阅读设置仓储·写路径（1:1 上游 ReadSettingsRepository 的 97 个 setter）。
   * 读路径（currentSettings / settings / update）不在本类，见 read-settings-repository-defaults。
   */
  static get readingProgressGateway(): WebDavReadingProgressRepository {
    if (AppModule.readingProgressGatewayInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.readingProgressGatewayInstance;
  }

  static get getReadingProgressUseCase(): GetReadingProgressUseCase {
    if (AppModule.getReadingProgressUseCaseInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.getReadingProgressUseCaseInstance;
  }

  static get uploadReadingProgressUseCase(): UploadReadingProgressUseCase {
    if (AppModule.uploadReadingProgressUseCaseInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.uploadReadingProgressUseCaseInstance;
  }

  static get mangaReaderDataRepository(): MangaReaderDataRepository {
    if (AppModule.mangaReaderDataRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.mangaReaderDataRepositoryInstance;
  }

  /** 阅读设置·读路径网关（与 readSettingsRepository 的写路径是两个类，见文件头 import 注释）。 */
  static get readSettingsGateway(): ReadSettingsGatewayRepository {
    if (AppModule.readSettingsGatewayInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.readSettingsGatewayInstance;
  }

  /**
   * 阅读排版配置列表唯一所有者（init 里装配的那一份，见 readStyleConfigStoreInstance）；
   * 未初始化时明确报错（与其它槽位同一 fail-closed 口径）。
   */
  static get readStyleConfigStore(): ReadStyleConfigStore {
    if (AppModule.readStyleConfigStoreInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.readStyleConfigStoreInstance;
  }

  static get readSettingsRepository(): ReadSettingsRepository {
    if (AppModule.readSettingsRepositoryInstance === null) {
      AppModule.readSettingsRepositoryInstance =
        new ReadSettingsRepository(new ConfigPrefSettingsRepository(AppModule.settings));
    }
    return AppModule.readSettingsRepositoryInstance;
  }

  /** 分组仓储实例（M1 数据层第一批；懒构造，首次访问时用 DAO 装配） */
  private static bookGroupRepositoryInstance: BookGroupRepository | null = null;

  /**
   * 书架分组仓储（1:1 上游 data/repository/BookGroupRepository.kt）。
   * 与 bookGroups（DAO）并存：老代码继续用 DAO，新代码（M2 书架）走仓储。
   */
  static get bookGroupRepository(): BookGroupRepository {
    if (AppModule.bookGroupRepositoryInstance === null) {
      AppModule.bookGroupRepositoryInstance = new BookGroupRepositoryImpl(AppModule.bookGroups);
    }
    return AppModule.bookGroupRepositoryInstance;
  }

  /** 标签分组规则应用器实例（上游 data/repository/TagGroupRuleApplier.kt；懒构造，首次访问时用 DAO 装配） */
  private static tagGroupRuleApplierInstance: TagGroupRuleApplier | null = null;
  /** 上游 data/repository/BookGroupMutationRepository.kt 的实现（分组变更） */
  private static bookGroupMutationRepositoryInstance: BookGroupMutationRepository | null = null;
  /** 上游 data/repository/BookImportRepository.kt 的实现（本地书导入/迁移重绑） */
  private static bookImportRepositoryInstance: BookImportRepository | null = null;
  /** 上游 data/repository/BookExportSettingsRepository.kt 的实现（导出设置读写） */
  private static bookExportSettingsRepositoryInstance: BookExportSettingsRepository | null = null;

  /**
   * 标签分组规则应用器（1:1 上游 data/repository/TagGroupRuleApplier.kt）。
   * 只做「按规则把标签映射到分组」，无网络、无 AI；事务由调用方用 AppDatabase.withTransaction 包裹。
   */
  static get tagGroupRuleApplier(): TagGroupRuleApplier {
    if (AppModule.tagGroupRuleApplierInstance === null) {
      AppModule.tagGroupRuleApplierInstance =
        new TagGroupRuleApplier(AppModule.book, AppModule.bookGroups, AppModule.tagGroupRule);
    }
    return AppModule.tagGroupRuleApplierInstance;
  }

  static get bookGroupMutationRepository(): BookGroupMutationRepository {
    if (AppModule.bookGroupMutationRepositoryInstance === null) {
      AppModule.bookGroupMutationRepositoryInstance = new BookGroupMutationRepositoryImpl(AppModule.book,
        AppModule.bookGroups, AppModule.tagGroupRule, AppModule.tagGroupRuleApplier);
    }
    return AppModule.bookGroupMutationRepositoryInstance;
  }

  static get bookImportRepository(): BookImportRepository {
    if (AppModule.bookImportRepositoryInstance === null) {
      AppModule.bookImportRepositoryInstance = new BookImportRepositoryImpl(AppModule.book, AppModule.chapters);
    }
    return AppModule.bookImportRepositoryInstance;
  }

  static get bookExportSettingsRepository(): BookExportSettingsRepository {
    if (AppModule.bookExportSettingsRepositoryInstance === null) {
      AppModule.bookExportSettingsRepositoryInstance = new BookExportSettingsRepositoryImpl();
    }
    return AppModule.bookExportSettingsRepositoryInstance;
  }

  static get txtTocRules(): TxtTocRuleDao {
    if (AppModule.txtTocRuleRepo === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.txtTocRuleRepo;
  }

  static get knowledge(): BookKnowledgeDao {
    if (AppModule.knowledgeRepo === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.knowledgeRepo;
  }

  /** 知识仓库：1:1 上游 data/repository/BookKnowledgeRepository.kt（trim + limit 夹取），装配 BookKnowledgeDao。 */
  static get bookKnowledgeRepository(): BookKnowledgeRepository {
    if (AppModule.bookKnowledgeRepositoryInstance === null) {
      AppModule.bookKnowledgeRepositoryInstance = new BookKnowledgeRepository(AppModule.knowledge);
    }
    return AppModule.bookKnowledgeRepositoryInstance;
  }

  static get castCharacters(): CastCharacterDao {
    if (AppModule.castCharactersRepo === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.castCharactersRepo;
  }

  static get readAloudVoices(): ReadAloudVoiceDao {
    if (AppModule.readAloudVoicesRepo === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.readAloudVoicesRepo;
  }

  static get regexCastRules(): RegexCastRuleDao {
    if (AppModule.regexCastRulesRepo === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.regexCastRulesRepo;
  }

  static get voiceEffects(): VoiceEffectDao {
    if (AppModule.voiceEffectsRepo === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.voiceEffectsRepo;
  }

  static get bgmScenes(): BgmSceneDao {
    if (AppModule.bgmScenesRepo === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.bgmScenesRepo;
  }

  static get cloudTtsEngines(): CloudTtsEngineDao {
    if (AppModule.cloudTtsEnginesRepo === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.cloudTtsEnginesRepo;
  }

  static get bookSources(): BookSourceRepository {
    if (AppModule.bookSourceRepo === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.bookSourceRepo;
  }

  /** RSS 源仓储（上游 data/repository/RssRepository.kt 的 26 个方法） */
  static get rssSources(): RssRepository {
    if (AppModule.rssRepo === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.rssRepo;
  }

  /**
   * 注入在线章节抓取端口（上游 model/webBook/WebBook 的接入点，见 domain/usecase/GetChapterContentUseCase.ets 的 WebBookPort）。
   * 端口一到位就把「章节正文用例 → 内容质量检测用例」这条链装好；在此之前 qualityUc 保持 null，
   * 调用方取 checkBookContentQuality 会明确报「未接入」，而不是拿一个空实现假装能用。
   */
  static setWebBookPort(port: WebBookPort): void {
    if (AppModule.chapterSourceDao === null) {
      throw new Error('AppModule not initialized');
    }
    AppModule.chapterContentUc = new GetChapterContentUseCase(AppModule.chapterSourceDao, port);
    AppModule.qualityUc = new CheckBookContentQualityUseCase(AppModule.chapterContentUc);
  }

  /** 内容质量检测用例（上游 domain/usecase/CheckBookContentQualityUseCase.kt）；需先 setWebBookPort */
  static get checkBookContentQuality(): CheckBookContentQualityUseCase {
    if (AppModule.qualityUc === null) {
      throw new Error('AppModule: WebBook 端口未接入，内容质量检测用例未装配（见 setWebBookPort）');
    }
    return AppModule.qualityUc;
  }

  static get importer(): ImportService {
    if (AppModule.importSvc === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.importSvc;
  }

  /**
   * 按上游语义选解析器：先分「本地 / 在线」，本地书再按文件名后缀分 txt / epub。
   *
   * 本地 / 在线的判据只有一个：origin 是 loc_book（或 WebDAV 前缀）或 type 带 local 位就是本地书；
   * 否则是在线书，origin 存的是书源主键 bookSourceUrl（见 SourceSearchView.addToShelf），
   * 目录 / 正文都要过书源规则，走 OnlineBookParser。
   *
   * 不再用 1.0 兼容字段 originType 判断：ReaderView 传进来的 book 经 @Prop 深拷贝后已丢掉类原型，
   * 这里只依赖真实字段（origin / type / originName / bookUrl）。
   * originName 现在是导入时带扩展名的完整文件名（见 ImportService.importOne），主判定看它的后缀；
   * bookUrl 去掉 query/fragment 后取最后一段只是为了兜住修复前入库的旧行（那些行的 originName 曾去掉扩展名），
   * 与 Book.localFormat / Book.isEpub 的判定保持一致。
   */
  static parserOf(book: Book): BookParser {
    if (!AppModule.isLocalBook(book)) {
      if (AppModule.onlineParser === null) {
        AppModule.onlineParser =
          new OnlineBookParser(AppModule.bookSources, AppModule.chapters, AppModule.books);
      }
      return AppModule.onlineParser;
    }
    if (AppModule.isLocalEpub(book)) {
      if (AppModule.epubParser === null) {
        throw new Error('AppModule not initialized');
      }
      return AppModule.epubParser;
    }
    // PDF 与 UMD 同级：本地书按 originName 后缀分流，落到 TxtBookParser 会被按纯文本行切分
    // （issue #270 堵点②：parserOf 缺 pdf 分支，阅读页补目录/正文都会掉进 TXT 语义）。
    // isPdf 最优先：.pdf 后缀判据与 EPUB/UMD 互斥，先判无损（ImportService.ets:249 的导入路径同判据）。
    if (Book.isPdf(book)) {
      if (AppModule.pdfParser === null) {
        throw new Error('AppModule not initialized');
      }
      return AppModule.pdfParser;
    }
    // UMD 与 EPUB 同级：本地书按 originName 后缀分流，落到 TxtBookParser 会被按纯文本解析
    if (Book.isUmd(book)) {
      if (AppModule.umdParser === null) {
        throw new Error('AppModule not initialized');
      }
      return AppModule.umdParser;
    }
    // MOBI 与 EPUB/PDF/UMD 同级：本地书按 originName 后缀分流（上游 LocalBook.getChapterList 的 isMobi → MobiFile）
    if (Book.isMobi(book)) {
      if (AppModule.mobiParser === null) {
        throw new Error('AppModule not initialized');
      }
      return AppModule.mobiParser;
    }
    if (AppModule.txtParser === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.txtParser;
  }

  /**
   * 是否本地书，与 Book.isLocal 同一判据（这里显式展开是因为 @Prop 深拷贝后静态方法仍可用，
   * 但 origin/type 才是真实来源，不再看 1.0 的 originType）。
   * 除了 parserOf，详情页补目录也要用它区分「本地书补解析」与「在线书拉目录」。
   */
  static isLocalBook(book: Book): boolean {
    return book.origin === BookType.localTag || book.origin.startsWith(BookType.webDavTag) ||
      (book.type & BookType.local) > 0;
  }

  // ── 收口接线 第 1 批的读取口：给上层用例/服务取 DAO ─────────────────────────
  /** 上游 ServerDao（data/ServerDaoImpl.ets）；未初始化时明确报错，不返回空实现 */
  static get server(): ServerDao {
    if (AppModule.serverDao === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.serverDao;
  }
  /** 上游 RuleSubDao（data/RuleSubDaoImpl.ets）；未初始化时明确报错，不返回空实现 */
  static get ruleSub(): RuleSubDao {
    if (AppModule.ruleSubDao === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.ruleSubDao;
  }
  /** 上游 AiMemoryDao（data/AiMemoryDaoImpl.ets）；未初始化时明确报错，不返回空实现 */
  static get aiMemory(): AiMemoryDao {
    if (AppModule.aiMemoryDao === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.aiMemoryDao;
  }
  /** 上游 AiPromptPresetDao（data/AiPromptPresetDaoImpl.ets）；未初始化时明确报错，不返回空实现 */
  static get aiPromptPreset(): AiPromptPresetDao {
    if (AppModule.aiPromptPresetDao === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.aiPromptPresetDao;
  }
  /** 上游 BookContentProcessDao（data/BookContentProcessDaoImpl.ets）；未初始化时明确报错，不返回空实现 */
  static get bookContentProcess(): BookContentProcessDao {
    if (AppModule.bookContentProcessDao === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.bookContentProcessDao;
  }
  /** 上游 KeyboardAssistsDao（data/KeyboardAssistsDaoImpl.ets）；未初始化时明确报错，不返回空实现 */
  static get keyboardAssists(): KeyboardAssistsDao {
    if (AppModule.keyboardAssistsDao === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.keyboardAssistsDao;
  }
  /** 上游 ExactChapterPageCountDao（data/ExactChapterPageCountDaoImpl.ets）；未初始化时明确报错，不返回空实现 */
  static get exactChapterPageCount(): ExactChapterPageCountDao {
    if (AppModule.exactChapterPageCountDao === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.exactChapterPageCountDao;
  }
  /** 上游 HomepageCustomSetDao（data/HomepageCustomSetDaoImpl.ets）；未初始化时明确报错，不返回空实现 */
  static get homepageCustomSet(): HomepageCustomSetDao {
    if (AppModule.homepageCustomSetDao === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.homepageCustomSetDao;
  }
  /** 上游 ReadAloudAudioDownloadDao（data/ReadAloudAudioDownloadDaoImpl.ets）；未初始化时明确报错，不返回空实现 */
  static get readAloudAudioDownload(): ReadAloudAudioDownloadDao {
    if (AppModule.readAloudAudioDownloadDao === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.readAloudAudioDownloadDao;
  }
  /** 上游 BookCastMemoryDao（data/BookCastMemoryDaoImpl.ets）；未初始化时明确报错，不返回空实现 */
  static get bookCastMemory(): BookCastMemoryDao {
    if (AppModule.bookCastMemoryDao === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.bookCastMemoryDao;
  }
  /** 上游 BgmPoolDao（data/BgmPoolDaoImpl.ets）；未初始化时明确报错，不返回空实现 */
  static get bgmPool(): BgmPoolDao {
    if (AppModule.bgmPoolDao === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.bgmPoolDao;
  }
  /** 上游 VoicePoolDao（data/VoicePoolDaoImpl.ets）；未初始化时明确报错，不返回空实现 */
  static get voicePool(): VoicePoolDao {
    if (AppModule.voicePoolDao === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.voicePoolDao;
  }
  /** 上游 ChapterRoleAssignmentDao（data/ChapterRoleAssignmentDaoImpl.ets）；未初始化时明确报错，不返回空实现 */
  static get chapterRoleAssignment(): ChapterRoleAssignmentDao {
    if (AppModule.chapterRoleAssignmentDao === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.chapterRoleAssignmentDao;
  }
  /** 上游 HighlightRuleDao（data/HighlightRuleDaoImpl.ets）；未初始化时明确报错，不返回空实现 */
  static get highlightRule(): HighlightRuleDao {
    if (AppModule.highlightRuleDao === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.highlightRuleDao;
  }
  /** 上游 HomepageModuleDao（data/HomepageModuleDaoImpl.ets）；未初始化时明确报错，不返回空实现 */
  static get homepageModule(): HomepageModuleDao {
    if (AppModule.homepageModuleDao === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.homepageModuleDao;
  }
  /** 上游 HttpTTSDao（data/HttpTTSDaoImpl.ets）；未初始化时明确报错，不返回空实现 */
  static get httpTts(): HttpTTSDao {
    if (AppModule.httpTtsDao === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.httpTtsDao;
  }
  /** 上游 ChapterSpeechDao（data/ChapterSpeechDaoImpl.ets）；未初始化时明确报错，不返回空实现 */
  static get chapterSpeech(): ChapterSpeechDao {
    if (AppModule.chapterSpeechDao === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.chapterSpeechDao;
  }
  /** 上游 DictRuleDao（data/DictRuleDaoImpl.ets）；未初始化时明确报错，不返回空实现 */
  static get dictRule(): DictRuleDao {
    if (AppModule.dictRuleDao === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.dictRuleDao;
  }
  /** 上游 TagGroupRuleDao（data/TagGroupRuleDaoImpl.ets）；未初始化时明确报错，不返回空实现 */
  static get tagGroupRule(): TagGroupRuleDao {
    if (AppModule.tagGroupRuleDao === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.tagGroupRuleDao;
  }
  /** 上游 HighlightTagRuleDao（data/HighlightTagRuleDaoImpl.ets）；未初始化时明确报错，不返回空实现 */
  static get highlightTagRule(): HighlightTagRuleDao {
    if (AppModule.highlightTagRuleDao === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.highlightTagRuleDao;
  }
  // ── 收口接线 第 2 批的读取口 ───────────────────────────────────────────────
  /** 上游 ReplaceRuleRepository（data/repository/ReplaceRuleRepository.ets）；未初始化时明确报错，不返回空实现 */
  static get replaceRuleRepository(): ReplaceRuleRepository {
    if (AppModule.replaceRuleRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.replaceRuleRepositoryInstance;
  }
  /** 上游 HomepageModulesRepository（data/repository/HomepageModulesRepository.ets）；未初始化时明确报错，不返回空实现 */
  static get homepageModulesRepository(): HomepageModulesRepository {
    if (AppModule.homepageModulesRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.homepageModulesRepositoryInstance;
  }
  /** 上游 ReadAloudVoiceRepository（data/repository/ReadAloudVoiceRepository.ets）；未初始化时明确报错，不返回空实现 */
  static get readAloudVoiceRepository(): ReadAloudVoiceRepository {
    if (AppModule.readAloudVoiceRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.readAloudVoiceRepositoryInstance;
  }
  /** 上游 CloudTtsEngineRepository（data/repository/CloudTtsEngineRepository.ets，implements CloudTtsEngineGateway）；未初始化时明确报错，不返回空实现 */
  static get cloudTtsEngineRepository(): CloudTtsEngineRepository {
    if (AppModule.cloudTtsEngineRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.cloudTtsEngineRepositoryInstance;
  }
  /** 上游 CloudTtsCredentialCipher（data/security/CloudTtsCredentialCipher.ets）；未初始化时明确报错，不返回空实现 */
  static get cloudTtsCredentialCipher(): CloudTtsCredentialCipher {
    if (AppModule.cloudTtsCredentialCipherInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.cloudTtsCredentialCipherInstance;
  }
  /** 上游 ChapterSpeechRepository（data/repository/ChapterSpeechRepository.ets）；未初始化时明确报错，不返回空实现 */
  static get chapterSpeechRepository(): ChapterSpeechRepository {
    if (AppModule.chapterSpeechRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.chapterSpeechRepositoryInstance;
  }
  /** 上游 HighlightTagRuleRepository（data/repository/HighlightTagRuleRepository.ets）；未初始化时明确报错，不返回空实现 */
  static get highlightTagRuleRepository(): HighlightTagRuleRepository {
    if (AppModule.highlightTagRuleRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.highlightTagRuleRepositoryInstance;
  }
  /** 上游 DictRuleRepository（data/repository/DictRuleRepository.ets）；未初始化时明确报错，不返回空实现 */
  static get dictRuleRepository(): DictRuleRepository {
    if (AppModule.dictRuleRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.dictRuleRepositoryInstance;
  }
  /** 上游 TxtTocRuleRepository（data/repository/TxtTocRuleRepository.ets）；未初始化时明确报错，不返回空实现 */
  static get txtTocRuleRepository(): TxtTocRuleRepository {
    if (AppModule.txtTocRuleRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.txtTocRuleRepositoryInstance;
  }
  /** 上游 TagGroupRuleRepository（data/repository/TagGroupRuleRepository.ets）；未初始化时明确报错，不返回空实现 */
  static get tagGroupRuleRepository(): TagGroupRuleRepository {
    if (AppModule.tagGroupRuleRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.tagGroupRuleRepositoryInstance;
  }
  /** 上游 AiTextRepositoryImpl（data/repository/AiTextRepositoryImpl.ets）；未初始化时明确报错，不返回空实现 */
  static get aiTextRepository(): AiTextRepositoryImpl {
    if (AppModule.aiTextRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.aiTextRepositoryInstance;
  }
  /** 上游 AiMemoryRepository（data/repository/AiMemoryRepository.ets）；未初始化时明确报错，不返回空实现 */
  static get aiMemoryRepository(): AiMemoryRepository {
    if (AppModule.aiMemoryRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.aiMemoryRepositoryInstance;
  }
  /** 上游 BookmarkRepository（data/repository/BookmarkRepository.ets）；未初始化时明确报错，不返回空实现 */
  static get bookmarkRepository(): BookmarkRepository {
    if (AppModule.bookmarkRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.bookmarkRepositoryInstance;
  }
  /** 上游 RemoteBookRepository（data/repository/RemoteBookRepository.ets）；未初始化时明确报错，不返回空实现 */
  static get remoteBookRepository(): RemoteBookRepository {
    if (AppModule.remoteBookRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.remoteBookRepositoryInstance;
  }
  /** 上游 BookContentProcessRepository（data/repository/BookContentProcessRepository.ets）；未初始化时明确报错，不返回空实现 */
  static get bookContentProcessRepository(): BookContentProcessRepository {
    if (AppModule.bookContentProcessRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.bookContentProcessRepositoryInstance;
  }
  /** 上游 AiPromptPresetRepository（data/repository/AiPromptPresetRepository.ets）；未初始化时明确报错，不返回空实现 */
  static get aiPromptPresetRepository(): AiPromptPresetRepository {
    if (AppModule.aiPromptPresetRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.aiPromptPresetRepositoryInstance;
  }
  /** 上游 RuleSubscriptionRepository（data/repository/RuleSubscriptionRepository.ets）；未初始化时明确报错，不返回空实现 */
  static get ruleSubscriptionRepository(): RuleSubscriptionRepository {
    if (AppModule.ruleSubscriptionRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.ruleSubscriptionRepositoryInstance;
  }
  /** 上游 data/repository/HttpTtsRepository.kt 的实现（data/repository/HttpTtsRepositoryImpl.ets）；未初始化时明确报错 */
  static get httpTtsRepository(): HttpTtsRepository {
    if (AppModule.httpTtsRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.httpTtsRepositoryInstance;
  }
  /** 上游 data/repository/HttpTtsEngineRepository.kt 的实现（data/repository/HttpTtsEngineRepository.ets）；未初始化时明确报错，不返回空实现 */
  static get httpTtsEngines(): HttpTtsEngineRepository {
    if (AppModule.httpTtsEngineRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.httpTtsEngineRepositoryInstance;
  }

  /** MultiTTS 语音包导入（help/tts/MultiTtsVoicePackImporter.ets；未初始化时明确报错） */
  static get multiTtsVoicePackImporter(): MultiTtsVoicePackImporter {
    if (AppModule.multiTtsVoicePackImporterInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.multiTtsVoicePackImporterInstance;
  }
  /** 上游 data/repository/RssArticleRepository.kt 的实现；未初始化时明确报错 */
  static get rssArticleRepository(): RssArticleRepository {
    if (AppModule.rssArticleRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.rssArticleRepositoryInstance;
  }
  /** 上游 data/repository/RssFavoriteRepository.kt 的实现；未初始化时明确报错 */
  static get rssFavoriteRepository(): RssFavoriteRepository {
    if (AppModule.rssFavoriteRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.rssFavoriteRepositoryInstance;
  }
  /** 上游 data/repository/RssReadRecordRepository.kt 的实现；未初始化时明确报错 */
  static get rssReadRecordRepository(): RssReadRecordRepository {
    if (AppModule.rssReadRecordRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.rssReadRecordRepositoryInstance;
  }
  /** 上游 data/repository/DatabaseMaintenanceRepository.kt 的实现；未初始化时明确报错 */
  static get databaseMaintenanceRepository(): DatabaseMaintenanceRepository {
    if (AppModule.databaseMaintenanceRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.databaseMaintenanceRepositoryInstance;
  }
  /** 上游 BookMarkingRepository（data/repository/BookMarkingRepository.ets）；未初始化时明确报错，不返回空实现 */
  static get bookMarkingRepository(): BookMarkingRepository {
    if (AppModule.bookMarkingRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.bookMarkingRepositoryInstance;
  }
  /** 上游 DirectLinkSettingsRepository（data/repository/OtherConfigAuxiliaryRepositories.ets）；未初始化时明确报错，不返回空实现 */
  static get directLinkSettingsRepository(): DirectLinkSettingsRepository {
    if (AppModule.directLinkSettingsRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.directLinkSettingsRepositoryInstance;
  }
  /** 上游 ChangeSourceSettingsRepository（data/repository/ChangeSourceSettingsRepository.ets）；未初始化时明确报错，不返回空实现 */
  static get changeSourceSettingsRepository(): ChangeSourceSettingsRepository {
    if (AppModule.changeSourceSettingsRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.changeSourceSettingsRepositoryInstance;
  }
  /** 上游 ReadAloudSettingsRepository（data/repository/ReadAloudSettingsRepository.ets）；未初始化时明确报错，不返回空实现 */
  static get readAloudSettingsRepository(): ReadAloudSettingsRepository {
    if (AppModule.readAloudSettingsRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.readAloudSettingsRepositoryInstance;
  }
  /** 上游 CheckSourceSettingsRepository（data/repository/CheckSourceSettingsRepository.ets）；未初始化时明确报错，不返回空实现 */
  static get checkSourceSettingsRepository(): CheckSourceSettingsRepository {
    if (AppModule.checkSourceSettingsRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.checkSourceSettingsRepositoryInstance;
  }
  /** 上游 BookshelfRepository（data/repository/BookshelfRepository.ets）；未初始化时明确报错，不返回空实现 */
  static get bookshelfRepository(): BookshelfRepository {
    if (AppModule.bookshelfRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.bookshelfRepositoryInstance;
  }

  // ── 收口接线 第 3 批的读取口 ───────────────────────────────────────────────
  /** 上游 data/repository/FeatureSettingsRepositories.ets；未初始化时明确报错，不返回空实现 */
  static get appShellSettingsRepository(): AppShellSettingsRepository {
    if (AppModule.appShellSettingsRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.appShellSettingsRepositoryInstance;
  }
  /** 上游 data/repository/FeatureSettingsRepositories.ets；未初始化时明确报错，不返回空实现 */
  static get themeSettingsRepository(): ThemeSettingsRepository {
    if (AppModule.themeSettingsRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.themeSettingsRepositoryInstance;
  }
  /** 上游 data/repository/FeatureSettingsRepositories.ets；未初始化时明确报错，不返回空实现 */
  static get coverSettingsRepository(): CoverSettingsRepository {
    if (AppModule.coverSettingsRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.coverSettingsRepositoryInstance;
  }
  /** 上游 data/repository/FeatureSettingsRepositories.ets；未初始化时明确报错，不返回空实现 */
  static get otherSettingsRepository(): OtherSettingsRepository {
    if (AppModule.otherSettingsRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.otherSettingsRepositoryInstance;
  }
  /** 上游 data/repository/FeatureSettingsRepositories.ets；未初始化时明确报错，不返回空实现 */
  static get downloadCacheSettingsRepository(): DownloadCacheSettingsRepository {
    if (AppModule.downloadCacheSettingsRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.downloadCacheSettingsRepositoryInstance;
  }
  /** 上游 data/repository/FeatureSettingsRepositories.ets；未初始化时明确报错，不返回空实现 */
  static get labSettingsRepository(): LabSettingsRepository {
    if (AppModule.labSettingsRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.labSettingsRepositoryInstance;
  }
  /** 上游 data/repository/FeatureSettingsRepositories.ets；未初始化时明确报错，不返回空实现 */
  static get translationSettingsRepository(): TranslationSettingsRepository {
    if (AppModule.translationSettingsRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.translationSettingsRepositoryInstance;
  }
  /** 上游 data/repository/FeatureSettingsRepositories.ets；未初始化时明确报错，不返回空实现 */
  static get backupSettingsRepository(): BackupSettingsRepository {
    if (AppModule.backupSettingsRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.backupSettingsRepositoryInstance;
  }
  /** WebDAV 备份网关（备份/恢复页的数据面；未初始化时明确报错，不返回空实现） */
  static get webDavBackupRepository(): WebDavBackupRepository {
    if (AppModule.webDavBackupRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.webDavBackupRepositoryInstance;
  }
  /** 备份/恢复入口（上游 di/appModule.kt:535；未初始化时明确报错，不返回空实现） */
  static get backupRestoreRepository(): BackupRestoreRepository {
    if (AppModule.backupRestoreRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.backupRestoreRepositoryInstance;
  }
  /** WebDAV 备份用例（薄编排） */
  static get webDavBackupUseCase(): WebDavBackupUseCase {
    if (AppModule.webDavBackupUseCaseInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.webDavBackupUseCaseInstance;
  }
  /** 上游 data/repository/HomepageSettingsRepository.ets；未初始化时明确报错，不返回空实现 */
  static get homepageSettingsRepository(): HomepageSettingsRepository {
    if (AppModule.homepageSettingsRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.homepageSettingsRepositoryInstance;
  }
  /** 上游 data/repository/ImportBookSettingsRepository.ets；未初始化时明确报错，不返回空实现 */
  static get importBookSettingsRepository(): ImportBookSettingsRepository {
    if (AppModule.importBookSettingsRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.importBookSettingsRepositoryInstance;
  }

  // ── 收口接线 第 4 批的读取口 ───────────────────────────────────────────────
  /** 上游 BookSourceCheckRepository（data/repository/BookSourceCheckRepository.ets）；未初始化时明确报错，不返回空实现 */
  static get bookSourceCheckRepository(): BookSourceCheckRepository {
    if (AppModule.bookSourceCheckRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.bookSourceCheckRepositoryInstance;
  }

  // ── 收口接线 第 5 批的读取口：给上层用例/服务取 DAO ─────────────────────────
  /** 上游 SearchKeywordDao（data/SearchKeywordDaoImpl.ets）；未初始化时明确报错，不返回空实现 */
  static get searchKeyword(): SearchKeywordDao {
    if (AppModule.searchKeywordDao === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.searchKeywordDao;
  }
  /** 上游 SearchContentHistoryDao（data/SearchContentHistoryDaoImpl.ets）；未初始化时明确报错，不返回空实现 */
  static get searchContentHistory(): SearchContentHistoryDao {
    if (AppModule.searchContentHistoryDao === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.searchContentHistoryDao;
  }
  /** 上游 SearchBookDao（data/SearchBookDaoImpl.ets）；未初始化时明确报错，不返回空实现 */
  static get searchBook(): SearchBookDao {
    if (AppModule.searchBookDao === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.searchBookDao;
  }
  /** 上游 data/repository/SearchRepository.kt 的实现（data/repository/SearchRepository.ets）；未初始化时明确报错，不返回空实现 */
  static get searchRepository(): SearchRepository {
    if (AppModule.searchRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.searchRepositoryInstance;
  }
  /** 上游 data/repository/AppLocaleRepository.kt 的实现（data/repository/AppLocaleRepository.ets）；未初始化时明确报错，不返回空实现 */
  static get appLocale(): AppLocaleRepository {
    if (AppModule.appLocaleRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.appLocaleRepositoryInstance;
  }
  /** 上游 RssStarDao（data/RssStarDaoImpl.ets）；未初始化时明确报错，不返回空实现 */
  static get rssStar(): RssStarDao {
    if (AppModule.rssStarDao === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.rssStarDao;
  }
  /** 上游 RssReadRecordDao（data/RssReadRecordDaoImpl.ets）；未初始化时明确报错，不返回空实现 */
  static get rssReadRecord(): RssReadRecordDao {
    if (AppModule.rssReadRecordDao === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.rssReadRecordDao;
  }
  /** 上游 RssArticleDao（data/RssArticleDaoImpl.ets）；未初始化时明确报错，不返回空实现 */
  static get rssArticle(): RssArticleDao {
    if (AppModule.rssArticleDao === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.rssArticleDao;
  }
  /** 上游 ReadRecordDao（data/ReadRecordDaoImpl.ets）；未初始化时明确报错，不返回空实现 */
  static get readRecord(): ReadRecordDao {
    if (AppModule.readRecordDao === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.readRecordDao;
  }
  /** 上游 CacheDao（data/CacheDaoImpl.ets）；未初始化时明确报错，不返回空实现 */
  static get cache(): CacheDao {
    if (AppModule.cacheDao === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.cacheDao;
  }
  /** 上游 AiProfileDao（data/AiProfileDaoImpl.ets）；未初始化时明确报错，不返回空实现 */
  static get aiProfile(): AiProfileDao {
    if (AppModule.aiProfileDao === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.aiProfileDao;
  }
  /**
   * 上游 AiProfileRepository（data/repository/AiProfileRepository.ets）。
   * 进程内单实例：UI 侧（ui/config/ai/**）只经此取，禁止自行 new（会造出第二份缓存态）。
   */
  static get aiProfileRepository(): AiProfileRepository {
    if (AppModule.aiProfileRepoInstance === null) {
      AppModule.aiProfileRepoInstance = new AiProfileRepository(AppModule.aiProfile);
    }
    return AppModule.aiProfileRepoInstance;
  }
  /** 上游 BookDao（data/BookDaoImpl.ets）；未初始化时明确报错，不返回空实现 */
  static get book(): BookDao {
    if (AppModule.bookDao === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.bookDao;
  }
  /** 上游 AiArtifactDao（data/AiArtifactDaoImpl.ets）；未初始化时明确报错，不返回空实现 */
  static get aiArtifact(): AiArtifactDao {
    if (AppModule.aiArtifactDao === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.aiArtifactDao;
  }
  /** 上游 CookieDao（data/CookieDaoImpl.ets）；未初始化时明确报错，不返回空实现 */
  static get cookie(): CookieDao {
    if (AppModule.cookieDao === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.cookieDao;
  }

  // ── 收口接线 第 6 批的读取口：平台上下文 / 设置仓储 / 首页看板 / 漫画导出 / 翻译缓存 ──────
  /** 应用上下文（EntryAbility.onCreate 传给 init 的那个）；未初始化时明确报错，不返回空值 */
  static get context(): common.UIAbilityContext {
    if (AppModule.appContext === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.appContext;
  }
  /** 上游 SettingsRepository（data/SettingsRepository.ets 的 ConfigPrefSettingsRepository 落地）；未初始化时明确报错 */
  static get settingsRepository(): SettingsRepository {
    if (AppModule.settingsRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.settingsRepositoryInstance;
  }
  /** 上游 HomeDashboardRepository（首页看板统计 + 最近阅读）；未初始化时明确报错 */
  static get homeDashboardRepository(): HomeDashboardRepository {
    if (AppModule.homeDashboardRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.homeDashboardRepositoryInstance;
  }
  /** 上游 MangaExportRepository（漫画导出）；未初始化时明确报错 */
  static get mangaExportRepository(): MangaExportRepository {
    if (AppModule.mangaExportRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.mangaExportRepositoryInstance;
  }
  /** 上游 TranslationCacheRepositoryImpl（翻译缓存文件读写；缓存根 = context.cacheDir + '/translation'）；未初始化时明确报错 */
  static get translationCacheRepository(): TranslationCacheRepositoryImpl {
    if (AppModule.translationCacheRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.translationCacheRepositoryInstance;
  }
  /** 上游 data/repository/VideoContentRepository.kt 的实现（video_temp 缓存根 = context.cacheDir）；未初始化时明确报错 */
  static get videoContentRepository(): VideoContentRepository {
    if (AppModule.videoContentRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.videoContentRepositoryInstance;
  }

  // ── 收口接线 第 7 批的读取口：私密访问宿主 / 私密访问网关 / AI 工具仓储 ──────────
  /** 上游 data/repository/PrivateAccessRepository.kt 的落地；未初始化时明确报错，不返回空实现 */
  static get privateAccessRepository(): PrivateAccessRepository {
    if (AppModule.privateAccessRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.privateAccessRepositoryInstance;
  }
  /** 上游 domain/gateway/PrivateAccessGateway 的 isGrantedNow 实现（PrivateAccessRepositoryImpl）；未初始化时明确报错 */
  static get privateAccessGateway(): PrivateAccessGateway {
    if (AppModule.privateAccessGatewayInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.privateAccessGatewayInstance;
  }
  /** 上游 data/repository/AiToolRepository.kt 的实现；未初始化时明确报错，不返回空实现 */
  static get aiToolRepository(): AiToolRepository {
    if (AppModule.aiToolRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.aiToolRepositoryInstance;
  }

  // ── 收口接线 第 8 批的读取口：漫画本地加载器 / 书缓存维护 / 词典仓储 ─────────────
  /** 上游 data/repository/manga/LocalMangaLoader.kt 的落地（缓存根 = context.cacheDir + '/local-manga'）；未初始化时明确报错 */
  static get localMangaLoader(): LocalMangaLoader {
    if (AppModule.localMangaLoaderInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.localMangaLoaderInstance;
  }
  /** 上游 data/repository/BookCacheMaintenanceRepository.kt 的实现（书缓存根 = context.filesDir + '/book_cache'）；未初始化时明确报错 */
  static get bookCacheMaintenanceRepository(): BookCacheMaintenanceRepository {
    if (AppModule.bookCacheMaintenanceRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.bookCacheMaintenanceRepositoryInstance;
  }
  /** 上游 data/repository/BookCacheCleanupRepository.kt 的实现（书缓存根同 BookCacheMaintenance）；未初始化时明确报错 */
  static get bookCacheCleanupRepository(): BookCacheCleanupRepository {
    if (AppModule.bookCacheCleanupRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.bookCacheCleanupRepositoryInstance;
  }
  /** 上游 data/repository/BookCacheManageRepository.kt 的实现（缓存管理页）；未初始化时明确报错 */
  static get bookCacheManageRepository(): BookCacheManageRepository {
    if (AppModule.bookCacheManageRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.bookCacheManageRepositoryInstance;
  }
  /** 上游 data/repository/DictionaryRepositoryImpl.kt 的实现（书缓存根同 BookCacheMaintenance）；未初始化时明确报错 */
  static get dictionaryRepository(): DictionaryRepositoryImpl {
    if (AppModule.dictionaryRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.dictionaryRepositoryInstance;
  }


  /** 上游 database.bookSourceDao 槽位（data/BookSourceDaoImpl.ets）；与 chapterSourceDao 不同用途，见槽位注释 */
  static get bookSourceDao(): BookSourceDao {
    if (AppModule.bookSourceDaoInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.bookSourceDaoInstance;
  }

  /** 上游 data/repository/ReadRecordRepository.kt 的产品实现（阅读记录仓储；DAO 层的 readRecord 槽位不变） */
  static get readRecordRepository(): ReadRecordRepositoryImpl {
    if (AppModule.readRecordRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.readRecordRepositoryInstance;
  }

  /** 上游 data/repository/CacheBookDownloadRepository.kt 的产品实现（缓存下载入口，4 个 start 重载） */
  static get cacheBookDownload(): CacheBookDownloadRepository {
    if (AppModule.cacheBookDownloadInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.cacheBookDownloadInstance;
  }

  /** 迁移支持端口的产品实现（BookMigrationSupportPort）：换源 / 批量换源 / 加入书架迁移共用 */
  static get bookMigrationSupport(): BookMigrationSupportImpl {
    if (AppModule.bookMigrationSupportInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.bookMigrationSupportInstance;
  }

  /** 上游 data/repository/manga/MangaReaderActionRepository.kt 的实现（漫画动作侧：加书架 / 换源 / 存图 / 付费重取目录） */
  static get mangaReaderActionRepository(): MangaReaderActionRepository {
    if (AppModule.mangaReaderActionRepositoryInstance === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.mangaReaderActionRepositoryInstance;
  }

  /** 对应上游 Book.isEpub：本地书 + 文件名后缀 .epub */
  private static isLocalEpub(book: Book): boolean {
    if (!AppModule.isLocalBook(book)) {
      return false;
    }
    return Book.endsWithIgnoreCase(book.originName, '.epub') ||
      Book.endsWithIgnoreCase(Book.baseName(book.bookUrl), '.epub');
  }
}

/**
 * AppConfigStoreDao 的装配装饰器：把持久化的阅读设置同步到 AppModule 的同步读取口。
 *
 * 为什么需要它：正文管线（`help/book/ContentProcessor.ets`）的设计是「装配时给一份
 * SettingsSnapshot」，本身同步；阅读设置却是 preferences 里的异步 JSON。没有这层缓存，
 * 管线要么拿到恒为 0 的假快照，要么得把整条 getContent 改成异步。
 *
 * 覆盖面：`pages/Index.ets` 启动读、`view/SettingsSheet.ets` 保存、备份恢复后的 save、
 * `service/BookSearchService.ets` 搜索前读 —— 都走 AppModule.settings，因此快照不会落后于落库值。
 * 语义与上游 ReadSettingsGateway 的「读当前设置」等价，只是取值时点被收敛到 load / save。
 */
class ReadConfigTrackingStore implements AppConfigStoreDao {
  private readonly inner: AppConfigStoreDao;

  constructor(inner: AppConfigStoreDao) {
    this.inner = inner;
  }

  async loadReadConfig(): Promise<ReadBookConfig> {
    const config: ReadBookConfig = await this.inner.loadReadConfig();
    AppModule.cacheReadConfig(config);
    return config;
  }

  async saveReadConfig(config: ReadBookConfig): Promise<void> {
    await this.inner.saveReadConfig(config);
    AppModule.cacheReadConfig(config);
  }

  // ConfigPrefStore 端口原样透传：这层只负责阅读设置的内存快照，不改变通用键值语义
  async loadAll(): Promise<Map<string, ConfigValue>> {
    return this.inner.loadAll();
  }

  async persist(values: Map<string, ConfigValue>): Promise<void> {
    await this.inner.persist(values);
  }
}

/**
 * help/book/VideoBookPreloader 的组合根适配（issue #770）：把 AppModule 既有槽位收成 VideoBookPreloaderDeps。
 * 六个方法的去处：getBook → bookRepo；getChapterList → chapterRepo；getBookSource → bookSourceRepo；
 * loadBookInfo / loadChapters → VideoContentRepository（上游同名方法）；replaceChaptersAndUpdateBook →
 * 上游 BookRepository.replaceChaptersAndUpdateBook，本端 BookRepository 无该事务口，按 VideoPlayerScreen.ets:154
 * 的既有 canonical 两步（先目录覆盖写、再书籍行）组合；oldBookUrl 的旧行迁移未实现（同该屏口径）。
 */
class VideoBookPreloaderDepsImpl implements VideoBookPreloaderDeps {
  getBook(bookUrl: string): Promise<Book | null> {
    return AppModule.books.getBook(bookUrl);
  }

  getChapterList(bookUrl: string): Promise<BookChapter[]> {
    return AppModule.chapters.getChapterList(bookUrl);
  }

  getBookSource(origin: string): Promise<BookSource | null> {
    return AppModule.bookSources.getBookSource(origin);
  }

  loadBookInfo(source: BookSource, book: Book): Promise<void> {
    return AppModule.videoContentRepository.loadBookInfo(source, book);
  }

  loadChapters(source: BookSource, book: Book): Promise<BookChapter[]> {
    return AppModule.videoContentRepository.loadChapters(source, book);
  }

  async replaceChaptersAndUpdateBook(book: Book, chapters: BookChapter[], oldBookUrl: string): Promise<void> {
    await AppModule.books.insertChapters(book.bookUrl, chapters);
    await AppModule.books.update(book);
  }
}
