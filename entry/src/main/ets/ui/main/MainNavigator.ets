import { Logger } from '../../utils/AppLog';
import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { AppConfigStore } from '../../help/config/AppConfigStore';
import { compatDsInt, compatDsString } from '../../help/config/ConfigPrefs';
import { HosFontScale } from '../theme/HosTokens';
import { PreferKey } from '../../constant/PreferKey';

/**
 * 主界面导航器。上游：ui/main/MainNavigator.kt
 *
 * 上游把 NavKey 列表（backStack: MutableList<NavKey>）和 Activity 传进来做导航；
 * ArkTS 的 Navigation 只有一个页面级 NavPathStack，所以这里持有它的引用，
 * 由 pages/Index.ets 在 aboutToAppear 里 bind。
 *
 * AppStorage 键（装饰器只认字面量，故在用到的地方直接写字面量，此处集中说明）：
 *   'readTheme'         number  当前阅读主题（ReadTheme），供各页面取用
 *   'shelfRefreshTick'  number  书架需要重读库的信号（备份恢复、详情页改书、退出阅读）
 *   'sourcesRefreshTick' number 书源/订阅源列表需要重读库的信号（备份恢复写 book_sources/rssSources 后广播）
 *   'shelfLayout'       number  书架布局（0 网格 / 1 列表），PersistentStorage 持久化
 *   'shelfSortCode'     number  书架排序码（上游 bookSort：0 进度时间 / 1 最新章节 / 2 书名 / 3 order / 4 双时间 / 5 作者 / 6 加入时间），同上
 *   'shelfSortOrder'    number  书架排序方向（上游 bookshelfSortOrder：0 升序 / 1 降序），同上
 *                              旧键 'shelfSort' 已删除（两处旧屏迁到上面两个键），不要再加回来
 */
export class MainNavigator {
  private static stack: NavPathStack | null = null;
  /**
   * 路由参数旁路表。
   *
   * 页面级的 navDestination builder 只声明 (name) 一个入参（SDK 里它被声明成
   * (name: string, param: unknown) => void，ArkTS 侧写不出 unknown，多一个 object 参数
   * 会撞上函数参数逆变检查），所以 push 时把参数存这里，目的地用 routeParam(name) 取回。
   * 前提：同一路由名在栈里同时只有一层 —— 本波次的目的地都满足（详情页/阅读页/搜书/书源编辑
   * 都不会自己再压出同名页）。若将来出现同名两层，需要改成按层传参。
   */
  private static params: Map<string, object> = new Map<string, object>();

  /** 页面挂载时绑定页面级导航栈 */
  static bind(stack: NavPathStack): void {
    MainNavigator.stack = stack;
  }

  static unbind(): void {
    MainNavigator.stack = null;
  }

  static isBound(): boolean {
    return MainNavigator.stack !== null;
  }

  static size(): number {
    if (MainNavigator.stack === null) {
      return 0;
    }
    return MainNavigator.stack.size();
  }

  /**
   * 上游 MainNavigator.navigateToRoute(backStack, route, resetToHome)：
   *   - resetToHome 先把栈清回首页（鸿蒙侧的首页是主界面壳本身，即 popToRoot）
   *   - 与栈顶同路由直接忽略，避免连点压出两层一样的页面
   *
   * 上游还有一条「从详情页进阅读页时复用已有阅读会话」的分支（比较 bookUrl 后回退到
   * 那层阅读页）；本移植的阅读页只能从详情页进入、退出即回详情页，没有该会话复用语义，
   * 暂不实现。
   */
  static navigateToRoute(routeName: string, param: object, resetToHome: boolean = false): void {
    const stack: NavPathStack | null = MainNavigator.stack;
    if (stack === null) {
      Logger.error('MainNavigator.navigateToRoute: 导航栈未绑定，忽略 ' + routeName);
      return;
    }
    if (resetToHome) {
      stack.clear();
    }
    const names: string[] = stack.getAllPathName();
    if (names.length > 0 && names[names.length - 1] === routeName) {
      return;
    }
    MainNavigator.params.set(routeName, param);
    stack.pushPathByName(routeName, param);
  }

  /** 取回 navigateToRoute 时为该路由存下的参数；没存过返回空对象 */
  static routeParam(routeName: string): object {
    const param: object | undefined = MainNavigator.params.get(routeName);
    if (param === undefined) {
      return new Object();
    }
    return param;
  }

  /**
   * 上游 MainNavigator.navigateBack：栈里还有页面就退一层，退到根返回 false
   * （由调用方决定是否退出应用）。
   */
  static navigateBack(): boolean {
    const stack: NavPathStack | null = MainNavigator.stack;
    if (stack === null) {
      return false;
    }
    if (stack.size() > 0) {
      stack.pop();
      return true;
    }
    return false;
  }

  static popToRoot(): void {
    const stack: NavPathStack | null = MainNavigator.stack;
    if (stack !== null) {
      stack.clear();
    }
  }

