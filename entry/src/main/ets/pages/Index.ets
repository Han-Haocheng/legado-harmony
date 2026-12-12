import { common } from '@kit.AbilityKit';
import { HdsNavDestination, HdsNavDestinationTitleMode, HdsNavigation, HdsNavigationTitleBarOptions, HdsNavigationTitle, TitleBarContentOptions } from '@kit.UIDesignKit';
import { AppModule } from '../di/AppModule';
import { Logger } from '../utils/AppLog';
import { AppConfigBootstrap } from '../entryability/AppConfigBootstrap';
import { ConfigHost } from '../ui/config/ConfigHost';
import { MainNavGraphContent, routeTitleOf, routeUsesSystemTitleBar } from '../ui/main/MainNavGraph';
import { MainNavBackGate } from '../ui/main/MainNavBackGate';
import { MainNavigator } from '../ui/main/MainNavigator';
import { MainShell } from '../ui/main/MainShell';
import { SHELL_HOME_ROUTE } from '../ui/main/MainDestination';
import { ROUTE_SETTINGS } from '../ui/main/MainNavKey';
import { HosColors } from '../ui/theme/HosTokens';
import { AppToast } from '../ui/common';

/**
 * 应用壳（W1，issue #172 UI 重设计规格 v1 §3.1）。
 * 上游：ui/main/MainActivity.kt（导航宿主与启动）
 *
 * 容器换成 HDS：HdsNavigation(单一 NavPathStack) + navDestination builder。
 *   - 主页目的地 = SHELL_HOME_ROUTE('main')：MainShell（HdsTabs 5 页签，见 MainShell.ets）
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
  const title: HdsNavigationTitle = { mainTitle: routeTitleOf(name) };
  const content: TitleBarContentOptions = {};
  content.title = title;
  options.content = content;
  return options;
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
