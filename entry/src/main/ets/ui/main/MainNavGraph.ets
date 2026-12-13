import {
  BookInfoParam,
  BookInfoEditParam,
  SearchContentParam,
  TxtTocRulePreviewParam,
  CacheMaintenanceParam,
  CrashReportParam,
  BookSourceDebugParam,
  RssSourceDebugParam,
  ROUTE_RSS_SOURCE_DEBUG,
  ROUTE_RULE_SUB,
  TxtTocRuleParam,
  BookKnowledgeParam,
  BookManageParam,
  BookSourceManageParam,
  CastPageParam,
  ExploreShowParam,
  ReadAloudParam,
  SearchParam,
  TocParam,
  BookSourceEditParam,
  ROUTE_ABOUT,
  ROUTE_CRASH_REPORT,
  ROUTE_AI_CHAT,
  ROUTE_ALL_BOOKMARK,
  ROUTE_BOOK_CACHE_MANAGE,
  ROUTE_CACHE_MAINTENANCE,
  ROUTE_BOOK_INFO,
  ROUTE_BOOK_INFO_EDIT,
  ROUTE_BOOK_SOURCE_DEBUG,
  ROUTE_BOOK_SOURCE_EDIT,
  ROUTE_BOOK_SOURCE_MANAGE,
  ROUTE_CACHE,
  ROUTE_DICT_RULE,
  ROUTE_EXPLORE_SHOW,
  ROUTE_FILE_MANAGE,
  ROUTE_HIGHLIGHT_TAG_RULE,
  ROUTE_IMPORT_LOCAL,
  ROUTE_IMPORT_REMOTE,
  ROUTE_BOOK_KNOWLEDGE,
  ROUTE_BOOK_MANAGE,
  ROUTE_CAST_EFFECTS,
  ROUTE_CAST_CAPSULE_STYLE,
  ROUTE_TTS_CACHE,
  ROUTE_READ_VIDEO,
  VideoPlayerParam,
  WebViewParam,
  ReplaceEditParam,
  ROUTE_CAST_REGEX,
  ROUTE_CAST_RECOGNITION,
  ROUTE_CAST_ROLES,
  ROUTE_CAST_VOICES,
  ROUTE_CLOUD_TTS,
  ROUTE_READ_ALOUD,
  ROUTE_AUDIO_PLAY,
  AudioPlayParam,
  ROUTE_READ_BOOK,
  ROUTE_READ_MANGA,
  MangaReaderParam,
  ROUTE_TOC,
  ROUTE_READ_RECORD,
  ROUTE_REPLACE_EDIT,
  ROUTE_REPLACE_RULES,
  ROUTE_RSS_SOURCE_EDIT,
  ROUTE_RSS_SOURCE_MANAGE,
  ROUTE_DEBUG_CMP_PILOT,
  ROUTE_DEBUG_WIDGET_GALLERY,
  ROUTE_SEARCH,
  ROUTE_SEARCH_CONTENT,
  ROUTE_SETTINGS,
  ROUTE_SETTINGS_BACKUP,
  ROUTE_SETTINGS_OTHER,
  ROUTE_SETTINGS_READ,
  ROUTE_SETTINGS_THEME,
  ROUTE_SOURCE_LOGIN,
  ROUTE_TXT_TOC_RULE,
  ROUTE_TXT_TOC_RULE_PREVIEW,
  ROUTE_WEB_VIEW,
  ReadBookParam
} from './MainNavKey';
import { MainNavigator } from './MainNavigator';
import { UnimplementedRouteScreen } from './UnimplementedRouteScreen';
import { WidgetGalleryScreen } from '../widget/WidgetGalleryScreen';
import { CmpPilotScreen } from '../debug/CmpPilotScreen';
import { BookInfoDetailHost } from '../book/info/BookInfoRouteScreen';
import { BookTocRouteScreen } from '../book/toc/BookTocRouteScreen';
import { AudioPlayScreen } from '../book/audio/AudioPlayScreen';
import { ReadAloudRouteScreen } from '../book/readaloud/ReadAloudRouteScreen';
import { ReadRecordRouteScreen } from '../book/readRecord/ReadRecordRouteScreen';
import { MangaReaderRouteScreen } from '../book/manga/MangaReaderRouteScreen';
import { BookshelfManageRouteScreen } from '../book/manage/BookshelfManageRouteScreen';
import { BookKnowledgeRouteScreen } from '../book/knowledge/BookKnowledgeRouteScreen';
import { BookCacheManageScreen } from '../book/cache/manage/BookCacheManageScreen';
import { CacheMaintenanceScreen } from '../book/cache/manage/CacheMaintenanceScreen';
import { BookInfoEditScreen } from '../book/info/edit/BookInfoEditScreen';
import { SearchContentScreen } from '../book/searchContent/SearchContentScreen';
import { TxtTocRulePreviewScreen } from '../book/toc/rule/preview/TxtTocRulePreviewScreen';
import { CrashReportScreen } from '../about/CrashReportScreen';
import { ImportBookScreen } from '../book/import/ImportBookScreen';
import { RemoteBookScreen } from '../book/import/RemoteBookScreen';
import { BookSourceDebugScreen } from '../book/source/debug/BookSourceDebugScreen';
import { RssSourceDebugScreen } from '../rss/source/debug/RssSourceDebugScreen';
import { RuleSubScreen } from '../rss/subscription/RuleSubScreen';
import { CastRoleListScreen } from '../book/readaloud/cast/CastRoleListScreen';
import { CastVoicePoolScreen } from '../book/readaloud/cast/CastVoicePoolScreen';
import { TtsCacheScreen } from '../book/readaloud/cache/TtsCacheScreen';
import { WebViewRouteScreen } from '../browser/WebViewRouteScreen';
import { ReplaceEditScreen } from '../replace/edit/ReplaceEditScreen';
import { DictRuleScreen } from '../dict/rule/DictRuleScreen';
import { HighlightTagRuleScreen } from '../highlightTagRule/HighlightTagRuleScreen';
import { VideoPlayerScreen } from '../book/video/VideoPlayerScreen';
import { RegexCastRuleScreen } from '../book/readaloud/cast/RegexCastRuleScreen';
import { MultiRoleRecognitionScreen } from '../book/readaloud/cast/MultiRoleRecognitionScreen';
import { CastEffectBgmScreen } from '../book/readaloud/cast/CastEffectBgmScreen';
import { CastCapsuleStyleScreen } from '../book/readaloud/cast/CastCapsuleStyleScreen';
import { CloudTtsEngineScreen } from '../book/readaloud/cloudtts/CloudTtsEngineScreen';
import { BookSourceEditRouteScreen } from './routes/BookSourceEditRouteScreen';
import { BookSourceManageRouteScreen } from './routes/BookSourceManageRouteScreen';
import { BackupRouteScreen } from './routes/BackupRouteScreen';
import { ConfigSectionScreen } from '../config/ConfigSectionScreen';
import { ConfigRoutes } from '../config/ConfigNav';
import { ReaderShell } from '../reader/ReaderShell';
import { ReplaceRulesRouteScreen } from './routes/ReplaceRulesRouteScreen';
import { SearchRouteScreen } from './routes/SearchRouteScreen';
import { TxtTocRuleRouteScreen } from './routes/TxtTocRuleRouteScreen';
import { SettingsRouteScreen } from './routes/SettingsRouteScreen';
import { AboutRouteScreen } from './routes/AboutRouteScreen';
import { AllBookmarkRouteScreen } from './routes/AllBookmarkRouteScreen';
import { FileManageRouteScreen } from './routes/FileManageRouteScreen';
import { FeatureUnavailableScreen } from './routes/FeatureUnavailableScreen';
import { ExploreSourcePage } from './explore/ExploreSourcePage';
import { AiChatRouteScreen } from '../ai/AiChatRouteScreen';
import { Book } from '../../data/entities/Book';
import { SearchBook } from '../../data/entities/SearchBook';
import { AppModule } from '../../di/AppModule';
import { Logger } from '../../utils/AppLog';

