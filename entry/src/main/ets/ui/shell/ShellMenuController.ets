/**
 * 页签菜单接线器（W2，issue #172）：页签屏把自己的菜单动作注册到这里，
 * HdsNavigation.titleBar 的 menu 项（pages/Index.ets 按 shellTab/shellMenuKeys 构建）
 * 点下时经 invokeBookshelf 转回页内 dispatch。导航类动作不走这里（MainShell 直接接）。
 */
export type BookshelfMenuHandler = (menuKey: string) => void;

/** 页签菜单处理器（W2 批 B：发现/订阅页签复用书架的注册-分发形态） */
export type TabMenuHandler = (menuKey: string) => void;

export class ShellMenuController {
  /**
   * 书架顶栏键序（规格 v2 §2.1 三键 搜索/布局/下载；issue #200 裁定：第三键=缓存管理
   * 直达，「下载」入口落在缓存管理页；检查更新单入口在 ⋮，不进顶栏）。
   * 'open_shelf_search' 即输即滤（内联筛选条）。
   */
  static readonly BOOKSHELF_BAR_KEYS: string[] = [
    'open_shelf_search', 'toggle_layout', 'open_cache_manage'
  ];
  /**
   * 书架第二栏行尾「⋮」菜单键序（#183 规格书架节：更多菜单下沉第二栏）。
   * 键 = 旧 12 键顶栏菜单 − toggle_layout（挪顶栏）+ open_check_updates，共 12 键；
   * open_group_sheet 恢复键面（issue #200：原 #187 移出后 dispatch 分支成死码，
   * 现与 TagStrip「+」构成双入口）。dispatch 面零缩：所有键仍经 invokeBookshelf 转回页内。
   */
  static readonly BOOKSHELF_MORE_KEYS: string[] = [
    'open_import_local', 'open_import_remote', 'open_group_sheet', 'open_sort_sheet',
    'open_manage', 'open_backup', 'open_replace_rules', 'open_txt_toc_rule',
    'open_source_search', 'open_source_manage', 'open_web_service', 'open_check_updates'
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

  /**
   * 菜单键 → 文案（#183 W2-v2 单源：pages/Index.ets 顶栏与 TagStrip 行尾菜单都从这里取，
   * 禁止两处各写一份）。键序表里出现而这里没有的键原样返回键名。
   */
  static menuTitle(menuKey: string): string {
    if (menuKey === 'shell_my_settings') {
      return '设置';
    }
    if (menuKey === 'toggle_edit_mode') {
      return '选择模式';
    }
    if (menuKey === 'open_shelf_search') {
      return '搜索';
    }
    if (menuKey === 'open_check_updates') {
      return '检查更新';
    }
    if (menuKey === 'open_cache_manage') {
      return '缓存管理';
    }
    if (menuKey === 'open_import_local') {
      return '导入本地书籍';
    }
    if (menuKey === 'open_import_remote') {
      return '导入远程书籍';
    }
    if (menuKey === 'open_group_sheet') {
      return '新建分组';
    }
    if (menuKey === 'open_sort_sheet') {
      return '排序方式';
    }
    if (menuKey === 'toggle_layout') {
      return '切换布局';
    }
    if (menuKey === 'open_manage') {
      return '标签管理';
    }
    if (menuKey === 'open_backup') {
      return '备份与恢复';
    }
    if (menuKey === 'open_replace_rules') {
      return '替换净化';
    }
    if (menuKey === 'open_txt_toc_rule') {
      return 'TXT 分章规则';
    }
    if (menuKey === 'open_source_search') {
      return '搜书';
    }
    if (menuKey === 'open_source_manage') {
      return '书源管理';
    }
    if (menuKey === 'open_web_service') {
      return 'Web 服务';
    }
    if (menuKey === 'open_explore_source_manage') {
      return '书源管理';
    }
    if (menuKey === 'open_rss_edit') {
      return '新建订阅源';
    }
    if (menuKey === 'open_rss_import') {
      return '导入订阅源';
    }
    if (menuKey === 'open_rss_favorites') {
      return '我的收藏';
    }
    return menuKey;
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
