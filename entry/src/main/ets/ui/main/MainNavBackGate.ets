/**
 * 页内返回闸门（单一 Navigation 栈下页面不持有 NavPathStack）。
 *
 * 页面在自己的层级里能"吃掉"一次系统返回时注册，例如：
 *   - 文件管理：当前不在根目录 → 回上级目录；
 *   - 书签：当前在「某本书明细」→ 回总览。
 * 寄存器绑定 route，避免上一个页面的残留处理器被新页面误用；返回 false 表示交给系统弹栈。
 *
 * 单独成文件而不是塞进 MainNavGraph.ets：页面要 import 它，而 MainNavGraph 要 import 页面，
 * 放同一文件会形成循环依赖。
 */
export type MainNavBackHandler = () => boolean;

export class MainNavBackGate {
  private static route: string = '';
  private static handler: MainNavBackHandler | null = null;

  static register(route: string, handler: MainNavBackHandler): void {
    MainNavBackGate.route = route;
    MainNavBackGate.handler = handler;
  }

  static clear(route: string): void {
    if (MainNavBackGate.route === route) {
      MainNavBackGate.route = '';
      MainNavBackGate.handler = null;
    }
  }

  static handle(route: string): boolean {
    const handler: MainNavBackHandler | null = MainNavBackGate.handler;
    if (MainNavBackGate.route !== route || handler === null) {
      return false;
    }
    return handler();
  }
}