  /** 通知书架重读库（等价上游的 FlowEventBus 刷新事件） */
  static requestShelfRefresh(): void {
    const tick: number | undefined = AppStorage.get<number>('shelfRefreshTick');
    AppStorage.setOrCreate<number>('shelfRefreshTick', (tick === undefined ? 0 : tick) + 1);
  }

  /** 通知发现/订阅页签重读书源与订阅源（上游 Restore 后 ViewModel 刷新的等价事件；issue #190） */
  static requestSourcesRefresh(): void {
    const tick: number | undefined = AppStorage.get<number>('sourcesRefreshTick');
    AppStorage.setOrCreate<number>('sourcesRefreshTick', (tick === undefined ? 0 : tick) + 1);
  }

  /** 主题变化后同步给各页面（页面用 @StorageProp('readTheme') 取） */
  static publishReadTheme(theme: number): void {
    AppStorage.setOrCreate<number>('readTheme', theme);
  }

  // ---------------------------------------------------------------------------
  // 应用内字号缩放（上游「字体大小」设置，10 = 1.0 倍）
  //
  // 上游：AppDensity.kt:13-20 resolveAppFontScale -> AppTheme.kt:96-99/:180 LocalDensity.fontScale
  //       （整棵 Compose 树按倍数缩放），同时 AppContextWrapper.kt:16-25 写进 Configuration.fontScale。
  // 本端：倍数发布到 AppStorage['appFontScale']，HosType / WidgetTypography 的 getter 读它
  //       （见 ui/theme 的 HosFontScale 类）。组件加 @StorageProp('appFontScale') 即订阅。
  // ---------------------------------------------------------------------------

  /** 启动时按持久化的 fontScale 发布一次；设置系统未就绪时保持 1.0，不抛错 */
  static applyPersistedFontScale(): void {
    if (!AppConfigStore.initialized) {
      Logger.error('MainNavigator.applyPersistedFontScale: 设置系统未就绪，跳过（字号按 1.0）');
      return;
    }
    try {
      HosFontScale.publish(compatDsInt(AppConfigStore.preferences, PreferKey.fontScale, 10));
    } catch (err) {
      Logger.error('MainNavigator.applyPersistedFontScale failed: ' + (err as Error).message);
    }
  }

  /** 设置页改「字体大小」时发布（10 = 1.0 倍），返回生效倍数 */
  static publishFontScale(setting: number): number {
    return HosFontScale.publish(setting);
  }

  // ---------------------------------------------------------------------------
  // App 外观主题 -> 系统 colorMode（2026-12-01）
  //
  // 为什么需要这段：ui/theme/HosTokens 的令牌全部是 $r('sys.color.*')，它们按**系统
  // Configuration.colorMode** 取 dark 分区还是 base 分区；而设置里的外观项是 themeMode
  // （'0' 跟随系统 / '1' 亮色 / '2' 暗色，见 help/config/settings/AppShellSettings.ets:22），
  // 只写进设置库不会改变系统资源解析结果 —— 用户在设置里选「暗色」而系统是亮色时，
  // HosTokens 系页面仍是亮色值。修法：把 themeMode 直接映射到
  // ApplicationContext.setColorMode；不要往令牌层再叠一层 readTheme 判断
  // （那样每个令牌都要判两个来源）。
  //
  // 注意区分两个「主题」：
  //   themeMode（外观：跟随系统/亮/暗） -> 本段驱动系统 colorMode，影响 sys.color.*
  //   readTheme（ReadTheme 枚举，阅读页主题） -> 只进 AppStorage，与系统资源无关
  // ---------------------------------------------------------------------------

  /** themeMode（'0'/'1'/'2'）-> 系统 ColorMode；读不到或不认识的值按「跟随系统」处理 */
  static colorModeOf(themeMode: string): ConfigurationConstant.ColorMode {
    if (themeMode === '1') {
      return ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
    }
    if (themeMode === '2') {
      return ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    }
    return ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
  }

  /** 把外观主题写进系统 colorMode（sys.color.* 随之切深浅色）；失败只记日志，不影响调用方 */
  static applyThemeMode(context: common.Context, themeMode: string): void {
    try {
      context.getApplicationContext().setColorMode(MainNavigator.colorModeOf(themeMode));
    } catch (err) {
      Logger.error('MainNavigator.applyThemeMode failed: ' + (err as Error).message);
    }
  }

  /**
   * 启动时按持久化的 themeMode 应用一次。
   * 前提是设置系统已 init（EntryAbility.onCreate 里 await AppConfigBootstrap.ready 之后调）；
   * 未就绪时直接返回，保持启动时的「跟随系统」，不抛错。
   */
  static applyPersistedThemeMode(context: common.Context): void {
    if (!AppConfigStore.initialized) {
      Logger.error('MainNavigator.applyPersistedThemeMode: 设置系统未就绪，跳过（保持跟随系统）');
      return;
    }
    try {
      const themeMode: string = compatDsString(AppConfigStore.preferences, PreferKey.themeMode, '0');
      MainNavigator.applyThemeMode(context, themeMode);
    } catch (err) {
      Logger.error('MainNavigator.applyPersistedThemeMode failed: ' + (err as Error).message);
    }
  }
}
