import { common } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import deviceInfo from '@ohos.deviceInfo';
import { HdsTabs } from '@kit.UIDesignKit';
import { SymbolGlyphModifier } from '@kit.ArkUI';
import { FloatingBarHitShield } from './FloatingBarHitShield';
import { FloatingTabBar } from './FloatingTabBar';
import { MainDestination } from './MainDestination';
import { MainEffect, MainEffectKind, HandlePreferenceClickIntent } from './MainContract';
import { MainNavigator } from './MainNavigator';
import { AppToast, BookSheet, BookSheetTab } from '../common';
import { BookInfoBookUi, BookInfoIntent, BookInfoIntentKind, BookInfoMenuAction } from '../book/info/BookInfoContract';
import { BookInfoActionHost, BookInfoActionSinks } from '../book/info/BookInfoActionHost';
import { BookInfoPanels } from '../book/info/BookInfoPanels';
import { shareBookInfo } from '../book/info/BookInfoShare';
import { detailMenuIntentOf } from '../book/info/detail/DetailOverlays';
import { SearchBook } from '../../service/source/schedule/SourceScheduler';
import {
  BookManageParam,
  MangaReaderParam,
  ReadAloudParam,
  ReadBookParam,
  SearchParam,
  ROUTE_ABOUT,
  ROUTE_AI_CHAT,
  ROUTE_FILE_MANAGE,
  ROUTE_DEBUG_WIDGET_GALLERY,
  ROUTE_BOOK_CACHE_MANAGE,
  ROUTE_BOOK_INFO,
  ROUTE_BOOK_MANAGE,
  ROUTE_DICT_RULE,
  ROUTE_HIGHLIGHT_TAG_RULE,
  ROUTE_READ_ALOUD,
  ROUTE_AUDIO_PLAY,
  AudioPlayParam,
  ROUTE_READ_BOOK,
  ROUTE_READ_MANGA,
  ROUTE_READ_VIDEO,
  VideoPlayerParam,
  ROUTE_READ_RECORD,
  ROUTE_REPLACE_RULES,
  ROUTE_SEARCH,
  ROUTE_SETTINGS,
  ROUTE_SETTINGS_BACKUP,
  ROUTE_TXT_TOC_RULE,
  ROUTE_BOOK_INFO_EDIT,
  ROUTE_SOURCE_LOGIN,
  ROUTE_BOOK_KNOWLEDGE,
  ROUTE_EXPLORE_SHOW,
  BookInfoParam,
  BookInfoEditParam,
  SourceLoginParam,
  BookKnowledgeParam,
  ExploreShowParam
} from './MainNavKey';
import { ImportBookParam, RemoteBookParam, ROUTE_IMPORT_LOCAL, ROUTE_IMPORT_REMOTE } from './MainNavKey';
import { TxtTocRuleParam } from './MainNavKey';
import { CacheBook } from '../../model/CacheBook';
import { MainViewModel } from './MainViewModel';
import { AppModule } from '../../di/AppModule';
import { BookshelfScreen } from './bookshelf/BookshelfScreen';
import { FindScreen } from './explore/FindScreen';
import { MyScreen } from './my/MyScreen';
import { PrefClickEvent, PrefClickKind } from './my/MyViewModel';
import { SubscribeScreen } from './rss/SubscribeScreen';
import { RouteParams } from './routes/RouteParams';
import { Book } from '../../data/entities/Book';
import { BookType } from '../../constant/BookType';
import { HosColors, HosSizes } from '../theme/HosTokens';
import { ShellMenuController } from '../shell/ShellMenuController';

@Component
export struct MainShell {
  @State destinations: MainDestination[] = [];
  @State currentIndex: number = 0;
  @State showBottomView: boolean = true;
  @State labelVisibilityMode: string = 'auto';
  private viewModel: MainViewModel = new MainViewModel();
  /**
   * route 分域标题快照（#304 竞态修法）：页内写点只发生在该页签激活期间，切出时快照
   * AppStorage 现值到该 route 名下、重入时重播。key = MainDestination.route。
   */
  private lastTitleByRoute: Record<string, string> = {};