/**
 * 主界面导航图。上游：ui/main/MainNavGraph.kt 的 entryProvider { entry<MainRouteXxx> { ... } }
 *
 * 上游按类型注册 90+ 个 entry；ArkTS 侧按路由名分派，落地情况：
 *   已实现（本波次）：书源管理 / 书源编辑 / 全局搜索（三域合并，#183） / 替换净化 / TXT 目录规则 /
 *                    书籍详情 / 阅读页 / 设置（占位）/ 备份恢复
 *   已登记未实现：其余路由统一进 UnimplementedRouteScreen，页面上写明上游归属，
 *                不静默空白，也不假装功能在。
 *
 * 每个页面的入参约定与上游一致：页面只拿 onBack / onXxx 回调，不直接碰导航栈；
 * 这里（等价上游的 entryProvider 闭包）负责把回调接到 MainNavigator 上。
 */
@Component
export struct MainNavGraphContent {
  @Prop routeName: string = '';
  /** 与各 RouteScreen 一致：阅读主题从 AppStorage 取（MangaReaderRouteScreen.theme） */
  @StorageProp('readTheme') readTheme: number = 0;

  private bookInfoParam(): BookInfoParam {
    return MainNavigator.routeParam(this.routeName) as BookInfoParam;
  }

  private tocParam(): TocParam {
    return MainNavigator.routeParam(this.routeName) as TocParam;
  }

  private bookManageParam(): BookManageParam {
    return MainNavigator.routeParam(this.routeName) as BookManageParam;
  }

  private bookKnowledgeParam(): BookKnowledgeParam {
    return MainNavigator.routeParam(this.routeName) as BookKnowledgeParam;
  }

  private castPageParam(): CastPageParam {
    return MainNavigator.routeParam(this.routeName) as CastPageParam;
  }

  private exploreShowParam(): ExploreShowParam {
    return MainNavigator.routeParam(this.routeName) as ExploreShowParam;
  }

  private mangaParam(): MangaReaderParam {
    return MainNavigator.routeParam(this.routeName) as MangaReaderParam;
  }

  private readAloudParam(): ReadAloudParam {
    return MainNavigator.routeParam(this.routeName) as ReadAloudParam;
  }

  private readBookParam(): ReadBookParam {
    return MainNavigator.routeParam(this.routeName) as ReadBookParam;
  }

  private bookSourceEditParam(): BookSourceEditParam {
    return MainNavigator.routeParam(this.routeName) as BookSourceEditParam;
  }

  private bookInfoEditParam(): BookInfoEditParam {
    return MainNavigator.routeParam(this.routeName) as BookInfoEditParam;
  }

  private searchContentParam(): SearchContentParam {
    return MainNavigator.routeParam(this.routeName) as SearchContentParam;
  }

  /** 全局搜索页入参（#183 三域合并页；上游 MainRouteSearch(key, scopeRaw) 字段） */
  private searchParam(): SearchParam {
    return MainNavigator.routeParam(this.routeName) as SearchParam;
  }

  private txtTocRulePreviewParam(): TxtTocRulePreviewParam {
    return MainNavigator.routeParam(this.routeName) as TxtTocRulePreviewParam;
  }

