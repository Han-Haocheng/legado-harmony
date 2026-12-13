import { common } from '@kit.AbilityKit';
import { HdsNavDestination, HdsNavDestinationTitleMode, HdsNavigation, HdsNavigationTitleBarOptions, HdsNavigationTitle, TitleBarContentOptions, HdsNavigationMenuItemOptions, HdsNavigationMenuContentOptions, HdsNavigationIconOptions, BottomBuilderParams, HideMode, DynamicHideParams, TitleBarStyleOptions, SystemMaterialParams } from '@kit.UIDesignKit';
import { AppModule } from '../di/AppModule';
import { Logger } from '../utils/AppLog';
import { AppConfigBootstrap } from '../entryability/AppConfigBootstrap';
import { ConfigHost } from '../ui/config/ConfigHost';
import { MainNavGraphContent, routeTitleOf, routeUsesSystemTitleBar } from '../ui/main/MainNavGraph';
import { MainNavBackGate } from '../ui/main/MainNavBackGate';
import { MainNavigator } from '../ui/main/MainNavigator';
import { MainShell } from '../ui/main/MainShell';
import { SHELL_HOME_ROUTE } from '../ui/main/MainDestination';
import { ROUTE_SETTINGS, ROUTE_BOOK_INFO, ROUTE_SEARCH } from '../ui/main/MainNavKey';
import { SearchParam } from '../ui/main/MainNavKey';
import { HosColors } from '../ui/theme/HosTokens';
import { AppToast } from '../ui/common';
import { ShellMenuController } from '../ui/shell/ShellMenuController';
import { shellMaterialEffect } from '../ui/main/FloatingTabBar';

/**
 * 应用壳（W1，issue #172 UI 重设计规格 v1 §3.1）。
 * 上游：ui/main/MainActivity.kt（导航宿主与启动）
 *
 * 容器换成 HDS：HdsNavigation(单一 NavPathStack) + navDestination builder。
 *   - 主页目的地 = SHELL_HOME_ROUTE('main')：MainShell（HdsTabs 4 页签，见 MainShell.ets；
 *     #183 IA：首页页签已删，设置入口=我的页右上齿轮）
 *   - 其余目的地：MainNavGraphContent 照旧接线（路由表/目的地映射零改动），
 *     标题栏 HdsNavDestination MINI（56vp），系统标题栏页面出标题、自绘顶栏页 hideTitleBar
 *
 * fix（顶栏空白）：目的地构建与顶栏 options 落在 ShellNavPage 组件内，标题/菜单读
 * @StorageProp 响应式状态；模块级普通函数直读 AppStorage 不进状态依赖，首帧拿到空值后
 * 广播更新不再触发刷新（且首帧时 MainShell 尚未广播，标题恒空）。
 *
 * 路由参数仍走 MainNavigator 旁路表（见 MainNavigator.routeParam 注释）。
 * onBackPressed：设置页内部栈由 ConfigHost.handleBack 吃掉，其余页面由
 * MainNavBackGate 接管一次。
 */
@Builder
function shellNavDestinationBuilder(name: string) {
  ShellNavPage({ routeName: name })
}

/** 壳级目的地页：NavDestination + 顶栏 options（读 @StorageProp 响应式状态） */
@Component
struct ShellNavPage {
  routeName: string = '';
  @StorageProp('shellTabTitle') tabTitle: string = '书架';
  @StorageProp('shellMenuKeys') menuKeys: string[] = [];
  @StorageProp('shellDetailTitle') detailTitle: string = '';
  /** 沉浸光感开关（设置键 shellImmersiveMaterial，与 MainShell 同键） */
  @StorageProp('shellImmersiveMaterial') materialEnabled: boolean = false;

  build() {
    HdsNavDestination() {
      // MINI 顶栏是悬浮层：内容区不从标题栏下沿起排（首页 dump 实测 NavDestinationContent 与
      // TitleBar 同起 137px），标题可见的页面需自补顶部避让；搜索行页=标题56vp+搜索行56vp。
      Column() {
        if (this.routeName === SHELL_HOME_ROUTE) {
          ShellHomeGate()
        } else {
          MainNavGraphContent({ routeName: this.routeName })
        }
      }
      .width('100%')
      .height('100%')
      .padding({ top: this.routeName === SHELL_HOME_ROUTE ? 112 : (routeUsesSystemTitleBar(this.routeName) ? 56 : 0) })
    }
    .titleBar(this.routeName === SHELL_HOME_ROUTE ? this.homeTitleBarOptions() : this.destinationTitleBarOptions())
    .titleMode(HdsNavDestinationTitleMode.MINI)
    .hideTitleBar(this.routeName !== SHELL_HOME_ROUTE && !routeUsesSystemTitleBar(this.routeName))
    .hideBackButton(this.routeName === SHELL_HOME_ROUTE)
    .dynamicHideTitleBar(this.shellDynamicHide())
    .onBackPressed(() => {
      if (this.routeName === ROUTE_SETTINGS) {
        return ConfigHost.handleBack();
      }
      return MainNavBackGate.handle(this.routeName);
    })
  }

