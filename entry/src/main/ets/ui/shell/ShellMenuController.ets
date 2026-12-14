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
   * 书架顶栏键序（2026-12-13 用户复测反馈 3.26.49：顶栏改回图标形态 = 2 图标）。
   * 'open_shelf_search' = 搜索图标（点击 → 全局搜索二级页 ROUTE_SEARCH，L2 push）；
   * 'open_shelf_menu' = 功能菜单图标（⋮，pages/Index.ets 挂 openMenu 自定义菜单）。
   */
  static readonly BOOKSHELF_BAR_KEYS: string[] = [
    'open_shelf_search', 'open_shelf_menu'
  ];
  /**
   * 书架功能菜单键序（2026-12-13 用户复测反馈：瘦身为 3 项 = 导入/标签管理/批量管理；
   * 导入按上游语义拆本地/远程两项）。2026-12-14 路由缺口修复（#183/#242）：
   * 'open_tag_rules' = 标签管理（push ROUTE_HIGHLIGHT_TAG_RULE → HighlightTagRuleScreen
   * tags+rules 双分区页，MainNavKey.ets:121 / MainNavGraph.ets:703 注册链已有）；
   * 'open_manage' 键语义迁移 = 批量管理（push ROUTE_BOOK_MANAGE → BookshelfManageScreen，
   * 上游 MenuAction.manage 语义）。5 键 = 导入本地/导入远程/标签管理/批量管理/选择模式。
   * 分组/排序/备份/替换净化/TXT 分章/搜书/书源管理/Web 服务/检查更新/布局/缓存管理等旧键
   * 全部移出书架键面（TagStrip 行尾 ⋮ 同步删除）；其余 dispatch 分支与 menuTitle
   * 保留供其它屏复用（键面零渲染）。
   */
  static readonly BOOKSHELF_MORE_KEYS: string[] = [
    'open_import_local', 'open_import_remote', 'open_tag_rules', 'open_manage', 'toggle_edit_mode'
  ];
  /**
   * 发现页签的菜单键序（HdsNavigation.titleBar menu 内容；裁决 2：语境化入口）。
   * 'open_explore_search' = 搜索图标（2026-12-13 用户令①：搜索入口上收顶栏，
   * 图标接线在 pages/Index.ets；点击经 invokeFind → FindScreen 路由 push ROUTE_SEARCH）。
   * 'open_explore_batch' = 批量管理（#282；原 'open_explore_source_manage' 书源管理入口
   * 已随 issue #281 页面移除删除，批量模式为发现页承接管理页职责的入口）。
   * 'open_explore_import_source' = 导入书源（#296）：上游导入入口在书源列表页 ⋮ 下拉
   * （BookSourceScreen.kt:533-553 本地/二维码/网址三项），管理页移除后入口回归发现页 ⋮。
   */
  static readonly FIND_MENU_KEYS: string[] = ['open_explore_search', 'open_explore_batch', 'open_explore_import_source'];
  /**
   * 订阅页签的菜单键序（加订阅 = 新建/导入，不加全局「+」）。
   * 'open_rss_search' = 搜索图标（2026-12-13 用户令①，同上收顶栏，L2 push）；'open_rss_sources'
   * = 订阅源管理（主体改 Web 网页形态后的源列表入口，等价旧首屏列表）。
   */
  static readonly SUBSCRIBE_MENU_KEYS: string[] =
    ['open_rss_search', 'open_rss_edit', 'open_rss_import', 'open_rss_favorites', 'open_rss_sources'];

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
    if (menuKey === 'open_shelf_menu') {
      return '更多功能';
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
    if (menuKey === 'open_tag_rules') {
      return '标签管理';
    }
    if (menuKey === 'open_manage') {
      return '批量管理';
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
    if (menuKey === 'open_explore_search') {
      return '搜索';
    }
    if (menuKey === 'open_explore_batch') {
      return '批量管理';
    }
    if (menuKey === 'open_explore_import_source') {
      return '导入书源';
    }
    if (menuKey === 'open_rss_search') {
      return '搜索';
    }
    if (menuKey === 'open_rss_sources') {
      return '订阅源管理';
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
