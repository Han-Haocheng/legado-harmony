import { Logger } from '../../utils/AppLog';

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

  /** 主题变化后同步给各页面（页面用 @StorageProp('readTheme') 取） */
  static publishReadTheme(theme: number): void {
    AppStorage.setOrCreate<number>('readTheme', theme);
  }
}