  /**
   * 悬浮胶囊底栏可用性（P3 口径，#183 规格 v2 §1）：barFloatingStyle/barOverlap 的
   * HdsTabs 浮动形态 @since 6.1.0(23)；API<23 桶回退普通底栏（known-deviations C 类：
   * 设备能力限制，替身=普通底栏，失效范围=无胶囊视觉）。
   */
  private floatingBarSupported(): boolean {
    try {
      return deviceInfo.sdkApiVersion >= 23;
    } catch (err) {
      return false;
    }
  }

  aboutToAppear(): void {
    const state = this.viewModel.snapshot();
    this.destinations = state.destinations;
    this.currentIndex = this.viewModel.initialPageIndex();
    this.showBottomView = state.showBottomView;
    this.labelVisibilityMode = state.labelVisibilityMode;
    this.publishShellState();
  }

  /**
   * 把当前页签标题与菜单键广播给 HdsNavigation.titleBar（pages/Index.ets 构建）。
   * 标题按 route 分域重播（#304）：shellTabTitle 单键双写者——页签屏在 aboutToAppear 写
   * 页内标题（TabContent 首建一次、重现不重跑），壳层切换时写页签 label；若重入仍无条件
   * 写 label，会覆盖页内分组名标题（失同步场景）。故重播 lastTitleByRoute 快照，
   * 无快照才落 label。
   */
  private publishShellState(): void {
    const current: MainDestination = this.destinations[this.currentIndex] ?? this.destinations[0];
    const replayed: string | undefined = current === undefined ? undefined : this.lastTitleByRoute[current.route];
    AppStorage.setOrCreate<string>('shellTabTitle', replayed ?? (current === undefined ? '书架' : current.label));
    let menuKeys: string[] = [];
    if (current !== undefined) {
      if (current.route === 'bookshelf') {
        menuKeys = ShellMenuController.BOOKSHELF_BAR_KEYS;
      } else if (current.route === 'explore') {
        menuKeys = ShellMenuController.FIND_MENU_KEYS;
      } else if (current.route === 'rss') {
        menuKeys = ShellMenuController.SUBSCRIBE_MENU_KEYS;
      } else if (current.route === 'my') {
        // 设置唯一入口=我的页右上齿轮（#183 IA-2 动作型顶栏）
        menuKeys = ['shell_my_settings'];
      }
    }
    AppStorage.setOrCreate<string[]>('shellMenuKeys', menuKeys);
  }

  private handleMainDestinationClick(index: number): void {
    if (this.currentIndex === index) {
      return;
    }
    this.handleTabSwitch(index);
  }

  /**
   * 页签切换统一入口（#304）：切出页签先快照其最后一次广播的标题（AppStorage 现值 =
   * 该页签激活期间页内/壳层共同形成的语义），再更新 index 并广播。两个底栏分支
   * （FloatingTabBar.onIndexChange / 回落 HdsTabs.onChange）都经这里，重播口径一致。
   */
  private handleTabSwitch(index: number): void {
    const prev: MainDestination = this.destinations[this.currentIndex];
    if (prev !== undefined) {
      this.lastTitleByRoute[prev.route] = AppStorage.get<string>('shellTabTitle') ?? prev.label;
    }
    this.currentIndex = index;
    this.publishShellState();
  }

  private switchToRoute(route: string): void {
    for (let i: number = 0; i < this.destinations.length; i++) {
      if (this.destinations[i].route === route) {
        this.currentIndex = i;
        return;
      }
    }
  }

