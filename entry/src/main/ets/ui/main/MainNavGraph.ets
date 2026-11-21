import {
  BookInfoParam,
  BookKnowledgeParam,
  BookManageParam,
  CastPageParam,
  ReadAloudParam,
  SearchParam,
  TocParam,
  BookSourceEditParam,
  ROUTE_ABOUT,
  ROUTE_AI_CHAT,
  ROUTE_ALL_BOOKMARK,
  ROUTE_BOOK_CACHE_MANAGE,
  ROUTE_BOOK_INFO,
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
  ROUTE_CAST_REGEX,
  ROUTE_CAST_ROLES,
  ROUTE_CAST_VOICES,
  ROUTE_CLOUD_TTS,
  ROUTE_READ_ALOUD,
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
  ROUTE_SHELF_SEARCH,
  ROUTE_SOURCE_LOGIN,
  ROUTE_TXT_TOC_RULE,
  ROUTE_WEB_VIEW,
  ReadBookParam
} from './MainNavKey';
import { MainNavigator } from './MainNavigator';
import { UnimplementedRouteScreen } from './UnimplementedRouteScreen';
import { WidgetGalleryScreen } from '../widget/WidgetGalleryScreen';
import { CmpPilotScreen } from '../debug/CmpPilotScreen';
import { BookInfoDetailHost } from '../book/info/BookInfoRouteScreen';
import { BookTocRouteScreen } from '../book/toc/BookTocRouteScreen';
import { ReadAloudRouteScreen } from '../book/readaloud/ReadAloudRouteScreen';
import { ReadRecordRouteScreen } from '../book/readRecord/ReadRecordRouteScreen';
import { MangaReaderRouteScreen } from '../book/manga/MangaReaderRouteScreen';
import { BookshelfManageRouteScreen } from '../book/manage/BookshelfManageRouteScreen';
import { BookKnowledgeRouteScreen } from '../book/knowledge/BookKnowledgeRouteScreen';
import { CastRoleListScreen } from '../book/readaloud/cast/CastRoleListScreen';
import { CastVoicePoolScreen } from '../book/readaloud/cast/CastVoicePoolScreen';
import { RegexCastRuleScreen } from '../book/readaloud/cast/RegexCastRuleScreen';
import { CastEffectBgmScreen } from '../book/readaloud/cast/CastEffectBgmScreen';
import { CloudTtsEngineScreen } from '../book/readaloud/cloudtts/CloudTtsEngineScreen';
import { BookSourceEditRouteScreen } from './routes/BookSourceEditRouteScreen';
import { BookSourceManageRouteScreen } from './routes/BookSourceManageRouteScreen';
import { BackupRouteScreen } from './routes/BackupRouteScreen';
import { ReadBookRouteScreen } from './routes/ReadBookRouteScreen';
import { ReplaceRulesRouteScreen } from './routes/ReplaceRulesRouteScreen';
import { SearchRouteScreen } from './routes/SearchRouteScreen';
import { ShelfSearchRouteScreen } from './routes/ShelfSearchRouteScreen';
import { TxtTocRuleRouteScreen } from './routes/TxtTocRuleRouteScreen';
import { SettingsRouteScreen } from './routes/SettingsRouteScreen';
import { Book } from '../../data/entities/Book';
import { AppModule } from '../../di/AppModule';
import { Logger } from '../../utils/AppLog';

/**
 * 主界面导航图。上游：ui/main/MainNavGraph.kt 的 entryProvider { entry<MainRouteXxx> { ... } }
 *
 * 上游按类型注册 90+ 个 entry；ArkTS 侧按路由名分派，落地情况：
 *   已实现（本波次）：书源管理 / 书源编辑 / 搜书 / 书架内搜索 / 替换净化 / TXT 目录规则 /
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
        SearchRouteScreen({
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
      } else if (this.routeName === ROUTE_SHELF_SEARCH) {
        ShelfSearchRouteScreen({
          onBack: () => {
            this.back();
          },
          onOpenBook: (book: Book) => {
            this.openBookInfo(book);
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
      } else if (this.routeName === ROUTE_CAST_EFFECTS) {
        CastEffectBgmScreen({
          bookUrl: this.castPageParam().bookUrl,
          chapterIndex: this.castPageParam().chapterIndex,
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
        ReadBookRouteScreen({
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
      return 'ui/config/（设置二级页）';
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
      return 'ui/replace/ReplaceEditActivity';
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
