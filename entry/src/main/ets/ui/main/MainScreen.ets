import { common } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { MainDestination } from './MainDestination';
import { MainEffect, MainEffectKind, HandlePreferenceClickIntent } from './MainContract';
import { MainNavigator } from './MainNavigator';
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
  ROUTE_READ_BOOK,
  ROUTE_READ_MANGA,
  ROUTE_READ_RECORD,
  ROUTE_REPLACE_RULES,
  ROUTE_SEARCH,
  ROUTE_SETTINGS,
  ROUTE_SETTINGS_BACKUP,
  ROUTE_SHELF_SEARCH,
  ROUTE_TXT_TOC_RULE
} from './MainNavKey';
import { MainViewModel } from './MainViewModel';
import { AppModule } from '../../di/AppModule';
import { BookshelfRouteScreen } from './bookshelf/BookshelfRouteScreen';
import { BookshelfScreen } from './bookshelf/BookshelfScreen';
import { ExploreRouteScreen } from './explore/ExploreRouteScreen';
import { HomeRouteScreen } from './home/HomeRouteScreen';
import { MyScreen } from './my/MyScreen';
import { PrefClickEvent, PrefClickKind } from './my/MyViewModel';
import { RssRouteScreen } from './rss/RssRouteScreen';
import { RouteParams } from './routes/RouteParams';
import { Book } from '../../data/entities/Book';
import { BookType } from '../../constant/BookType';

/**
 * 主界面壳。上游：ui/main/MainScreen.kt
 *
 * 结构照抄上游：
 *   - destinations（已按 mainNavigationOrder 排序、按 showHome/showDiscovery/showRss 过滤）
 *   - 初始页 = defaultHomePage 在 destinations 里的下标（默认 bookshelf，即第 2 个）
 *   - 底部导航条 + 可左右滑动的分页（上游 HorizontalPager + AppNavigationBar，这里 Tabs）
 *   - 点当前页不重开，只做「回到顶部」一类动作（上游 handleMainDestinationClick）
 *
 * 「我的」页的 PrefClickEvent 分派也照抄上游 MainScreen.kt:699-711：
 * 书源管理 / 替换净化 / 字典规则 / TXT 目录规则 / 书签 / 缓存管理 / 阅读记录 直接跳路由，
 * 其余（打开 URL、拷贝 URL、退出、关于、标签规则）交给 MainViewModel 产生 MainEffect。
 */
/**
 * 开发期开关：true = 走 ui/main/bookshelf 的新书架（P1），false = 走老 view/BookshelfView 宿主。
 * 按 Lead 要求不进用户设置；新实现验收通过后，删掉这个常量、else 分支和 bookshelfBookOf()。
 */
const USE_NEW_BOOKSHELF: boolean = true;

@Component
export struct MainScreen {
  @State destinations: MainDestination[] = [];
  @State currentIndex: number = 0;
  /** 上游 MainUiState.showBottomView：关掉时底栏高度为 0（内容仍可左右滑） */
  @State showBottomView: boolean = true;
  /** 上游 MainUiState.labelVisibilityMode：auto / labeled 显示文字，unlabeled 只留选中条 */
  @State labelVisibilityMode: string = 'auto';
  private viewModel: MainViewModel = new MainViewModel();

  aboutToAppear(): void {
    const state = this.viewModel.snapshot();
    this.destinations = state.destinations;
    this.currentIndex = this.viewModel.initialPageIndex();
    this.showBottomView = state.showBottomView;
    this.labelVisibilityMode = state.labelVisibilityMode;
  }

