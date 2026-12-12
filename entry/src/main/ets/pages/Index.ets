import { common } from '@kit.AbilityKit';
import { AppModule } from '../di/AppModule';
import { Logger } from '../utils/AppLog';
import { AppConfigBootstrap } from '../entryability/AppConfigBootstrap';
import { ConfigHost } from '../ui/config/ConfigHost';
import { MainNavGraphContent, routeTitleOf, routeUsesSystemTitleBar } from '../ui/main/MainNavGraph';
import { MainNavBackGate } from '../ui/main/MainNavBackGate';
import { MainNavigator } from '../ui/main/MainNavigator';
import { MainScreen } from '../ui/main/MainScreen';
import { ROUTE_SETTINGS } from '../ui/main/MainNavKey';
import { HosColors } from '../ui/theme/HosTokens';
import { AppToast } from '../ui/common';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

/**
 * 导航目的地的构造器（等价上游 MainActivity 里 NavDisplay 的 entryProvider 接线）。
 *
 * 只声明 name 一个入参：SDK 里 navDestination 的 builder 类型是
 * (name: string, param: unknown) => void，ArkTS 侧写不出 unknown，多一个 object 参数会撞上
 * 函数参数逆变检查；路由参数因此走 MainNavigator 的旁路表（见 MainNavigator.routeParam）。
 *
 * onBackPressed：设置页内部有自己的栈（ui/config/ConfigNav），深一层时要把系统返回吃掉，
 * 只有退到设置根页时才让 Navigation 把整个设置页弹出。
 */
@Builder
function mainNavDestinationBuilder(name: string) {
  NavDestination() {
    MainNavGraphContent({ routeName: name })
  }
  // 标题栏归属：视图侧重设计的页面由 NavDestination 的系统标题栏出标题、系统/栈出返回；
  // 既有页面仍自带顶栏，继续 hideTitleBar(true)，避免双标题栏。
  .title(routeTitleOf(name))
  .hideTitleBar(!routeUsesSystemTitleBar(name))
  .onBackPressed(() => {
    if (name === ROUTE_SETTINGS) {
      return ConfigHost.handleBack();
    }
    // 单一栈：页面不持有 NavPathStack，「回上级目录 / 回总览」由页面注册的闸门接管一次
    return MainNavBackGate.handle(name);
  })
}

/**
 * 应用壳。上游：ui/main/MainActivity.kt（导航宿主与启动）
 *
 * 单一 Navigation 路由栈：
 *   - 栈根是主界面（MainScreen：5 个 Tab，见 MainDestination.ets）
 *   - 各功能页压在同一栈上（书源管理、搜书、替换净化、TXT 目录规则、书籍详情、阅读页、设置、备份恢复…）
 *   - 系统返回由 Navigation 自己回退栈顶；栈空时退出应用
 *
 * 启动序列沿用旧单页：初始化数据库/仓储（AppModule.init）→ 读阅读设置 → 同步主题。
 * 原来 pages/Index.ets 里那堆 if/else 覆盖层与它们的业务逻辑，按上游归属搬到了
 * ui/main/bookshelf、ui/main/routes、ui/main/my 下。
 */
@Entry
@Component
struct Index {
  @StorageProp('md3.revision') kitRevision: number = 0;
  private pageStack: NavPathStack = new NavPathStack();
  @State booted: boolean = false;
  @State bootError: string = '';

  aboutToAppear(): void {
    // 书架布局/排序的持久化注册必须早于书架组件挂载（BookshelfRouteScreen 用 @StorageLink 取）
    PersistentStorage.persistProp('shelfLayout', 0);
    // 排序键用上游 bookSort 取值（0 进度时间 / 1 最新章节 / 2 书名 / 3 order / 4 双时间 / 5 作者 / 6 加入时间），
    // 另加方向键（上游 bookshelfSortOrder：0 升序 / 1 降序）。
    // 旧键 shelfSort（0 阅读时间 / 1 书名 / 2 添加时间 / 3 作者 / 4 手动）已删除：两个旧屏迁到新键后全仓零引用。
    // 设备上已落盘的 <string key="shelfSort"> 不会被 PersistentStorage 自动清掉，但它没有读者，
    // 只在清数据 / 卸载时消失，不影响任何行为。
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
      this.bootError = '初始化失败：未获取到应用上下文';
      AppToast.show(this.bootError);
      return;
    }
    try {
      // 设置系统就绪先于任何设置读取（上游 App.onCreate 首行的等价物，见 entryability/AppConfigBootstrap.ets）
      await AppConfigBootstrap.ready(host as common.UIAbilityContext);
      await AppModule.init(host as common.UIAbilityContext);
      const config = await AppModule.settings.loadReadConfig();
      MainNavigator.publishReadTheme(config.theme);
      // 字号倍数：EntryAbility.onCreate 里已发布过一次，这里再发布一次兜底
      // （AppStorage 写入与 UI 首帧的先后顺序不保证；同值重复发布是幂等的）
      MainNavigator.applyPersistedFontScale();
      this.booted = true;
    } catch (err) {
      Logger.error('initServices failed: ' + (err as Error).message + '\n' + (err as Error).stack);
      this.bootError = '初始化失败，请重启应用';
      AppToast.show(this.bootError);
    }
  }

  build() {
    Navigation(this.pageStack) {
      if (this.booted) {
        MainScreen()
      } else {
        Column({ space: 12 }) {
          if (this.bootError.length === 0) {
            LoadingProgress()
              .width(40)
              .height(40)
              .color(KitTheme.scheme(this.kitRevision).primary)
            Text('正在初始化…')
              .fontSize(13)
              .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
          } else {
            Text(this.bootError)
              .fontSize(15)
              .fontColor(HosColors.warning)
              .textAlign(TextAlign.Center)
              .padding({ left: 32, right: 32 })
          }
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor(KitTheme.scheme(this.kitRevision).background)
      }
    }
    .hideTitleBar(true)
    .mode(NavigationMode.Stack)
    .navDestination(mainNavDestinationBuilder)
    .backgroundColor(KitTheme.scheme(this.kitRevision).background)
    .width('100%')
    .height('100%')
  }
}