  private crashReportParam(): CrashReportParam {
    return MainNavigator.routeParam(this.routeName) as CrashReportParam;
  }

  private back(): void {
    MainNavigator.navigateBack();
  }

  /**
   * 阅读记录里点某本书。上游 MainNavGraph.kt:1436-1445：
   * bookDao.getBook(name, author) 命中就开阅读页，没命中就跳「搜书」并带上书名。
   * 本端 BookRepository 没有 name+author 查询口，用 getAll() 在同一张表上过滤（等价语义）。
   */
  private async openBookByNameAuthor(bookName: string, bookAuthor: string): Promise<void> {
    try {
      const all: Book[] = await AppModule.books.getAll();
      for (const book of all) {
        if (book.name === bookName && book.author === bookAuthor) {
          const param: ReadBookParam = new ReadBookParam();
          param.bookUrl = book.bookUrl;
          MainNavigator.navigateToRoute(ROUTE_READ_BOOK, param);
          return;
        }
      }
    } catch (err) {
      Logger.error('openBookByNameAuthor lookup failed: ' + (err as Error).message);
    }
    const searchParam: SearchParam = new SearchParam();
    searchParam.key = bookName;
    MainNavigator.navigateToRoute(ROUTE_SEARCH, searchParam);
  }

  private openBookInfo(book: Book): void {
    const param: BookInfoParam = new BookInfoParam();
    param.name = book.name;
    param.author = book.author;
    param.bookUrl = book.bookUrl;
    param.origin = book.origin;
    param.coverPath = book.coverPath;
    MainNavigator.navigateToRoute(ROUTE_BOOK_INFO, param);
  }

