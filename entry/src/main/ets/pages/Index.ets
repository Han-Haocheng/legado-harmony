import { common } from '@kit.AbilityKit';
import { HdsNavDestination, HdsNavDestinationTitleMode, HdsNavigation, HdsNavigationTitleBarOptions, HdsNavigationTitle, TitleBarContentOptions, HdsNavigationMenuItemOptions, HdsNavigationMenuContentOptions, HdsNavigationIconOptions } from '@kit.UIDesignKit';
import { AppModule } from '../di/AppModule';
import { Logger } from '../utils/AppLog';
import { AppConfigBootstrap } from '../entryability/AppConfigBootstrap';
import { ConfigHost } from '../ui/config/ConfigHost';
import { MainNavGraphContent, routeTitleOf, routeUsesSystemTitleBar } from '../ui/main/MainNavGraph';
import { MainNavBackGate } from '../ui/main/MainNavBackGate';
import { MainNavigator } from '../ui/main/MainNavigator';
import { MainShell } from '../ui/main/MainShell';
import { SHELL_HOME_ROUTE } from '../ui/main/MainDestination';
import { ROUTE_SETTINGS, ROUTE_BOOK_INFO } from '../ui/main/MainNavKey';
import { HosColors } from '../ui/theme/HosTokens';
import { AppToast } from '../ui/common';
import { ShellMenuController } from '../ui/shell/ShellMenuController';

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
 * 路由参数仍走 MainNavigator 旁路表（见 MainNavigator.routeParam 注释）。
 * onBackPressed：设置页内部栈由 ConfigHost.handleBack 吃掉，其余页面由
 * MainNavBackGate 接管一次。
 */
@Builder
function shellNavDestinationBuilder(name: string) {
  HdsNavDestination() {
    if (name === SHELL_HOME_ROUTE) {
      ShellHomeGate()
    } else {
      MainNavGraphContent({ routeName: name })
    }
  }
  .titleBar(titleBarOptionsOf(name))
  .titleMode(HdsNavDestinationTitleMode.MINI)
  .hideTitleBar(name !== SHELL_HOME_ROUTE && !routeUsesSystemTitleBar(name))
  .onBackPressed(() => {
    if (name === ROUTE_SETTINGS) {
      return ConfigHost.handleBack();
    }
    return MainNavBackGate.handle(name);
  })
}

function titleBarOptionsOf(name: string): HdsNavigationTitleBarOptions {
  const options: HdsNavigationTitleBarOptions = {};
  const title: HdsNavigationTitle = { mainTitle: name === SHELL_HOME_ROUTE ? AppStorage.get<string>('shellTabTitle') ?? '' : routeTitleOf(name) };
  const content: TitleBarContentOptions = {};
  content.title = title;
  if (name === SHELL_HOME_ROUTE) {
    const menuItems: HdsNavigationMenuItemOptions[] = [];
    const keys: string[] = AppStorage.get<string[]>('shellMenuKeys') ?? [];
    const titles: Record<string, string> = ShellMenuTitles();
    for (const k of keys) {
      const item: HdsNavigationMenuItemOptions = {};
      const contentOpts: HdsNavigationIconOptions = {};
      contentOpts.label = titles[k] ?? k;
      if (k === 'shell_my_settings') {
        // 动作型顶栏：右上齿轮（#183 IA-2；sys.symbol 实表若无 gearshape 编译红则回退文字菜单并登记）
        contentOpts.icon = $r('sys.symbol.gearshape');
      }
      contentOpts.action = () => {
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
      };
      item.content = contentOpts;
      menuItems.push(item);
    }
    const menu: HdsNavigationMenuContentOptions = {};
    menu.value = menuItems;
    content.menu = menu;
  } else if (name === ROUTE_BOOK_INFO) {
    // 详情页顶栏菜单挂点（W2-D，issue #172）：标题栏只放一个「更多操作」入口，
    // 点击置 AppStorage 旗标（shellDetailMenuOpen），屏内 bindMenu 用实时 UiState
    // 弹出 14 项菜单（键序 = 上游 books 菜单逐字对齐）——文案随书态走，不在壳里复制。
    const detailItems: HdsNavigationMenuItemOptions[] = [];
    const item: HdsNavigationMenuItemOptions = {};
    const contentOpts: HdsNavigationIconOptions = {};
    contentOpts.label = '更多操作';
    contentOpts.action = () => {
      AppStorage.setOrCreate<boolean>('shellDetailMenuOpen', true);
    };
    item.content = contentOpts;
    detailItems.push(item);
    const detailMenu: HdsNavigationMenuContentOptions = {};
    detailMenu.value = detailItems;
    content.menu = detailMenu;
    const detailTitle = title;
    detailTitle.mainTitle = AppStorage.get<string>('shellDetailTitle') ?? routeTitleOf(name);
    content.title = detailTitle;
  }
  return options;
}

function ShellMenuTitles(): Record<string, string> {
  const t: Record<string, string> = {};
  t['shell_my_settings'] = '设置';
  t['toggle_edit_mode'] = '选择模式';
  t['open_import_local'] = '导入本地书籍';
  t['open_import_remote'] = '导入远程书籍';
  t['open_group_sheet'] = '新建分组';
  t['open_sort_sheet'] = '排序方式';
  t['toggle_layout'] = '切换布局';
  t['open_manage'] = '书架管理';
  t['open_backup'] = '备份与恢复';
  t['open_replace_rules'] = '替换净化';
  t['open_txt_toc_rule'] = 'TXT 分章规则';
  t['open_source_search'] = '搜书';
  t['open_source_manage'] = '书源管理';
  t['open_web_service'] = 'Web 服务';
  t['open_explore_source_manage'] = '书源管理';
  t['open_rss_edit'] = '新建订阅源';
  t['open_rss_import'] = '导入订阅源';
  t['open_rss_favorites'] = '我的收藏';
  return t;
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
  @StorageProp('shellTabTitle') shellTabTitle: string = '书架';
  @StorageProp('shellMenuKeys') shellMenuKeys: string[] = [];
  private pageStack: NavPathStack = new NavPathStack();

  aboutToAppear(): void {
    // 书架布局/排序的持久化注册必须早于书架组件挂载（BookshelfRouteScreen 用 @StorageLink 取）
    PersistentStorage.persistProp('shelfLayout', 0);
    PersistentStorage.persistProp('shelfSortCode', 0);
    PersistentStorage.persistProp('shelfSortOrder', 1);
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
