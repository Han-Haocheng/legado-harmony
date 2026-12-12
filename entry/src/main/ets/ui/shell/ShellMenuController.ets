/**
 * 页签菜单接线器（W2，issue #172）：页签屏把自己的菜单动作注册到这里，
 * HdsNavigation.titleBar 的 menu 项（pages/Index.ets 按 shellTab/shellMenuKeys 构建）
 * 点下时经 invokeBookshelf 转回页内 dispatch。导航类动作不走这里（MainShell 直接接）。
 */
export type BookshelfMenuHandler = (menuKey: string) => void;

/** 页签菜单处理器（W2 批 B：发现/订阅页签复用书架的注册-分发形态） */
export type TabMenuHandler = (menuKey: string) => void;

export class ShellMenuController {
  /** 书架页签的菜单键序（HdsNavigation.titleBar menu 内容） */
  static readonly BOOKSHELF_MENU_KEYS: string[] = [
    'open_import_local', 'open_import_remote', 'open_group_sheet', 'open_sort_sheet',
    'toggle_layout', 'open_manage', 'open_backup', 'open_replace_rules',
    'open_txt_toc_rule', 'open_source_search', 'open_source_manage', 'open_web_service'
  ];
  /** 发现页签的菜单键序（HdsNavigation.titleBar menu 内容；裁决 2：语境化入口） */
  static readonly FIND_MENU_KEYS: string[] = ['open_explore_source_manage'];
  /** 订阅页签的菜单键序（加订阅 = 新建/导入，不加全局「+」） */
  static readonly SUBSCRIBE_MENU_KEYS: string[] = ['open_rss_edit', 'open_rss_import', 'open_rss_favorites'];

  private static bookshelfHandler: BookshelfMenuHandler | null = null;
  private static findHandler: TabMenuHandler | null = null;
  private static subscribeHandler: TabMenuHandler | null = null;

  static setBookshelfHandler(handler: BookshelfMenuHandler): void {
    ShellMenuController.bookshelfHandler = handler;
  }

  static clearBookshelfHandler(): void {
    ShellMenuController.bookshelfHandler = null;
  }

  static invokeBookshelf(menuKey: string): void {
    const handler = ShellMenuController.bookshelfHandler;
    if (handler === null) {
      return;
    }
    handler(menuKey);
  }

  static setFindHandler(handler: TabMenuHandler): void {
    ShellMenuController.findHandler = handler;
  }

  static clearFindHandler(): void {
    ShellMenuController.findHandler = null;
  }

  static invokeFind(menuKey: string): void {
    const handler = ShellMenuController.findHandler;
    if (handler === null) {
      return;
    }
    handler(menuKey);
  }

  static setSubscribeHandler(handler: TabMenuHandler): void {
    ShellMenuController.subscribeHandler = handler;
  }

  static clearSubscribeHandler(): void {
    ShellMenuController.subscribeHandler = null;
  }

  static invokeSubscribe(menuKey: string): void {
    const handler = ShellMenuController.subscribeHandler;
    if (handler === null) {
      return;
    }
    handler(menuKey);
  }
}