  build() {
    Column() {
      if (this.routeName === ROUTE_BOOK_SOURCE_MANAGE) {
        BookSourceManageRouteScreen({
          onBack: () => {
            this.back();
          },
          onOpenDebug: (sourceUrl: string) => {
            const param: BookSourceDebugParam = new BookSourceDebugParam();
            param.sourceUrl = sourceUrl;
            MainNavigator.navigateToRoute(ROUTE_BOOK_SOURCE_DEBUG, param);
          }
        })
      } else if (this.routeName === ROUTE_BOOK_SOURCE_EDIT) {
        BookSourceEditRouteScreen({
          sourceUrl: this.bookSourceEditParam().sourceUrl,
          onBack: () => {
            this.back();
          }
        })
      } else if (this.routeName === ROUTE_SEARCH) {
        // 三域合并页（#183 规格 v2 §2.5）：入参透传（key / scopeRaw），
        // 加书架 toast+回退留在宿主（原 onBookAdded 行为逐字保留）
        SearchRouteScreen({
          initialKeyword: this.searchParam().key,
          initialScopeRaw: this.searchParam().scopeRaw,
          onBack: () => {
            this.back();
          },
          onBookAdded: (bookName: string) => {
            this.getUIContext().getPromptAction()
              .showToast({ message: '《' + bookName + '》已加入书架', duration: 2000 });
            MainNavigator.requestShelfRefresh();
            this.back();
          }
        })
      } else if (this.routeName === ROUTE_SEARCH_CONTENT) {
        // 上游 MainNavGraph.kt:1285 entry<MainRouteSearchContent>（阅读页叠层；本端由宿主推）
        SearchContentScreen({
          bookUrl: this.searchContentParam().bookUrl,
          searchWord: this.searchContentParam().searchWord,
          onBack: () => {
            this.back();
          },
          onOpenChapter: (bookUrl: string, chapterIndex: number) => {
            const param: ReadBookParam = new ReadBookParam();
            param.bookUrl = bookUrl;
            param.chapterIndex = chapterIndex;
            MainNavigator.navigateToRoute(ROUTE_READ_BOOK, param);
          }
        })
      } else if (this.routeName === ROUTE_REPLACE_RULES) {
        ReplaceRulesRouteScreen({
          onBack: () => {
            this.back();
          }
        })
      } else if (this.routeName === ROUTE_TXT_TOC_RULE) {
        TxtTocRuleRouteScreen({
          onBack: () => {
            this.back();
          }
        })
      } else if (this.routeName === ROUTE_BOOK_INFO) {
        BookInfoDetailHost({
          bookUrl: this.bookInfoParam().bookUrl,
          name: this.bookInfoParam().name,
          author: this.bookInfoParam().author,
          origin: this.bookInfoParam().origin,
          coverPath: this.bookInfoParam().coverPath,
          onBack: () => {
            this.back();
          },
          onOpenReader: (bookUrl: string, inBookshelf: boolean, chapterChanged: boolean) => {
            const param: ReadBookParam = new ReadBookParam();
            param.bookUrl = bookUrl;
            param.inBookshelf = inBookshelf;
            param.chapterChanged = chapterChanged;
            MainNavigator.navigateToRoute(ROUTE_READ_BOOK, param);
          },
          onOpenToc: (bookUrl: string) => {
            const param: TocParam = new TocParam();
            param.bookUrl = bookUrl;
            MainNavigator.navigateToRoute(ROUTE_TOC, param);
          },
          onOpenSearch: (keyword: string) => {
            const param: SearchParam = new SearchParam();
            param.key = keyword;
            MainNavigator.navigateToRoute(ROUTE_SEARCH, param);
          },
          // 集成接线（agent-4）：上游 onOpenKnowledgeList(bookUrl) → MainRouteBookKnowledgeList(bookUrl)
          onOpenKnowledgeList: (bookUrl: string) => {
            const param: BookKnowledgeParam = new BookKnowledgeParam();
            param.bookUrl = bookUrl;
            MainNavigator.navigateToRoute(ROUTE_BOOK_KNOWLEDGE, param);
          },
          onShelfChanged: () => {
            MainNavigator.requestShelfRefresh();
          },
          onOpenBookInfoEdit: (bookUrl: string) => {
            const param: BookInfoEditParam = new BookInfoEditParam();
            param.bookUrl = bookUrl;
            MainNavigator.navigateToRoute(ROUTE_BOOK_INFO_EDIT, param);
          },
          onOpenBookInfo: (name: string, author: string, origin: string, coverPath: string) => {
            const param: BookInfoParam = new BookInfoParam();
            param.name = name;
            param.author = author;
            param.origin = origin;
            param.coverPath = coverPath;
            MainNavigator.navigateToRoute(ROUTE_BOOK_INFO, param);
          },
          onOpenExploreShow: (sourceUrl: string) => {
            const param: ExploreShowParam = new ExploreShowParam();
            param.bookSourceUrl = sourceUrl;
            MainNavigator.navigateToRoute(ROUTE_EXPLORE_SHOW, param);
          }
        })
      } else if (this.routeName === ROUTE_TOC) {
        BookTocRouteScreen({
          bookUrl: this.tocParam().bookUrl,
          onBack: () => {
            this.back();
          },
          onOpenChapter: (chapterIndex: number) => {
            const param: ReadBookParam = new ReadBookParam();
            param.bookUrl = this.tocParam().bookUrl;
            param.chapterIndex = chapterIndex;
            MainNavigator.navigateToRoute(ROUTE_READ_BOOK, param);
          },
          onOpenTocRulePreview: () => {
            const param: TxtTocRulePreviewParam = new TxtTocRulePreviewParam();
            param.bookUrl = this.tocParam().bookUrl;
            MainNavigator.navigateToRoute(ROUTE_TXT_TOC_RULE_PREVIEW, param);
          }
        })
      } else if (this.routeName === ROUTE_AUDIO_PLAY) {
        // 上游 MainNavGraph.kt:2031-2131 AudioPlayerMorphOverlay → 本端 NavDestination
        AudioPlayScreen({
          bookUrl: (MainNavigator.routeParam(this.routeName) as AudioPlayParam).bookUrl,
          onBack: () => {
            this.back();
          }
        })
      } else if (this.routeName === ROUTE_READ_ALOUD) {
        ReadAloudRouteScreen({
          bookUrl: this.readAloudParam().bookUrl,
          bookTitle: this.readAloudParam().bookTitle,
          autoPlay: this.readAloudParam().autoPlay,
          onBack: () => {
            this.back();
          },
          onOpenCastRoles: () => {
            const param: CastPageParam = new CastPageParam();
            param.bookUrl = this.readAloudParam().bookUrl;
            MainNavigator.navigateToRoute(ROUTE_CAST_ROLES, param);
          },
          onOpenCastVoices: () => {
            MainNavigator.navigateToRoute(ROUTE_CAST_VOICES, new CastPageParam());
          },
          onOpenCastRegex: () => {
            MainNavigator.navigateToRoute(ROUTE_CAST_REGEX, new CastPageParam());
          },
          onOpenCastEffects: (chapterIndex: number) => {
            const param: CastPageParam = new CastPageParam();
            param.bookUrl = this.readAloudParam().bookUrl;
            param.chapterIndex = chapterIndex;
            MainNavigator.navigateToRoute(ROUTE_CAST_EFFECTS, param);
          },
          onOpenCloudTts: () => {
            MainNavigator.navigateToRoute(ROUTE_CLOUD_TTS, new CastPageParam());
          }
        })
      } else if (this.routeName === ROUTE_READ_RECORD) {
        ReadRecordRouteScreen({
          onBack: () => {
            this.back();
          },
          onOpenBook: (bookName: string, bookAuthor: string) => {
            this.openBookByNameAuthor(bookName, bookAuthor);
          }
        })
      } else if (this.routeName === ROUTE_BOOK_MANAGE || this.routeName === ROUTE_CACHE) {
        // 上游把书架管理挂在 MainRouteCache 上（MainNavGraph.kt:859-873 entry<MainRouteCache>
        // → BookshelfManageRouteScreen），'cache' 因此与 ROUTE_BOOK_MANAGE 同页（集成接线 agent-4）
        BookshelfManageRouteScreen({
          // 'cache' 没有人 push 参数（上游 MainRouteCache(groupId) 由书架下拉带分组号进来，
          // 那条入口走 ROUTE_BOOK_MANAGE），这里给 -1 兜底，避免读到空参数
          groupId: this.routeName === ROUTE_CACHE ? -1 : this.bookManageParam().groupId,
          onBack: () => {
            this.back();
          },
          // 集成接线（agent-4）：上游 onOpenBookInfo(name, author, bookUrl) → MainRouteBookInfo
          onOpenBookInfo: (name: string, author: string, bookUrl: string) => {
            const param: BookInfoParam = new BookInfoParam();
            param.name = name;
            param.author = author;
            param.bookUrl = bookUrl;
            MainNavigator.navigateToRoute(ROUTE_BOOK_INFO, param);
          },
          // 波 1（issue #140 #43/#44）：管理页批量动作（移组/删除/换源）后书架页重读库
          // —— 与 BookInfoRouteScreen.onShelfChanged 同一通道（shelfRefreshTick）
          onOpenSourceManage: () => {
            MainNavigator.navigateToRoute(ROUTE_BOOK_SOURCE_MANAGE, new BookSourceManageParam());
          },
          onBooksChanged: (bookUrls: string[]) => {
            if (bookUrls.length > 0) {
              MainNavigator.requestShelfRefresh();
            }
          }
        })
      } else if (this.routeName === ROUTE_READ_MANGA) {
        // 上游 MainRouteReadManga；本端按已交付页面契约传 (theme, bookUrl, chapterIndex)
        MangaReaderRouteScreen({
          theme: this.readTheme,
          bookUrl: this.mangaParam().bookUrl,
          chapterIndex: this.mangaParam().chapterIndex,
          onExit: () => {
            this.back();
          }
        })
      } else if (this.routeName === ROUTE_BOOK_KNOWLEDGE) {
        BookKnowledgeRouteScreen({
          bookUrl: this.bookKnowledgeParam().bookUrl,
          onBack: () => {
            this.back();
          }
        })
      } else if (this.routeName === ROUTE_CAST_ROLES) {
        CastRoleListScreen({
          bookUrl: this.castPageParam().bookUrl,
          onBack: () => {
            this.back();
          }
        })
      } else if (this.routeName === ROUTE_CAST_VOICES) {
        CastVoicePoolScreen({
          onBack: () => {
            this.back();
          }
        })
      } else if (this.routeName === ROUTE_CAST_REGEX) {
        RegexCastRuleScreen({
          onBack: () => {
            this.back();
          }
        })
      } else if (this.routeName === ROUTE_READ_VIDEO) {
        // 上游 MainNavGraph.kt:1247 VideoPlayerScreen（入口：书籍打开分派处，见 MainScreen.openShelfBook）
        VideoPlayerScreen({
          bookUrl: (MainNavigator.routeParam(this.routeName) as VideoPlayerParam).bookUrl,
          onBack: () => {
            this.back();
          }
        })
      } else if (this.routeName === ROUTE_TTS_CACHE) {
        TtsCacheScreen({
          onBack: () => {
            this.back();
          }
        })
      } else if (this.routeName === ROUTE_WEB_VIEW) {
        WebViewRouteScreen({
          url: (MainNavigator.routeParam(this.routeName) as WebViewParam).url,
          onBack: (currentUrl: string) => {
            this.back();
          }
        })
      } else if (this.routeName === ROUTE_CAST_RECOGNITION) {
        // 上游 ui/book/readaloud/cast/MultiRoleRecognitionScreen.kt（157 行）
        MultiRoleRecognitionScreen({
          onBack: () => {
            this.back();
          }
        })
      } else if (this.routeName === ROUTE_CAST_EFFECTS) {
        CastEffectBgmScreen({
          bookUrl: this.castPageParam().bookUrl,
          chapterIndex: this.castPageParam().chapterIndex,
          focus: this.castPageParam().focus,
          onBack: () => {
            this.back();
          }
        })
      } else if (this.routeName === ROUTE_CAST_CAPSULE_STYLE) {
        // 上游 ui/book/readaloud/cast/CastCapsuleStyleScreen.kt（775 行，pin 2e2c63c）
        CastCapsuleStyleScreen({
          onBack: () => {
            this.back();
          }
        })
      } else if (this.routeName === ROUTE_CLOUD_TTS) {
        CloudTtsEngineScreen({
          onBack: () => {
            this.back();
          }
        })
      } else if (this.routeName === ROUTE_READ_BOOK) {
        ReaderShell({
          bookUrl: this.readBookParam().bookUrl,
          chapterIndex: this.readBookParam().chapterIndex,
          onExit: () => {
            this.back();
          }
        })
      } else if (this.routeName === ROUTE_SETTINGS) {
        SettingsRouteScreen({
          onClose: () => {
            this.back();
          }
        })
      } else if (this.routeName === ROUTE_SETTINGS_BACKUP) {
        BackupRouteScreen({
          onBack: () => {
            this.back();
          }
        })
      } else if (this.routeName === ROUTE_SETTINGS_READ || this.routeName === ROUTE_SETTINGS_THEME) {
        // 我的页四分组子页直达（#183 W4-v2 补死项）：上一批只接了主入口 ROUTE_SETTINGS，
        // READ/THEME 两条路由点击落 UnimplementedRouteScreen 占位（known-deviations 登记）。
        // 设置二级页真身在 ConfigHost 体系（ui/config/**）：复位设置内部栈后直达目标子页
        //（ConfigSectionScreen，ui/config 域组件），不在本文件重复设置体系逻辑。
        ConfigSectionScreen({
          section: this.routeName === ROUTE_SETTINGS_READ ? ConfigRoutes.READ : ConfigRoutes.THEME,
          onBack: () => {
            this.back();
          }
        })
      } else if (this.routeName === ROUTE_DEBUG_CMP_PILOT) {
        // 鸿蒙独有：CMP 试点页（调试，正式版应移除）
        CmpPilotScreen({
          onBack: () => {
            this.back();
          }
        })
      } else if (this.routeName === ROUTE_DEBUG_WIDGET_GALLERY) {
        // 鸿蒙独有：组件库自检页（开发调试，正式版应移除）
        WidgetGalleryScreen({
          onBack: () => {
            this.back();
          }
        })
      } else if (this.routeName === ROUTE_AI_CHAT) {
        // 上游 MainNavGraph.kt:782 entry<MainRouteAiChat> → AiChatRouteScreen。
        // 端上已有完整对话页（ui/ai/AiChatRouteScreen.ets）；宿主没装配 AiChatPort 时，
        // 页面自己会显示「对话需要 AiChatPort」并给返回/设置两个按钮，不是白屏。
        AiChatRouteScreen({
          onBack: () => {
            this.back();
          }
        })
      } else if (this.routeName === ROUTE_BOOK_INFO_EDIT) {
        // 上游 MainNavGraph.kt:344 entry<MainRouteBookInfoEdit> → ui/book/info/edit/BookInfoEditScreen.kt
        BookInfoEditScreen({
          bookUrl: this.bookInfoEditParam().bookUrl,
          onBack: () => {
            this.back();
          },
          onSaved: () => {
            this.back();
          },
          onOpenKnowledge: (bookUrl: string) => {
            const param: BookKnowledgeParam = new BookKnowledgeParam();
            param.bookUrl = bookUrl;
            MainNavigator.navigateToRoute(ROUTE_BOOK_KNOWLEDGE, param);
          }
        })
      } else if (this.routeName === ROUTE_CACHE_MAINTENANCE) {
        // 上游 MainNavGraph.kt:881 entry<MainRouteCacheMaintenance> → ui/book/cache/manage/CacheMaintenanceScreen.kt
        CacheMaintenanceScreen({
          onBack: () => {
            this.back();
          }
        })
      } else if (this.routeName === ROUTE_TXT_TOC_RULE_PREVIEW) {
        // 上游 MainNavGraph.kt:1883 entry<MainRouteTxtTocRulePreview> → ui/book/toc/rule/preview/TxtTocRulePreviewScreen.kt
        TxtTocRulePreviewScreen({
          bookUrl: this.txtTocRulePreviewParam().bookUrl,
          currentTocRegex: this.txtTocRulePreviewParam().currentTocRegex,
          onBack: () => {
            this.back();
          },
          onApplied: () => {
            this.back();
          },
          onOpenManage: () => {
            const param: TxtTocRuleParam = new TxtTocRuleParam();
            param.pickForBookUrl = this.txtTocRulePreviewParam().bookUrl;
            MainNavigator.navigateToRoute(ROUTE_TXT_TOC_RULE, param);
          }
        })
      } else if (this.routeName === ROUTE_CRASH_REPORT) {
        // 上游 ui/about/CrashReportActivity（CrashHandler 拉起）；本端只能显式传 errorText 进入
        CrashReportScreen({
          errorText: this.crashReportParam().errorText,
          onClose: () => {
            this.back();
          },
          onRestart: () => {
            this.back();
          }
        })
      } else if (this.routeName === ROUTE_IMPORT_LOCAL) {
        // 上游 ui/book/import/local/ImportBookScreen.kt
        ImportBookScreen({
          onBack: () => {
            this.back();
          },
          onImported: (count: number) => {
            if (count > 0) {
              MainNavigator.requestShelfRefresh();
            }
            this.back();
          }
        })
      } else if (this.routeName === ROUTE_IMPORT_REMOTE) {
        // 上游 ui/book/import/remote/RemoteBookScreen.kt
        RemoteBookScreen({
          onBack: () => {
            this.back();
          }
        })
      } else if (this.routeName === ROUTE_BOOK_SOURCE_DEBUG) {
        // 上游 ui/book/source/debug/BookSourceDebugScreen.kt
        BookSourceDebugScreen({
          sourceUrl: (MainNavigator.routeParam(this.routeName) as BookSourceDebugParam).sourceUrl,
          onBack: () => {
            this.back();
          }
        })
      } else if (this.routeName === ROUTE_RSS_SOURCE_DEBUG) {
        // 上游 ui/rss/source/debug/RssSourceDebugScreen.kt
        RssSourceDebugScreen({
          sourceUrl: (MainNavigator.routeParam(this.routeName) as RssSourceDebugParam).sourceUrl,
          onBack: () => {
            this.back();
          }
        })
      } else if (this.routeName === ROUTE_RULE_SUB) {
        // 上游 ui/rss/subscription/RuleSubScreen.kt
        RuleSubScreen({
          onBack: () => {
            this.back();
          }
        })
      } else if (this.routeName === ROUTE_ABOUT) {
        // 上游 MainNavGraph.kt:1939 entry<MainRouteAbout> → ui/about/AboutScreen.kt
        AboutRouteScreen()
      } else if (this.routeName === ROUTE_ALL_BOOKMARK) {
        // 上游 MainNavGraph.kt:1895 entry<MainRouteAllBookmark> → ui/book/bookmark/AllBookmarkScreen.kt
        AllBookmarkRouteScreen()
      } else if (this.routeName === ROUTE_FILE_MANAGE) {
        // 上游 ui/file/FileManageActivity.kt（独立 Activity；根目录 = getExternalFilesDir().parent）
        FileManageRouteScreen()
      } else if (this.routeName === ROUTE_DICT_RULE) {
        // 上游 MainNavGraph.kt:1866 entry<MainRouteDictRule> → ui/dict/rule/DictRuleScreen.kt
        // 数据层已就绪（data/dao/DictRuleDao.ets、data/repository/DictRuleRepository.ets:17、
        // AppModule.dictRuleRepository:1201），原「无读取口」的不可用说明已失效，改接真实屏。
        DictRuleScreen({
          onBack: () => {
            this.back();
          }
        })
      } else if (this.routeName === ROUTE_REPLACE_EDIT) {
        // 上游 ui/replace/edit/ReplaceEditScreen.kt（入参 ReplaceEditRoute.kt: ruleId）
        ReplaceEditScreen({
          ruleId: (MainNavigator.routeParam(this.routeName) as ReplaceEditParam).ruleId,
          onBack: () => {
            this.back();
          }
        })
      } else if (this.routeName === ROUTE_HIGHLIGHT_TAG_RULE) {
        // 上游 MainNavGraph.kt:1857 entry<MainRouteHighlightTagRule> → ui/highlightTagRule/HighlightTagRuleScreen.kt
        // 数据层已就绪（data/dao/HighlightTagRuleDao.ets、data/repository/HighlightTagRuleRepository.ets:17、
        // AppModule.highlightTagRuleRepository:1194），原「无读取口」说明已失效，改接真实屏。
        HighlightTagRuleScreen({
          onBack: () => {
            this.back();
          }
        })
      } else if (this.routeName === ROUTE_BOOK_CACHE_MANAGE) {
        // 上游 MainNavGraph.kt:875 entry<MainRouteBookCacheManage> → ui/book/cache/manage/BookCacheManageScreen.kt
        // 下载/排队/暂停仍未移植（页面顶部提示条如实写明），本页只做「看缓存 + 删缓存」：
        // 数据全部来自 <filesDir>/book_cache 目录扫描与 chapters 表，不摆假按钮。
        BookCacheManageScreen({
          onBack: () => {
            this.back();
          },
          onOpenMaintenance: () => {
            MainNavigator.navigateToRoute(ROUTE_CACHE_MAINTENANCE, new CacheMaintenanceParam());
          }
        })
      } else if (this.routeName === ROUTE_EXPLORE_SHOW) {
        // 上游 MainNavGraph.kt 的 entry<MainRouteExploreShow> → feature/explore/ExploreShowScreen.kt
        // 2026-12-13 用户令（issue #183）：L2 重生长为 ExploreSourcePage（页签=exploreKinds 标题 + Grid 书籍网格，
        // 旧 List 版书单页 ExploreShowScreen 本 PR 删除）；点一本书走「详情页」：与上游一致，
        // 复用 MainRouteBookInfo（BookInfoParam 带 origin=书源主键）
        ExploreSourcePage({
          bookSourceUrl: this.exploreShowParam().bookSourceUrl,
          onBack: () => {
            this.back();
          },
          onOpenBook: (book: SearchBook) => {
            const param: BookInfoParam = new BookInfoParam();
            param.name = book.name;
            param.author = book.author;
            param.bookUrl = book.bookUrl;
            param.origin = book.origin.length > 0 ? book.origin : this.exploreShowParam().bookSourceUrl;
            param.coverPath = book.coverUrl === null ? '' : book.coverUrl;
            MainNavigator.navigateToRoute(ROUTE_BOOK_INFO, param);
          }
        })
      } else {
        UnimplementedRouteScreen({
          routeName: this.routeName,
          upstreamOwner: MainNavGraphContent.upstreamOwnerOf(this.routeName),
          onBack: () => {
            this.back();
          }
        })
      }
    }
    .width('100%')
    .height('100%')
  }

