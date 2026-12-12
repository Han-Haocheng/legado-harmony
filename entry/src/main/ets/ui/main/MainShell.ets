import { common } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { HdsTabs } from '@kit.UIDesignKit';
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
  ROUTE_SHELF_SEARCH,
  ROUTE_TXT_TOC_RULE
} from './MainNavKey';
import { ImportBookParam, RemoteBookParam, ROUTE_IMPORT_LOCAL, ROUTE_IMPORT_REMOTE } from './MainNavKey';
import { MainViewModel } from './MainViewModel';
import { AppModule } from '../../di/AppModule';
import { BookshelfScreen } from './bookshelf/BookshelfScreen';
import { ExploreRouteScreen } from './explore/ExploreRouteScreen';
import { HomeRouteScreen } from './home/HomeRouteScreen';
import { MyScreen } from './my/MyScreen';
import { PrefClickEvent, PrefClickKind } from './my/MyViewModel';
import { RssRouteScreen } from './rss/RssRouteScreen';
import { RouteParams } from './routes/RouteParams';
import { Book } from '../../data/entities/Book';
import { BookType } from '../../constant/BookType';
import { HosColors, HosSizes, HosType } from '../theme/HosTokens';

/**
 * 全局壳・主页（W1，issue #172 UI 重设计规格 v1 §3）。
 * 上游：ui/main/MainScreen.kt
 *
 * 与旧壳（MainScreen，本 PR 删除）的差异只有容器：
 *   - 旧：ArkUI Tabs(BarPosition.End) + AppBottomBarItem 自绘条
 *   - 新：HDS HdsTabs（规格 v1 §3.2；页签目的地/顺序零改动，mainNavigationOrder
 *     经 MainViewModel 照旧生效），页签内组件仍是各屏现有入口（目的地不迁）。
 *
 * 「我的」页的 PrefClickEvent 分派、MainEffect 宿主执行、书架点书分派（视频/漫画/
 * 听书/阅读）全部沿用旧壳的接线层实现，不在本 PR 重写。
 */
@Component
export struct MainShell {
  @State destinations: MainDestination[] = [];
  @State currentIndex: number = 0;
  /** 上游 MainUiState.showBottomView：关掉时底栏高度为 0（内容仍可左右滑） */
  @State showBottomView: boolean = true;
  /** 上游 MainUiState.labelVisibilityMode：unlabeled 只留图标 */
  @State labelVisibilityMode: string = 'auto';
  private viewModel: MainViewModel = new MainViewModel();

  aboutToAppear(): void {
    const state = this.viewModel.snapshot();
    this.destinations = state.destinations;
    this.currentIndex = this.viewModel.initialPageIndex();
    this.showBottomView = state.showBottomView;
    this.labelVisibilityMode = state.labelVisibilityMode;
  }

  /** 上游 handleMainDestinationClick：切到同一页时不重建，只处理「再点一次」的动作 */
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

  /** 上游 MainScreen 的 onNavigate lambda（MainScreen.kt:699-711） */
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

  /** 上游 MainEffect 的宿主执行处 */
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

  /** 进屏前注入当前书（AppModule.audioPlayBookLookup.setBook，对齐上游 AudioPlay.register 时机） */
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

  /** 页签图标（沿用旧壳的 sys.symbol 映射，HDS 条内由系统着色） */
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
    return $r('sys.symbol.house');
  }

  @Builder
  destinationContent(dest: MainDestination) {
    if (dest.route === 'home') {
      HomeRouteScreen()
    } else if (dest.route === 'bookshelf') {
      BookshelfScreen({
        onOpenBook: (bookUrl: string, bookType: number) => {
          this.openShelfBook(bookUrl, bookType);
        },
        onOpenInfo: (bookUrl: string) => {
          this.openBookInfoByUrl(bookUrl);
        },
        onOpenShelfSearch: () => {
          MainNavigator.navigateToRoute(ROUTE_SHELF_SEARCH, new Object());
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
      ExploreRouteScreen()
    } else if (dest.route === 'rss') {
      RssRouteScreen()
    } else if (dest.route === 'my') {
      MyScreen({
        onOpenSettings: () => {
          MainNavigator.navigateToRoute(ROUTE_SETTINGS, new Object());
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

  build() {
    HdsTabs({ barPosition: BarPosition.End, index: this.currentIndex }) {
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
    .barMode(BarMode.Fixed)
    .barHeight(this.showBottomView ? 'auto' : 0)
    .barBackgroundColor(HosColors.surface)
    .scrollable(true)
    .animationDuration(200)
    .onChange((index: number) => {
      this.currentIndex = index;
    })
    .width('100%')
    .layoutWeight(1)
  }
}