  private handlePrefClick(event: PrefClickEvent): void {
    if (event.kind === PrefClickKind.OPEN_BOOK_CACHE_MANAGE) {
      MainNavigator.navigateToRoute(ROUTE_BOOK_CACHE_MANAGE, new Object());
      return;
    }
    if (event.kind === PrefClickKind.OPEN_REPLACE_RULES) {
      MainNavigator.navigateToRoute(ROUTE_REPLACE_RULES, new Object());
      return;
    }
    if (event.kind === PrefClickKind.OPEN_READ_RECORD) {
      MainNavigator.navigateToRoute(ROUTE_READ_RECORD, new Object());
      return;
    }
    if (event.kind === PrefClickKind.OPEN_DICT_RULE) {
      MainNavigator.navigateToRoute(ROUTE_DICT_RULE, new Object());
      return;
    }
    if (event.kind === PrefClickKind.OPEN_TXT_TOC_RULE) {
      MainNavigator.navigateToRoute(ROUTE_TXT_TOC_RULE, new Object());
      return;
    }
    if (event.kind === PrefClickKind.OPEN_DEBUG_WIDGET_GALLERY) {
      MainNavigator.navigateToRoute(ROUTE_DEBUG_WIDGET_GALLERY, new Object());
      return;
    }
    const effect: MainEffect = this.viewModel.onIntent(new HandlePreferenceClickIntent(event));
    this.executeEffect(effect);
  }

  private executeEffect(effect: MainEffect): void {
    if (effect.kind === MainEffectKind.OPEN_URL) {
      this.openUrl(effect.url);
    } else if (effect.kind === MainEffectKind.COPY_URL) {
      this.copyUrl(effect.url);
    } else if (effect.kind === MainEffectKind.EXIT_APP) {
      this.exitApp();
    } else if (effect.kind === MainEffectKind.NAVIGATE_TO_READ_RECORD) {
      MainNavigator.navigateToRoute(ROUTE_READ_RECORD, new Object());
    } else if (effect.kind === MainEffectKind.NAVIGATE_TO_HIGHLIGHT_TAG_RULE) {
      MainNavigator.navigateToRoute(ROUTE_HIGHLIGHT_TAG_RULE, new Object());
    } else if (effect.kind === MainEffectKind.NAVIGATE_TO_ABOUT) {
      MainNavigator.navigateToRoute(ROUTE_ABOUT, new Object());
    } else if (effect.kind === MainEffectKind.START_ACTIVITY) {
      if (effect.destinationTag === 'FileManageActivity') {
        MainNavigator.navigateToRoute(ROUTE_FILE_MANAGE, new Object());
      }
    }
  }

  private async openUrl(url: string): Promise<void> {
    const host = this.getUIContext().getHostContext();
    if (host === undefined) {
      return;
    }
    try {
      await (host as common.UIAbilityContext).openLink(url);
    } catch (err) {
      AppToast.show('没有找到可用的浏览器');
    }
  }

