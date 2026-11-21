import { MainDestination, MainDestinationTable } from './MainDestination';
import {
  HandlePreferenceClickIntent,
  MainEffect,
  MainEffectKind,
  MainUiIntent,
  MainUiState,
  SetNavigationRailExpandedIntent
} from './MainContract';
import { PrefClickEvent, PrefClickKind } from './my/MyViewModel';

/**
 * 上游 AppShellSettings 的默认值（domain/model/settings/AppShellSettings.kt）。
 *
 * 鸿蒙侧还没有 app shell 设置存储（AppConfigStoreDao 目前只有阅读排版 load/saveReadConfig），
 * 所以主界面先按上游默认值构造；等设置网关移植过来再把这几行换成读设置。
 */
export class AppShellDefaults {
  static readonly SHOW_HOME: boolean = true;
  static readonly SHOW_DISCOVERY: boolean = true;
  static readonly SHOW_RSS: boolean = true;
  static readonly SHOW_BOTTOM_VIEW: boolean = true;
  static readonly LABEL_VISIBILITY_MODE: string = 'auto';
  static readonly DEFAULT_HOME_PAGE: string = 'bookshelf';
  static readonly MAIN_NAVIGATION_ORDER: string = 'home,bookshelf,explore,rss,my';
  static readonly NAV_EXTENDED: boolean = false;
}

/**
 * 主界面 ViewModel。上游：ui/main/MainViewModel.kt
 *
 * 上游用 combine(appShellSettings, themeSettings) 驱动 MainUiState，用
 * MutableSharedFlow 发 MainEffect；ArkTS 侧没有 Flow，改成 onIntent 直接返回 effect，
 * 由宿主（MainScreen）照着做。上游 init 里的 deleteNotShelfBooks（启动清理）属于
 * 启动维护，不在导航骨架这一波次内。
 */
export class MainViewModel {
  private state: MainUiState = MainViewModel.buildMainUiState();

  /** 上游 buildMainUiState(appShell, theme)：先按 mainNavigationOrder 排序，再按开关过滤 */
  private static buildMainUiState(): MainUiState {
    const ordered: MainDestination[] = MainDestinationTable.ordered(AppShellDefaults.MAIN_NAVIGATION_ORDER);
    const visible: MainDestination[] = [];
    for (const dest of ordered) {
      let show: boolean = true;
      if (dest.route === 'home') {
        show = AppShellDefaults.SHOW_HOME;
      } else if (dest.route === 'explore') {
        show = AppShellDefaults.SHOW_DISCOVERY;
      } else if (dest.route === 'rss') {
        show = AppShellDefaults.SHOW_RSS;
      }
      if (show) {
        visible.push(dest);
      }
    }
    const next: MainUiState = new MainUiState();
    next.destinations = visible;
    next.defaultHomePage = AppShellDefaults.DEFAULT_HOME_PAGE;
    next.showBottomView = AppShellDefaults.SHOW_BOTTOM_VIEW;
    next.labelVisibilityMode = AppShellDefaults.LABEL_VISIBILITY_MODE;
    next.navExtended = AppShellDefaults.NAV_EXTENDED;
    return next;
  }

  snapshot(): MainUiState {
    const next: MainUiState = new MainUiState();
    next.destinations = this.state.destinations;
    next.defaultHomePage = this.state.defaultHomePage;
    next.showBottomView = this.state.showBottomView;
    next.labelVisibilityMode = this.state.labelVisibilityMode;
    next.navExtended = this.state.navExtended;
    return next;
  }

  /**
   * 上游 MainScreen：initialPage = destinations.indexOfFirst { it.route == defaultHomePage }，
   * 找不到就落到第 0 页（setDefaultHomePage 的兜底也是 0）。
   */
  initialPageIndex(): number {
    const destinations: MainDestination[] = this.state.destinations;
    for (let i: number = 0; i < destinations.length; i++) {
      if (destinations[i].route === this.state.defaultHomePage) {
        return i;
      }
    }
    return 0;
  }

  /** 上游 onIntent：SetNavigationRailExpanded / HandlePreferenceClick */
  onIntent(intent: MainUiIntent): MainEffect {
    if (intent instanceof SetNavigationRailExpandedIntent) {
      this.setNavExtended(intent.expanded);
      return MainEffect.none();
    }
    if (intent instanceof HandlePreferenceClickIntent) {
      if (intent.event === null) {
        return MainEffect.none();
      }
      return this.handlePrefClick(intent.event);
    }
    return MainEffect.none();
  }

  /** 上游 setNavExtended：只有真变了才处理 */
  private setNavExtended(expanded: boolean): void {
    if (this.state.navExtended === expanded) {
      return;
    }
    this.state.navExtended = expanded;
  }

  /**
   * 上游 handlePrefClick：只处理需要宿主副作用的那几类，
   * 其余（书源管理 / 替换净化 / TXT 目录规则 / 字典规则 / 书签 / 缓存管理）
   * 在上游是 MainScreen 直接跳路由，不经过 ViewModel —— 见 MainScreen.kt:699-711。
   */
  private handlePrefClick(event: PrefClickEvent): MainEffect {
    if (event.kind === PrefClickKind.OPEN_URL) {
      return MainEffect.openUrl(event.url);
    }
    if (event.kind === PrefClickKind.COPY_URL) {
      return MainEffect.copyUrl(event.url);
    }
    if (event.kind === PrefClickKind.START_ACTIVITY) {
      return MainEffect.startActivity(event.destinationTag);
    }
    if (event.kind === PrefClickKind.EXIT_APP) {
      return MainEffect.exitApp();
    }
    if (event.kind === PrefClickKind.OPEN_READ_RECORD) {
      return MainEffect.of(MainEffectKind.NAVIGATE_TO_READ_RECORD);
    }
    if (event.kind === PrefClickKind.OPEN_HIGHLIGHT_TAG_RULE) {
      return MainEffect.of(MainEffectKind.NAVIGATE_TO_HIGHLIGHT_TAG_RULE);
    }
    if (event.kind === PrefClickKind.OPEN_ABOUT) {
      return MainEffect.of(MainEffectKind.NAVIGATE_TO_ABOUT);
    }
    return MainEffect.none();
  }
}