  /** 顶栏下沿搜索行（搜索形态定稿）：点击直达三合一全局搜索页（ROUTE_SEARCH） */
  @Builder
  shelfSearchRow() {
    Row() {
      Search({ placeholder: '搜索' })
        .layoutWeight(1)
        .constraintSize({ minHeight: 40 })
        .margin({ left: 12, right: 12, top: 2, bottom: 2 })
        .onClick(() => {
          MainNavigator.navigateToRoute(ROUTE_SEARCH, new SearchParam());
        })
    }
    .width('100%')
  }

  /** 主页顶栏 options：标题=页名 + 菜单=我的齿轮（仅） + 下沿=整行搜索框（搜索形态定稿 #183） */
  private homeTitleBarOptions(): HdsNavigationTitleBarOptions {
    const options: HdsNavigationTitleBarOptions = {};
    const content: TitleBarContentOptions = {};
    const title: HdsNavigationTitle = { mainTitle: this.tabTitle.length > 0 ? this.tabTitle : '书架' };
    content.title = title;
    const gearKeys: string[] = this.menuKeys.filter((k: string): boolean => k === 'shell_my_settings');
    const menuItems: HdsNavigationMenuItemOptions[] = gearKeys.map((k: string): HdsNavigationMenuItemOptions => {
      const item: HdsNavigationMenuItemOptions = {};
      const opts: HdsNavigationIconOptions = {};
      // 动作型顶栏：右上齿轮（#183 IA-2）
      opts.label = ShellMenuController.menuTitle(k);
      opts.icon = $r('sys.symbol.gearshape');
      opts.action = (): void => this.handleMenuKey(k);
      item.content = opts;
      return item;
    });
    const menu: HdsNavigationMenuContentOptions = {};
    menu.value = menuItems;
    content.menu = menu;
    // 搜索形态（#183 规格 v2 定稿）：搜索=顶栏下沿整行搜索框（bottomBuilder），点击直达三合一搜索页；
    // W1-v2 曾执行为 magnifyingglass 图标，2026-12-13 用户点检纠偏。
    const bottom: BottomBuilderParams = { builder: (): void => { this.shelfSearchRow(); } };
    content.bottomBuilder = bottom;
    options.content = content;
    // 沉浸光感顶栏材质（UI 设计指令 3）：三条件 AND 在 shellMaterialEffect 内判定，关时不传=NONE 默认
    const material: SystemMaterialParams | undefined = shellMaterialEffect(this.materialEnabled);
    if (material !== undefined) {
      const style: TitleBarStyleOptions = {};
      style.systemMaterialEffect = material;
      options.style = style;
    }
    return options;
  }

  /**
   * 二级页顶栏（UI 设计指令 4，2026-12-13）：返回按钮 + 页面名（routeTitleOf）。标题左对齐为
   * HdsNavDestinationTitleMode.MINI 官方默认（hdsBaseComponent.d.ets:864，@since 6.0.0(20)；
   * d.ets 无标题对齐配置字段，2026-12-13 核对）。此前二级页复用主页 options（页签名+齿轮+搜索行），
   * 本方法收窄为纯标题；无 bottomBuilder，dynamicHide 对本形态为 no-op。
   */
  private destinationTitleBarOptions(): HdsNavigationTitleBarOptions {
    const options: HdsNavigationTitleBarOptions = {};
    const content: TitleBarContentOptions = {};
    const title: HdsNavigationTitle = { mainTitle: routeTitleOf(this.routeName) };
    content.title = title;
    options.content = content;
    const material: SystemMaterialParams | undefined = shellMaterialEffect(this.materialEnabled);
    if (material !== undefined) {
      const style: TitleBarStyleOptions = {};
      style.systemMaterialEffect = material;
      options.style = style;
    }
    return options;
  }

