import { common } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import deviceInfo from '@ohos.deviceInfo';
import { HdsTabs, HdsTabsFloatingStyle } from '@kit.UIDesignKit';
import { MainDestination } from './MainDestination';
import { MainEffect, MainEffectKind, HandlePreferenceClickIntent } from './MainContract';
import { MainNavigator } from './MainNavigator';
import { AppToast } from '../common';
import {
  BookManageParam,
  BookSourceManageParam,
  MangaReaderParam,
  ReadAloudParam,
  ReadBookParam,
  SearchParam,
  ROUTE_ABOUT,
  ROUTE_AI_CHAT,
  ROUTE_FILE_MANAGE,
  ROUTE_ALL_BOOKMARK,
  ROUTE_DEBUG_WIDGET_GALLERY,
  ROUTE_BOOK_CACHE_MANAGE,
  ROUTE_BOOK_INFO,
  ROUTE_BOOK_MANAGE,
  ROUTE_BOOK_SOURCE_MANAGE,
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
  ROUTE_TXT_TOC_RULE
} from './MainNavKey';
import { ImportBookParam, RemoteBookParam, ROUTE_IMPORT_LOCAL, ROUTE_IMPORT_REMOTE } from './MainNavKey';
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
import { HosColors } from '../theme/HosTokens';
import { ShellMenuController } from '../shell/ShellMenuController';

@Component
export struct MainShell {
  @State destinations: MainDestination[] = [];
  @State currentIndex: number = 0;
  @State showBottomView: boolean = true;
  @State labelVisibilityMode: string = 'auto';
  /** 悬浮胶囊样式参数（P3：仅 API>=23 桶挂载，见 build 注释） */
  private floatingStyle: HdsTabsFloatingStyle = { barSideMargin: 12, barBottomMargin: 12 };
  private viewModel: MainViewModel = new MainViewModel();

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

  /** 把当前页签标题与菜单键广播给 HdsNavigation.titleBar（pages/Index.ets 构建） */
  private publishShellState(): void {
    const current: MainDestination = this.destinations[this.currentIndex] ?? this.destinations[0];
    AppStorage.setOrCreate<string>('shellTabTitle', current === undefined ? '书架' : current.label);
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
    this.currentIndex = index;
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
    if (event.kind === PrefClickKind.OPEN_BOOK_SOURCE_MANAGE) {
      MainNavigator.navigateToRoute(ROUTE_BOOK_SOURCE_MANAGE, new BookSourceManageParam());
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
    if (event.kind === PrefClickKind.OPEN_ALL_BOOKMARK) {
      MainNavigator.navigateToRoute(ROUTE_ALL_BOOKMARK, new Object());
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

  private openBookInfo(book: Book): void {
    MainNavigator.navigateToRoute(ROUTE_BOOK_INFO, RouteParams.bookInfo(book));
  }

  private openBookInfoByUrl(bookUrl: string): void {
    AppModule.books.getBook(bookUrl).then((book: Book | null) => {
      if (book !== null) {
        this.openBookInfo(book);
      }
    });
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
    if ((bookType & BookType.image) !== 0 && (bookType & BookType.local) === 0) {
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
      BookshelfScreen({
        onOpenBook: (bookUrl: string, bookType: number) => {
          this.openShelfBook(bookUrl, bookType);
        },
        onOpenInfo: (bookUrl: string) => {
          this.openBookInfoByUrl(bookUrl);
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
        onOpenSourceManage: () => {
          MainNavigator.navigateToRoute(ROUTE_BOOK_SOURCE_MANAGE, new BookSourceManageParam());
        },
        onOpenWebServiceTab: () => {
          this.switchToRoute('my');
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
        this.destinationContent(dest)
      }
      .tabBar({
        icon: this.tabIcon(dest.route),
        text: this.labelVisibilityMode === 'unlabeled' ? undefined : dest.label
      })
    }, (dest: MainDestination) => dest.route)
  }

  /**
   * 4 页签壳（#183 IA-1）：书架/发现/订阅/我的。
   * 悬浮胶囊（P3）：API>=23 桶挂 barFloatingStyle+barOverlap；否则普通底栏。
   * #199 定因（2026-12-13 模拟器 uitest 实测）：胶囊 TabBar 命中区为
   * Transparent（自身+子节点响应、不阻塞兄弟），胶囊矩形内点击=页签与页面元素
   * 双命中；#192 的 12vp 垫层只盖下沿带，非真实穿透面。
   */
  build() {
    if (this.floatingBarSupported() && this.showBottomView) {
      // #199 定因（2026-12-13 模拟器 127.0.0.1:5555 uitest dumpLayout 实测）：悬浮
      // 胶囊 TabBar[66,2496][1214,2692] hitTestBehavior=Transparent（不阻塞兄弟），
      // 点『订阅』页签(783,2597)双命中：页签切页成功 + TabContent 内『替换净化』项
      // [98,2391][1182,2615] 同时触发打开替换净化页。#192 的 12vp Block 垫层
      // [0,2692][1280,2734] 只盖胶囊下沿带，不覆盖胶囊矩形，修的不是真实穿透面；
      // SDK @hms.hds.hdsBaseComponent.d.ets(:5008-5425) 无 hitTest 相关 API 可关。
      Stack({ alignContent: Alignment.Bottom }) {
        HdsTabs({ barPosition: BarPosition.End, index: this.currentIndex }) {
          this.tabContents()
        }
        .barMode(BarMode.Fixed)
        .barHeight('auto')
        .barBackgroundColor(HosColors.surface)
        .scrollable(true)
        .animationDuration(200)
        .onChange((index: number) => {
          this.currentIndex = index;
          this.publishShellState();
        })
        .barOverlap(true)
        .barFloatingStyle(this.floatingStyle)
        .width('100%')
        .height('100%')
        Column()
          .width('100%')
          .height(12) // 与 floatingStyle.barBottomMargin 同值（悬浮形态官方示例边距）
          .hitTestBehavior(HitTestMode.Block)
          .onClick(() => {})
      }
      .width('100%')
      .layoutWeight(1)
    } else {
      HdsTabs({ barPosition: BarPosition.End, index: this.currentIndex }) {
        this.tabContents()
      }
      .barMode(BarMode.Fixed)
      .barHeight(this.showBottomView ? 'auto' : 0)
      .barBackgroundColor(HosColors.surface)
      .scrollable(true)
      .animationDuration(200)
      .onChange((index: number) => {
        this.currentIndex = index;
        this.publishShellState();
      })
      .width('100%')
      .layoutWeight(1)
    }
  }
}
