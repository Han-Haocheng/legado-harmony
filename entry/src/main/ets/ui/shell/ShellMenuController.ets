/**
 * 页签菜单接线器（W2，issue #172）：页签屏把自己的菜单动作注册到这里，
 * HdsNavigation.titleBar 的 menu 项（pages/Index.ets 按 shellTab/shellMenuKeys 构建）
 * 点下时经 invokeBookshelf 转回页内 dispatch。导航类动作不走这里（MainShell 直接接）。
 */
export type BookshelfMenuHandler = (menuKey: string) => void;

export class ShellMenuController {
  /** 书架页签的菜单键序（HdsNavigation.titleBar menu 内容） */
  static readonly BOOKSHELF_MENU_KEYS: string[] = [
    'open_import_local', 'open_import_remote', 'open_group_sheet', 'open_sort_sheet',
    'toggle_layout', 'open_manage', 'open_backup', 'open_replace_rules',
    'open_txt_toc_rule', 'open_source_search', 'open_source_manage', 'open_web_service'
  ];
  private static bookshelfHandler: BookshelfMenuHandler | null = null;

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
}