  private dismissToast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2000 });
  }

  private accentColor(): string {
    return '#C0633F';
  }

  private barColor(): string {
    return '#FFFFFF';
  }

  private subColor(): string {
    return '#8A8A8A';
  }

  /** 上游 handleMainDestinationClick：切到同一页时不重建，只处理「再点一次」的动作 */
  private handleMainDestinationClick(index: number): void {
    if (this.currentIndex === index) {
      // 上游在这里对书架发 scrollToTop 请求；view/BookshelfView.ets 没有这个入口
      // （只 import 不改），暂不做动作，等书架视图归位时补。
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
      // 鸿蒙独有：组件库自检页（开发调试，正式版应移除）
      MainNavigator.navigateToRoute(ROUTE_DEBUG_WIDGET_GALLERY, new Object());
      return;
    }
    // 其余交给 ViewModel 产生 MainEffect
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
      // 上游 StartActivity(Class<*>) 在鸿蒙侧没有等价物：按上游那几处调用点的去向映射成路由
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
      this.dismissToast('没有找到可用的浏览器');
    }
  }

  private async copyUrl(url: string): Promise<void> {
    try {
      const data: pasteboard.PasteData =
        pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, url);
      await pasteboard.getSystemPasteboard().setData(data);
      this.dismissToast('已拷贝 URL');
    } catch (err) {
      this.dismissToast('拷贝失败');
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

  /**
   * 新书架只回调 bookUrl（它的状态里是 BookUiItem，不持有实体），这里按需取实体再跳详情。
   * 老实现直接给 Book，所以只有新分支用它；新书架验收通过、删掉开关时一并删掉本方法。
   */
  private openBookInfoByUrl(bookUrl: string): void {
    AppModule.books.getBook(bookUrl).then((book: Book | null) => {
      if (book !== null) {
        this.openBookInfo(book);
      }
    });
  }

  /**
   * 书架点书卡 = 直接进阅读器。上游 MainNavGraph.kt:559-586 按书类型分派：
   *   视频 → 播放页；音频 → 播放页；非本地漫画 → 漫画阅读页；其余 → 阅读页。
   *
   * 本端对应关系：
   *   漫画（image 位且非本地） → ROUTE_READ_MANGA（MangaReaderParam）
   *   音频（audio 位）         → ROUTE_READ_ALOUD（ReadAloudParam）
   *   其余（含视频）           → ROUTE_READ_BOOK（ReadBookParam）
   * 偏差：本端没有独立视频播放页路由，视频书按阅读页打开（见报告「未做/偏差」）。
   */
  private openShelfBook(bookUrl: string, bookType: number): void {
    if ((bookType & BookType.image) !== 0 && (bookType & BookType.local) === 0) {
      const mangaParam: MangaReaderParam = new MangaReaderParam();
      mangaParam.bookUrl = bookUrl;
      MainNavigator.navigateToRoute(ROUTE_READ_MANGA, mangaParam);
      return;
    }
    if ((bookType & BookType.audio) !== 0) {
      const aloudParam: ReadAloudParam = new ReadAloudParam();
      aloudParam.bookUrl = bookUrl;
      MainNavigator.navigateToRoute(ROUTE_READ_ALOUD, aloudParam);
      return;
    }
    const readParam: ReadBookParam = new ReadBookParam();
    readParam.bookUrl = bookUrl;
    MainNavigator.navigateToRoute(ROUTE_READ_BOOK, readParam);
  }

  @Builder
  tabItem(dest: MainDestination, index: number) {
    Column({ space: 3 }) {
      if (this.labelVisibilityMode !== 'unlabeled') {
        Text(dest.label)
          .fontSize(13)
          .fontWeight(this.currentIndex === index ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.currentIndex === index ? this.accentColor() : this.subColor())
      }
      Row()
        .width(16)
        .height(3)
        .borderRadius(2)
        .backgroundColor(this.currentIndex === index ? this.accentColor() : '#00000000')
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .accessibilityText(dest.label + (this.currentIndex === index ? '，已选中' : ''))
    .onClick(() => {
      this.handleMainDestinationClick(index);
    })
  }

  @Builder
  destinationContent(dest: MainDestination) {
    if (dest.route === 'home') {
      HomeRouteScreen()
    } else if (dest.route === 'bookshelf') {
      // 开发期开关：新书架（ui/main/bookshelf 的 P1 实现）与老实现（view/BookshelfView 宿主）并存。
      // 验过新实现后，删掉这个常量与 else 分支即可（不进用户设置）。
      if (USE_NEW_BOOKSHELF) {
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
      } else {
        BookshelfRouteScreen({
        onOpenInfo: (book: Book) => {
          this.openBookInfo(book);
        },
        onOpenShelfSearch: () => {
          MainNavigator.navigateToRoute(ROUTE_SHELF_SEARCH, new Object());
        },
        onOpenSourceSearch: () => {
          MainNavigator.navigateToRoute(ROUTE_SEARCH, new Object());
        },
        onOpenSourceManage: () => {
          MainNavigator.navigateToRoute(ROUTE_BOOK_SOURCE_MANAGE, new BookSourceManageParam());
        },
        onOpenReplaceRules: () => {
          MainNavigator.navigateToRoute(ROUTE_REPLACE_RULES, new Object());
        },
        onOpenTxtTocRule: () => {
          MainNavigator.navigateToRoute(ROUTE_TXT_TOC_RULE, new Object());
        },
        onOpenBackup: () => {
          MainNavigator.navigateToRoute(ROUTE_SETTINGS_BACKUP, new Object());
        },
        onOpenWebServiceTab: () => {
          // 上游没有「书架 → Web 服务」：Web 服务在「我的」页
          this.switchToRoute('my');
        },
          // 集成接线（agent-4）：书架管理入口（上游 MainRouteCache(groupId)）
          onOpenBookshelfManage: (groupId: number) => {
            const param: BookManageParam = new BookManageParam();
            param.groupId = groupId;
            MainNavigator.navigateToRoute(ROUTE_BOOK_MANAGE, param);
          }
        })
      }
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
    Column() {
      Tabs({ barPosition: BarPosition.End, index: this.currentIndex }) {
        ForEach(this.destinations, (dest: MainDestination, index: number) => {
          TabContent() {
            this.destinationContent(dest)
          }
          .tabBar(this.tabItem(dest, index))
        }, (dest: MainDestination) => dest.route)
      }
      .barMode(BarMode.Fixed)
      .barHeight(this.showBottomView ? 52 : 0)
      .barBackgroundColor(this.barColor())
      .scrollable(true)
      .animationDuration(200)
      .onChange((index: number) => {
        this.currentIndex = index;
      })
      .width('100%')
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F5F5F3')
  }
}