  private async copyUrl(url: string): Promise<void> {
    try {
      const data: pasteboard.PasteData =
        pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, url);
      await pasteboard.getSystemPasteboard().setData(data);
      AppToast.show('已拷贝 URL');
    } catch (err) {
      AppToast.show('拷贝失败');
    }
  }

  private exitApp(): void {
    const host = this.getUIContext().getHostContext();
    if (host === undefined) {
      return;
    }
    (host as common.UIAbilityContext).terminateSelf();
  }

  /** 书架信息面板的宿主状态（BookSheet 第二宿主；一份实现两宿主，禁第二份面板实现） */
  @State shelfInfoBook: Book | null = null;
  @State shelfInfoVisible: boolean = false;
  @State shelfInfoTab: number = BookSheetTab.INFO;
  /** 详情动作宿主（issue #337）：面板内换源/分组/编辑信息/分享/更多真接线；实现单源见 ui/book/info */
  private infoHost: BookInfoActionHost = new BookInfoActionHost();
  @State infoVersion: number = 0;

  /**
   * 书架卡片信息钮 → 就地 bindSheet 拉起共享 BookSheet（默认落「书籍信息」标签），不入导航栈。
   * 替换即删除：旧整页 push（openBookInfo / openBookInfoByUrl）随本批删除；独立详情整页仍存在，
   * 只作为面板底部「整页」升格入口的目的地。
   */
  private openShelfBookInfo(bookUrl: string): void {
    AppModule.books.getBook(bookUrl).then((book: Book | null) => {
      if (book === null) {
        return;
      }
      this.shelfInfoBook = book;
      this.shelfInfoTab = BookSheetTab.INFO;
      this.shelfInfoVisible = true;
      // 信息面板的「更多」菜单条件位与动作需要 VM 快照：进面板即装载（幂等）
      this.ensureInfoHostThen((): void => {
      });
    });
  }

  /** 书架 <- 书目投影（Book → BookInfoBookUi 契约模型，与详情整页同一模型） */
  private shelfInfoUi(): BookInfoBookUi {
    const info: BookInfoBookUi = new BookInfoBookUi();
    const book: Book | null = this.shelfInfoBook;
    if (book === null) {
      return info;
    }
    info.bookUrl = book.bookUrl;
    info.name = book.name;
    info.author = book.author;
    info.origin = book.origin;
    info.originName = book.originName;
    info.coverPath = book.coverPath.length > 0 ? book.coverPath : null;
    info.group = book.group;
    info.isLocal = book.origin === BookType.localTag;
    info.type = book.type;
    info.totalChapterNum = book.totalChapterNum;
    info.durChapterTitle = book.durChapterTitle;
    info.remark = book.remark;
    info.intro = book.intro;
    info.customTag = book.customTag ?? '';
    return info;
  }

  private shelfInfoChapterCount(): number {
    const book: Book | null = this.shelfInfoBook;
    return book === null ? 0 : book.totalChapterNum;
  }

  /** 书架宿主「整页」升格入口的目的地（issue #337 后本宿主只剩这一个用途） */
  private openShelfInfoFullPage(): void {
    const book: Book | null = this.shelfInfoBook;
    if (book === null) {
      return;
    }
    this.shelfInfoVisible = false;
    MainNavigator.navigateToRoute(ROUTE_BOOK_INFO, RouteParams.bookInfo(book));
  }

  /**
   * 详情副作用落地（书架宿主）：能就地服务的就地服务，需要别的屏的走既有路由。
   * 「有哪些副作用」的单源在 ui/book/info/BookInfoActionHost.runEffects。
   */
  private infoSinks(): BookInfoActionSinks {
    const sinks: BookInfoActionSinks = new BookInfoActionSinks();
    sinks.showMessage = (message: string): void => {
      AppToast.show(message);
    };
    sinks.openReader = (bookUrl: string, inBookshelf: boolean, chapterChanged: boolean): void => {
      this.shelfInfoVisible = false;
      const book: Book | null = this.shelfInfoBook;
      if (book !== null && book.bookUrl === bookUrl) {
        this.openShelfBook(bookUrl, book.type);
        return;
      }
      AppModule.books.getBook(bookUrl).then((loaded: Book | null): void => {
        this.openShelfBook(bookUrl, loaded === null ? 0 : loaded.type);
      }).catch((): void => {
        this.openShelfBook(bookUrl, 0);
      });
    };
    sinks.openToc = (): void => {
      // 书架宿主无阅读上下文：目录标签允许空态（登记 ui/book/info/PORTING.md）
      this.shelfInfoTab = BookSheetTab.TOC;
      this.shelfInfoVisible = true;
    };
    sinks.openBookInfoEdit = (bookUrl: string): void => {
      const param: BookInfoEditParam = new BookInfoEditParam();
      param.bookUrl = bookUrl;
      MainNavigator.navigateToRoute(ROUTE_BOOK_INFO_EDIT, param);
    };
    sinks.openSourceLogin = (sourceUrl: string): void => {
      const param: SourceLoginParam = new SourceLoginParam();
      param.sourceUrl = sourceUrl;
      MainNavigator.navigateToRoute(ROUTE_SOURCE_LOGIN, param);
    };
    sinks.openSearch = (keyword: string): void => {
      const param: SearchParam = new SearchParam();
      param.key = keyword;
      MainNavigator.navigateToRoute(ROUTE_SEARCH, param);
    };
    sinks.openKnowledge = (bookUrl: string): void => {
      const param: BookKnowledgeParam = new BookKnowledgeParam();
      param.bookUrl = bookUrl;
      MainNavigator.navigateToRoute(ROUTE_BOOK_KNOWLEDGE, param);
    };
    sinks.openBookInfo = (name: string, author: string, origin: string, coverPath: string): void => {
      const param: BookInfoParam = new BookInfoParam();
      param.name = name;
      param.author = author;
      param.origin = origin;
      param.coverPath = coverPath;
      MainNavigator.navigateToRoute(ROUTE_BOOK_INFO, param);
    };
    sinks.openExploreShow = (sourceUrl: string): void => {
      const param: ExploreShowParam = new ExploreShowParam();
      param.bookSourceUrl = sourceUrl;
      MainNavigator.navigateToRoute(ROUTE_EXPLORE_SHOW, param);
    };
    sinks.shelfChanged = (): void => {
      MainNavigator.requestShelfRefresh();
    };
    sinks.finish = (): void => {
      this.shelfInfoVisible = false;
    };
    return sinks;
  }

  /** 装载详情 VM（幂等）后执行动作（书目为 null 时直接跳过） */
  private ensureInfoHostThen(action: () => void): void {
    const book: Book | null = this.shelfInfoBook;
    if (book === null) {
      return;
    }
    this.infoHost.load(book.bookUrl, book.name, book.author, book.origin, book.coverPath)
      .then((): void => {
        this.infoVersion = this.infoHost.version;
        action();
      })
      .catch((err: Error): void => {
        AppToast.show('装载书籍详情失败：' + err.message);
      });
  }

  /** 面板动作统一入口：先收书籍底栏再分派意图（层级两层制，不做 sheet 叠 sheet） */
  private runInfoIntent(intent: BookInfoIntent): void {
    this.shelfInfoVisible = false;
    this.ensureInfoHostThen((): void => {
      this.infoHost.dispatch(intent, this.infoSinks());
      this.infoVersion = this.infoHost.version;
    });
  }

  /** 「更多」菜单分派：键 -> 动作 = detail/DetailOverlays 单源映射 */
  private runInfoMenuKey(key: string): void {
    this.runInfoIntent(detailMenuIntentOf(key));
  }

  private readShelfInfoBook(): void {
    const book: Book | null = this.shelfInfoBook;
    if (book === null) {
      return;
    }
    this.shelfInfoVisible = false;
    this.openShelfBook(book.bookUrl, book.type);
  }

  /** 书架宿主的共享 BookSheet 内容体（与阅读页宿主同一组件；本宿主不供目录/书签/笔记数据） */
  @Builder
  shelfInfoSheet() {
    Column() {
      BookSheet({
        tab: this.shelfInfoTab,
        onTabChange: (tab: number): void => {
          this.shelfInfoTab = tab;
        },
        bookInfo: this.shelfInfoUi(),
        chapterCount: this.shelfInfoChapterCount(),
        inBookshelf: true,
        // 「更多」菜单条件位从 VM 快照取（与详情页同源）
        bookSourceUi: this.infoHost.snapshot().bookSourceUi,
        deleteAlertEnabled: this.infoHost.snapshot().deleteAlertEnabled,
        bookPrivate: this.infoHost.snapshot().bookPrivate,
        onInfoRead: (): void => {
          this.readShelfInfoBook();
        },
        onInfoToc: (): void => {
          this.shelfInfoTab = BookSheetTab.TOC;
        },
        onInfoChangeSource: (): void => {
          // 真接线：换源面板（DetailSourceSheet，单源）
          this.runInfoIntent(BookInfoIntent.of(BookInfoIntentKind.CHANGE_SOURCE_CLICK));
        },
        onInfoGroup: (): void => {
          // 真接线：分组面板（DetailGroupSheet）确认落库由 VM SELECT_GROUP 负责
          this.runInfoIntent(BookInfoIntent.of(BookInfoIntentKind.SELECT_GROUP));
        },
        onInfoEditInfo: (): void => {
          // 真接线：编辑信息 -> VM EDIT 副作用 -> ROUTE_BOOK_INFO_EDIT
          this.runInfoIntent(BookInfoIntent.menu(BookInfoMenuAction.EDIT));
        },
        onInfoShare: (): void => {
          // 真接线：系统分享（与详情页动作行同一实现）
          this.shelfInfoVisible = false;
          shareBookInfo(this.getUIContext(), this.shelfInfoUi());
        },
        onInfoMenuAction: (key: string): void => {
          // 「更多」键 -> 动作 = detail/DetailOverlays 单源映射
          this.runInfoMenuKey(key);
        },
        onOpenFullDetail: (): void => {
          this.openShelfInfoFullPage();
        },
        onCacheAll: (): void => {
          // #446 M2 一键缓存：收底栏后整本入队（0 → total-1；本地书不缓存同 toggleBookDownload 判据，空区间 CacheBook.start 自守卫）
          this.shelfInfoVisible = false;
          const book: Book | null = this.shelfInfoBook;
          if (book !== null && !Book.isLocal(book)) {
            CacheBook.start(book, 0, book.totalChapterNum - 1);
          }
        },
        onTxtTocRule: (): void => {
          // #446 M6 TXT 目录规则：收底栏后进规则管理页（并族出口）
          this.shelfInfoVisible = false;
          MainNavigator.navigateToRoute(ROUTE_TXT_TOC_RULE, new TxtTocRuleParam());
        }
      })
    }
    .width('100%')
    .height('100%')
  }

  private async openAudioPlay(bookUrl: string, param: AudioPlayParam): Promise<void> {
    try {
      const book: Book | null = await AppModule.books.getBook(bookUrl);
      if (book !== null) {
        AppModule.audioPlayBookLookup.setBook(book);
      }
    } catch (error) {
      // 取书失败不阻塞进屏：屏内 INIT 会再次尝试
    }
    MainNavigator.navigateToRoute(ROUTE_AUDIO_PLAY, param);
  }

  private openShelfBook(bookUrl: string, bookType: number): void {
    if ((bookType & BookType.video) !== 0) {
      const videoParam: VideoPlayerParam = new VideoPlayerParam();
      videoParam.bookUrl = bookUrl;
      MainNavigator.navigateToRoute(ROUTE_READ_VIDEO, videoParam);
      return;
    }
    // C 类偏差（issue #270）：上游 MainNavGraph.kt:572 是 !book.isLocal && book.isImage && showMangaUi
    // 才进漫画阅读器；本端 CBZ 导入即置 local|image|archive（LocalBook.ets:325），漫画数据链已就绪，
    // 去掉 !local 门让本地漫画同进 ROUTE_READ_MANGA。登记 docs/known-deviations.md 产品树。
    if ((bookType & BookType.image) !== 0) {
      const mangaParam: MangaReaderParam = new MangaReaderParam();
      mangaParam.bookUrl = bookUrl;
      MainNavigator.navigateToRoute(ROUTE_READ_MANGA, mangaParam);
      return;
    }
    if ((bookType & BookType.audio) !== 0) {
      const audioParam: AudioPlayParam = new AudioPlayParam();
      audioParam.bookUrl = bookUrl;
      this.openAudioPlay(bookUrl, audioParam);
      return;
    }
    const readParam: ReadBookParam = new ReadBookParam();
    readParam.bookUrl = bookUrl;
    MainNavigator.navigateToRoute(ROUTE_READ_BOOK, readParam);
  }

  private tabIcon(route: string): Resource {
    if (route === 'bookshelf') {
      return $r('sys.symbol.bookshelf');
    }
    if (route === 'explore') {
      return $r('sys.symbol.discover');
    }
    if (route === 'rss') {
      return $r('sys.symbol.dot_radiowaves_left_and_right');
    }
    if (route === 'my') {
      return $r('sys.symbol.person');
    }
    // 'home' 页签已删（#183）：兜底不再给 home 图标
    return $r('sys.symbol.bookshelf');
  }

  @Builder
  destinationContent(dest: MainDestination) {
    if (dest.route === 'bookshelf') {
      Column() {
        BookshelfScreen({
        onOpenBook: (bookUrl: string, bookType: number) => {
          this.openShelfBook(bookUrl, bookType);
        },
        onOpenInfo: (bookUrl: string) => {
          this.openShelfBookInfo(bookUrl);
        },
        onOpenShelfSearch: () => {
          // ROUTE_SHELF_SEARCH 已删（#183）：书架搜索并入全局搜索（规格 v2 删除清单）
          MainNavigator.navigateToRoute(ROUTE_SEARCH, new SearchParam());
        },
        onOpenGlobalSearch: () => {
          MainNavigator.navigateToRoute(ROUTE_SEARCH, new SearchParam());
        },
        onOpenBookshelfManage: (groupId: number) => {
          const param: BookManageParam = new BookManageParam();
          param.groupId = groupId;
          MainNavigator.navigateToRoute(ROUTE_BOOK_MANAGE, param);
        },
        onOpenBackup: () => {
          MainNavigator.navigateToRoute(ROUTE_SETTINGS_BACKUP, new Object());
        },
        onOpenReplaceRules: () => {
          MainNavigator.navigateToRoute(ROUTE_REPLACE_RULES, new Object());
        },
        onOpenImportBooks: () => {
          MainNavigator.navigateToRoute(ROUTE_IMPORT_LOCAL, new ImportBookParam());
        },
        onOpenImportRemoteBooks: () => {
          MainNavigator.navigateToRoute(ROUTE_IMPORT_REMOTE, new RemoteBookParam());
        },
        onOpenTxtTocRule: () => {
          MainNavigator.navigateToRoute(ROUTE_TXT_TOC_RULE, new Object());
        },
        onOpenSourceSearch: () => {
          MainNavigator.navigateToRoute(ROUTE_SEARCH, new Object());
        },
        onOpenWebServiceTab: () => {
          this.switchToRoute('my');
        }
        })

        // issue #337：面板内详情动作的真落地层（一份实现两宿主共用；书架宿主不供目录/书签/笔记数据）
        BookInfoPanels({
          vm: this.infoHost.vm,
          version: this.infoVersion,
          onIntent: (intent: BookInfoIntent): void => {
            this.infoHost.dispatch(intent, this.infoSinks());
            this.infoVersion = this.infoHost.version;
          },
          onSearchInSource: (sourceUrl: string, keyword: string): Promise<SearchBook[]> => {
            return this.infoHost.searchInSource(sourceUrl, keyword);
          }
        })
      }
      .width('100%')
      .height('100%')
      .bindSheet(this.shelfInfoVisible, this.shelfInfoSheet(), {
        height: SheetSize.LARGE,
        dragBar: true,
        showClose: false,
        backgroundColor: HosColors.surface,
        onDisappear: (): void => {
          this.shelfInfoVisible = false;
        }
      })
    } else if (dest.route === 'explore') {
      // 发现页签的搜索框是规格冻结的「即输即滤书源」（规格 v2 §2.2 P1：不跳路由不联网），
      // 不是旧搜索入口；全局搜索统一走 ROUTE_SEARCH（MainShell.onOpenGlobalSearch 等既有入口）
      FindScreen()
    } else if (dest.route === 'rss') {
      SubscribeScreen()
    } else if (dest.route === 'my') {
      MyScreen({
        onOpenSettings: () => {
          MainNavigator.navigateToRoute(ROUTE_SETTINGS, new Object());
        },
        onOpenSettingsSection: (route: string) => {
          // 四分组子页直达（#183 IA-7）：route 为 MainNavKey 的 settings 族常量
          MainNavigator.navigateToRoute(route, new Object());
        },
        onOpenBook: (bookUrl: string) => {
          // 继续读大卡 → 复用书架分派（video/manga/audio/text，规格 §2.4）
          AppModule.books.getBook(bookUrl).then((book: Book | null) => {
            if (book !== null) {
              this.openShelfBook(bookUrl, book.type);
            }
          });
        },
        onNavigateToChat: () => {
          MainNavigator.navigateToRoute(ROUTE_AI_CHAT, new Object());
        },
        onNavigate: (event: PrefClickEvent) => {
          this.handlePrefClick(event);
        }
      })
    }
  }

  @Builder
  tabContents() {
    ForEach(this.destinations, (dest: MainDestination, index: number) => {
      TabContent() {
        // #183 round-5（2026-12-13）：带内透明拦截遮罩（用户授权「在下方叠一层透明的拦截
        // 遮罩」）。#234 的 HitTestMode.Default 只挡胶囊自身，胶囊两侧与带内点按仍落到
        // TabContent；遮罩挂在各 TabContent 内容流末尾（同栈低层），命中顺序天然 bar 优先，
        // 只吞带内点按、透明不挡视觉、不吃滚动（组件头注释 ①–④ 约束）。round-2/3 的
        // Stack+FloatingBarInset 垫层路线不回归（那套会抬高内容，本遮罩内容流原位不变）。
        Column() {
          Stack() {
            this.destinationContent(dest)
          }
          .width('100%')
          .layoutWeight(1)
          FloatingBarHitShield()
        }
        .width('100%')
        .height('100%')
      }
      // 官方 BottomTabBar 形态（UI 设计指令 1，2026-12-13）：页签元素=上图+文字组合
      // （BottomTabBarStyle 默认布局）。#183 复测 round-2 实测（dumpLayout）：原
      // TabBarOptions 对象式写法页签只剩 Text——sys.symbol 资源不是 Image 可渲染图源
      // （symbol 须 SymbolGlyphModifier），且 HDS 悬浮样式约束仅支持 BottomTabBarStyle/
      // CustomBuilder；改官方 BottomTabBarStyle + TabBarSymbol（normal=Modifier）。
      .tabBar(new BottomTabBarStyle({
        normal: new SymbolGlyphModifier(this.tabIcon(dest.route))
      }, dest.label))
    }, (dest: MainDestination) => dest.route)
  }

  /**
   * 4 页签壳（#183 IA-1）：书架/发现/订阅/我的。
   * 悬浮胶囊（P3，#183 round-5）：API>=23 桶挂独立模块 FloatingTabBar（官方悬浮形态
   * 三约束 + barFloatingStyle 常态默认对象 + bar 材质默认启用与外观开关解耦）；带内穿透
   * 由 FloatingBarHitShield 内容侧拦截。API<23 桶回退普通底栏：平铺 bar 不与内容重叠、
   * 无带内穿透面，但 tabContents 两分支共用同一 Builder，回落分支同样挂载遮罩（#299
   * 已核事实）——遮罩在回落分支仅按内容流原位占 56vp 高（观感定稿项，未验证登记）。
   */
  build() {
    if (this.floatingBarSupported() && this.showBottomView) {
      FloatingTabBar({
        tabs: (): void => {
          this.tabContents()
        },
        index: this.currentIndex,
        tabCount: this.destinations.length,
        onIndexChange: (index: number): void => {
          this.handleTabSwitch(index);
        },
      })
        .width('100%')
        .layoutWeight(1)
    } else {
      HdsTabs({ barPosition: BarPosition.End, index: this.currentIndex }) {
        this.tabContents()
      }
      .barMode(BarMode.Fixed)
      // issue #291：底部页签 barHeight 必须显式数值——'auto' 会解析为 0（按键穿透+材质不渲染）。
      // 48vp = 官方 HdsTabs barHeight 默认值档位（vertical=false 平铺），出处 ui-design-hdstabs
      // barHeight.md；0 = showBottomView 关时隐藏底栏（结构值，非设计令牌）。
      .barHeight(this.showBottomView ? HosSizes.bottomTabBarFlat : 0)
      // #306 P2：官方默认 barBackgroundColor = Color.Transparent（viking://resources/huawei/
      // references/ui-design-hdstabs.md/HdsTabs_底部页签/属性/barBackgroundColor.md）；此处有意
      // 覆盖为主题 surface 实色背板，偏差登记 docs/known-deviations.md「壳层清理批」节，
      // 观感定稿待设备回归。
      .barBackgroundColor(HosColors.surface)
      .scrollable(true)
      .animationDuration(200)
      .onChange((index: number) => {
        this.handleTabSwitch(index);
      })
      .width('100%')
      .layoutWeight(1)
    }
  }
}