  /** 未实现路由的上游归属，供占位页写清楚「谁负责」 */
  private static upstreamOwnerOf(route: string): string {
    if (route === ROUTE_SOURCE_LOGIN) {
      return 'ui/login/SourceLoginActivity';
    }
    if (route === ROUTE_WEB_VIEW) {
      return 'ui/web/WebViewActivity';
    }
    if (route === ROUTE_RSS_SOURCE_MANAGE) {
      return 'ui/rss/source/RssSourceManageActivity';
    }
    if (route === ROUTE_RSS_SOURCE_EDIT) {
      return 'ui/rss/source/edit/RssSourceEditActivity';
    }
    if (route === ROUTE_BOOK_SOURCE_DEBUG) {
      return 'ui/book/source/debug/BookSourceDebugActivity';
    }
    if (route === ROUTE_SETTINGS_OTHER || route === ROUTE_SETTINGS_READ || route === ROUTE_SETTINGS_THEME) {
      return 'ui/config/（设置二级页，ConfigHost）';
    }
    if (route === ROUTE_IMPORT_LOCAL || route === ROUTE_IMPORT_REMOTE) {
      return 'ui/main/import（导入本地/远程书）';
    }
    if (route === ROUTE_BOOK_CACHE_MANAGE) {
      return 'ui/book/cache/BookCacheActivity';
    }
    if (route === ROUTE_SEARCH_CONTENT) {
      return 'ui/book/searchContent/SearchContentActivity';
    }
    if (route === ROUTE_EXPLORE_SHOW) {
      return 'feature/explore（书源发现）';
    }
    if (route === ROUTE_ABOUT) {
      return 'ui/about/AboutActivity';
    }
    if (route === ROUTE_REPLACE_EDIT) {
      return 'ui/replace/edit/ReplaceEditScreen.kt';
    }
    if (route === ROUTE_DICT_RULE) {
      return 'ui/dict/DictRuleActivity';
    }
    if (route === ROUTE_HIGHLIGHT_TAG_RULE) {
      return 'ui/config/（标签规则）';
    }
    if (route === ROUTE_ALL_BOOKMARK) {
      return 'ui/bookmark/AllBookmarkActivity';
    }
    if (route === ROUTE_AI_CHAT) {
      return 'feature/ai（AI 对话）';
    }
    if (route === ROUTE_FILE_MANAGE) {
      return 'ui/file/FileManageActivity';
    }
    return 'ui/main/MainNavGraph.kt 中对应的 entry';
  }
}