  /**
   * 滚动收敛（UI 设计指令 2，2026-12-13）：内容下滑（前滚）→ bottomBuilder（搜索行）收起，
   * 顶栏收为一行；上滑回滚恢复（HideMode.SCROLL_UP 双向语义，hdsBaseComponent.d.ets:2109）。 
   * hideTitleArea=false：标题行常驻；hideStatusBar=false：状态栏不动。非主页目的地无
   * bottomBuilder，本参数为 no-op。底栏完全收下走 FloatingTabBar 的 bindScroller 滚动联动。
   */
  private shellDynamicHide(): DynamicHideParams {
    const params: DynamicHideParams = {};
    params.mode = HideMode.SCROLL_UP;
    params.hideBottomBuilder = true;
    return params;
  }

  /** 顶栏菜单动作分发（键语义与 W2-v2 一致） */
  private handleMenuKey(k: string): void {
    if (k === 'shell_my_settings') {
      // 设置唯一入口=我的页齿轮（#183 IA-11）
      MainNavigator.navigateToRoute(ROUTE_SETTINGS, new Object());
    } else if (k === 'open_explore_source_manage') {
      ShellMenuController.invokeFind(k);
    } else if (k.startsWith('open_rss_')) {
      ShellMenuController.invokeSubscribe(k);
    } else {
      ShellMenuController.invokeBookshelf(k);
    }
  }
}

/** 主页闸门：初始化完成后进 MainShell，未完成时给加载态（等价旧壳 booted 分支） */
@Component
struct ShellHomeGate {
  @StorageProp('shellBooted') booted: boolean = false;
  @StorageProp('shellBootError') bootError: string = '';

  aboutToAppear(): void {
  }

  build() {
    if (this.booted) {
      MainShell()
    } else {
      Column({ space: 12 }) {
        Text(this.bootError.length === 0 ? '正在初始化…' : this.bootError)
          .fontSize(15)
          .fontColor(this.bootError.length === 0 ? HosColors.textSecondary : HosColors.warning)
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .backgroundColor(HosColors.background)
    }
  }
}

@Entry
@Component
struct Index {
  private pageStack: NavPathStack = new NavPathStack();

  aboutToAppear(): void {
    // 顶栏缺省兜底：先于任何异步广播与首帧写入非空标题与书架菜单键，
    // NavDestination 首帧即有顶栏内容；MainShell/BookshelfScreen 挂载后广播覆盖。
    AppStorage.setOrCreate<string>('shellTabTitle', '书架');
    AppStorage.setOrCreate<string[]>('shellMenuKeys', ShellMenuController.BOOKSHELF_BAR_KEYS);
    // 书架布局/排序的持久化注册必须早于书架组件挂载（BookshelfRouteScreen 用 @StorageLink 取）
    PersistentStorage.persistProp('shelfLayout', 0);
    PersistentStorage.persistProp('shelfSortCode', 0);
    PersistentStorage.persistProp('shelfSortOrder', 1);
    // 沉浸光感导航栏顶栏开关（UI 设计指令 3，2026-12-13）：键名约定 shellImmersiveMaterial（boolean，
    // 默认 false）。壳（MainShell/FloatingTabBar/pages/Index）只读取；外观页 UI 控件归设置重写
    // 车道，写入 AppStorage.setOrCreate('shellImmersiveMaterial', …) 即全壳响应。
    MainNavigator.bind(this.pageStack);
    this.initServices();
  }

  aboutToDisappear(): void {
    MainNavigator.unbind();
  }

  private async initServices(): Promise<void> {
    const host = this.getUIContext().getHostContext();
    if (host === undefined) {
      AppStorage.setOrCreate<string>('shellBootError', '初始化失败：未获取到应用上下文');
      return;
    }
    try {
      // 设置系统就绪先于任何设置读取（上游 App.onCreate 首行的等价物）
      await AppConfigBootstrap.ready(host as common.UIAbilityContext);
      await AppModule.init(host as common.UIAbilityContext);
      const config = await AppModule.settings.loadReadConfig();
      MainNavigator.publishReadTheme(config.theme);
      MainNavigator.applyPersistedFontScale();
      AppStorage.setOrCreate<boolean>('shellBooted', true);
    } catch (err) {
      Logger.error('initServices failed: ' + (err as Error).message + '\n' + (err as Error).stack);
      AppStorage.setOrCreate<string>('shellBootError', '初始化失败，请重启应用');
    }
  }

  build() {
    HdsNavigation(this.pageStack, { name: SHELL_HOME_ROUTE })
      .navDestination(shellNavDestinationBuilder)
      .hideNavBar(false)
      .width('100%')
      .height('100%')
      .backgroundColor(HosColors.background)
  }
}