/**
 * 目的地标题（NavDestination.title 用）。
 *
 * 单一 Navigation 宿主（pages/Index.ets）把标题栏交给 NavDestination，标题文字从这里取：
 * 与上游各页面的 title 一致；未移植的路由给「目的地」，不假装有页面名。
 */
export function routeTitleOf(route: string): string {
  if (route === ROUTE_BOOK_SOURCE_MANAGE) {
    return '书源管理';
  }
  if (route === ROUTE_BOOK_SOURCE_EDIT) {
    return '编辑书源';
  }
  if (route === ROUTE_BOOK_SOURCE_DEBUG) {
    return '书源调试';
  }
  if (route === ROUTE_SEARCH) {
    return '搜索';
  }
  if (route === ROUTE_SEARCH_CONTENT) {
    return '搜索内容';
  }
  if (route === ROUTE_REPLACE_RULES) {
    return '替换净化';
  }
  if (route === ROUTE_REPLACE_EDIT) {
    return '编辑替换规则';
  }
  if (route === ROUTE_TXT_TOC_RULE) {
    return 'TXT 目录规则';
  }
  if (route === ROUTE_TXT_TOC_RULE_PREVIEW) {
    return '选择目录规则';
  }
  if (route === ROUTE_BOOK_INFO) {
    return '书籍详情';
  }
  if (route === ROUTE_BOOK_INFO_EDIT) {
    return '编辑书籍信息';
  }
  if (route === ROUTE_TOC) {
    return '目录';
  }
  if (route === ROUTE_READ_BOOK) {
    return '阅读';
  }
  if (route === ROUTE_READ_MANGA) {
    return '漫画阅读';
  }
  if (route === ROUTE_AUDIO_PLAY) {
    return '听书';
  }
  if (route === ROUTE_READ_ALOUD) {
    return '朗读';
  }
  if (route === ROUTE_READ_RECORD) {
    return '阅读记录';
  }
  if (route === ROUTE_BOOK_MANAGE || route === ROUTE_CACHE) {
    return '书架管理';
  }
  if (route === ROUTE_BOOK_KNOWLEDGE) {
    return '书籍知识';
  }
  if (route === ROUTE_CAST_ROLES) {
    return '角色';
  }
  if (route === ROUTE_CAST_VOICES) {
    return '音色池';
  }
  if (route === ROUTE_CAST_REGEX) {
    return '正则角色规则';
  }
  if (route === ROUTE_READ_VIDEO) {
    return '视频播放';
  }
  if (route === ROUTE_TTS_CACHE) {
    return 'TTS 缓存';
  }
  if (route === ROUTE_WEB_VIEW) {
    return '内置浏览器';
  }
  if (route === ROUTE_CAST_RECOGNITION) {
    return '多角色识别';
  }
  if (route === ROUTE_CAST_EFFECTS) {
    return '变声与背景音乐';
  }
  if (route === ROUTE_CAST_CAPSULE_STYLE) {
    return '朗读胶囊设置';
  }
  if (route === ROUTE_CLOUD_TTS) {
    return '云端 TTS 引擎';
  }
  if (route === ROUTE_SETTINGS) {
    return '设置';
  }
  if (route === ROUTE_SETTINGS_BACKUP) {
    return '备份与恢复';
  }
  if (route === ROUTE_SETTINGS_OTHER || route === ROUTE_SETTINGS_READ || route === ROUTE_SETTINGS_THEME) {
    return '设置';
  }
  if (route === ROUTE_AI_CHAT) {
    return 'AI 对话';
  }
  if (route === ROUTE_ABOUT) {
    return '关于';
  }
  if (route === ROUTE_CRASH_REPORT) {
    return '崩溃日志';
  }
  if (route === ROUTE_ALL_BOOKMARK) {
    return '书签与笔记';
  }
  if (route === ROUTE_FILE_MANAGE) {
    return '文件管理';
  }
  if (route === ROUTE_DICT_RULE) {
    return '字典规则';
  }
  if (route === ROUTE_HIGHLIGHT_TAG_RULE) {
    return '标签规则';
  }
  if (route === ROUTE_BOOK_CACHE_MANAGE) {
    return '缓存管理';
  }
  if (route === ROUTE_CACHE_MAINTENANCE) {
    return '缓存维护';
  }
  if (route === ROUTE_IMPORT_LOCAL) {
    return '导入书籍';
  }
  if (route === ROUTE_RSS_SOURCE_DEBUG) {
    return 'RSS 源调试';
  }
  if (route === ROUTE_RULE_SUB) {
    return '规则订阅';
  }
  if (route === ROUTE_IMPORT_REMOTE) {
    return '导入远程书';
  }
  if (route === ROUTE_SOURCE_LOGIN) {
    return '源登录';
  }
  if (route === ROUTE_WEB_VIEW) {
    return '内置浏览器';
  }
  if (route === ROUTE_RSS_SOURCE_MANAGE) {
    return 'RSS 源管理';
  }
  if (route === ROUTE_RSS_SOURCE_EDIT) {
    return '编辑 RSS 源';
  }
  if (route === ROUTE_EXPLORE_SHOW) {
    return '发现';
  }
  if (route === ROUTE_DEBUG_CMP_PILOT) {
    return 'CMP 试点（调试）';
  }
  if (route === ROUTE_DEBUG_WIDGET_GALLERY) {
    return '组件自检（调试）';
  }
  return '目的地';
}

/**
 * 哪些目的地的标题由系统标题栏（NavDestination.title）承载。
 *
 * 只有「视图侧按 ArkUI 重设计、body 不自绘顶栏」的这几条：返回交给系统与栈。
 * 其余页面（包括用 PageScaffold/AppBar 自绘顶栏的）继续 hideTitleBar(true)，
 * 否则会出现双标题栏 —— 2026-12-03 设备点检在 DictionaryRule / HighlightTagRule 上实测到
 * 「系统 TitleBar 137–332 压着屏内顶栏 332–528」，两屏改 PageScaffold 后从本表移除。
 */
export function routeUsesSystemTitleBar(route: string): boolean {
  return route === ROUTE_ABOUT
    || route === ROUTE_READ_RECORD
    || route === ROUTE_ALL_BOOKMARK
    || route === ROUTE_FILE_MANAGE
    || route === ROUTE_BOOK_CACHE_MANAGE;
}


