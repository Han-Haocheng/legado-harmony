/**
 * 阅读菜单动作 ID / 文案 / 图标 / 几何常量表 —— ReaderShell.onMenuAction 的单一事实源。
 *
 * 上游对照：ui/book/read/ReadMenuActionDefs.kt（动作三元组）与 ReadBookMenuBarBottom.kt
 * 的按钮行与滑杆区间；上游 ReadBookConfig.menuIconShowText 默认 true，本端以文字标签为主形态。
 * 图标只用仓内已验证可用的 sys.symbol（AppIcons.ets 同款）。
 * 新增动作 = 先加 ID，再在 ReaderShell.onMenuAction 补分支，两处缺一即门禁红。
 */

/** 底部四动作（顺序 = 上游 MenuBottomBar：目录 / 界面 / 亮度 / 朗读）。 */
export class ReaderMenuActionId {
  static readonly TOC = 'menu_action_toc';
  static readonly BOOKMARK = 'menu_action_bookmark';
  static readonly MARKING = 'menu_action_marking';
  static readonly SEARCH = 'menu_action_search';
  static readonly INTERFACE = 'menu_action_interface';
  static readonly BRIGHTNESS = 'menu_action_brightness';
  static readonly READ_ALOUD = 'menu_action_read_aloud';
  static readonly AUTO_READ = 'menu_action_auto_read';
  static readonly REFRESH_TOC = 'menu_action_refresh_toc';
  static readonly REPLACE = 'menu_action_replace';
  static readonly SOURCE_EDIT = 'menu_action_source_edit';
  static readonly NIGHT = 'menu_action_night';
  static readonly SETTINGS = 'menu_action_settings';
  static readonly PREV_CHAPTER = 'menu_action_prev_chapter';
  static readonly NEXT_CHAPTER = 'menu_action_next_chapter';
}

/** ReaderShell.onReaderPanel 的既有面板桥 ID（ReaderView 五面板 + 设置）。 */
export class ReaderPanelId {
  static readonly TOC = 'panel_toc';
  static readonly SEARCH = 'panel_search';
  static readonly BOOKMARK = 'panel_bookmark';
  static readonly MARKING = 'panel_marking';
  static readonly SETTINGS = 'panel_settings';
  static readonly INTERFACE = 'panel_interface';
}

/** ReaderShell.onReaderAction 的动作 ID（菜单驱动的翻页/换章/自动翻页/刷新完成）。 */
export class ReaderActionId {
  static readonly PREV_PAGE = 'reader_action_prev_page';
  static readonly NEXT_PAGE = 'reader_action_next_page';
  static readonly PREV_CHAPTER = 'reader_action_prev_chapter';
  static readonly NEXT_CHAPTER = 'reader_action_next_chapter';
  static readonly AUTO_READ_TICK = 'reader_action_auto_read_tick';
  static readonly REFRESH_TOC_DONE = 'reader_action_refresh_toc_done';
}

/** 菜单动作显示文案（上游 stringResource 的本端字符串）。 */
export const MENU_LABELS: Map<string, string> = new Map<string, string>([
  [ReaderMenuActionId.TOC, '目录'],
  [ReaderMenuActionId.BOOKMARK, '书签'],
  [ReaderMenuActionId.MARKING, '笔记'],
  [ReaderMenuActionId.SEARCH, '搜索'],
  [ReaderMenuActionId.INTERFACE, '界面'],
  [ReaderMenuActionId.BRIGHTNESS, '亮度'],
  [ReaderMenuActionId.READ_ALOUD, '朗读'],
  [ReaderMenuActionId.AUTO_READ, '自动翻页'],
  [ReaderMenuActionId.REFRESH_TOC, '刷新目录'],
  [ReaderMenuActionId.REPLACE, '替换净化'],
  [ReaderMenuActionId.SOURCE_EDIT, '编辑书源'],
  [ReaderMenuActionId.NIGHT, '夜间'],
  [ReaderMenuActionId.SETTINGS, '更多设置'],
  [ReaderMenuActionId.PREV_CHAPTER, '上一章'],
  [ReaderMenuActionId.NEXT_CHAPTER, '下一章'],
]);

/** 朗读态文案（上游 ReadBookScreen.kt 1553 段）。 */
export const MENU_ALOUD_STATUS_PLAYING = '正在朗读';
export const MENU_ALOUD_STATUS_PAUSED = '已暂停';
export const MENU_ALOUD_STATUS_IDLE = '未在朗读';
export const MENU_ALOUD_UNAVAILABLE_PREFIX = '朗读不可用：';

/** 亮度（上游 BrightnessBar 1..100，auto 时滑杆禁用）。 */
export const MENU_BRIGHTNESS_MIN = 1;
export const MENU_BRIGHTNESS_MAX = 100;
export const MENU_BRIGHTNESS_AUTO_ON = '已跟随系统';
export const MENU_BRIGHTNESS_AUTO_OFF = '手动';

/** 自动翻页（上游 autoReadSpeed 1..10，数值越大翻得越快）。 */
export const MENU_AUTO_READ_MIN = 1;
export const MENU_AUTO_READ_MAX = 10;
export const MENU_AUTO_READ_ACTIVE = '自动翻页中';
export const MENU_AUTO_READ_INACTIVE = '已停止';

/** 菜单几何（HosTokens 官方档位；HosSizes.touchTarget=40）。 */
export const MENU_BAR_ROW_HEIGHT = 48;
export const MENU_BAR_SIDE = 24;
export const MENU_ICON_SIZE = 24;
export const MENU_TOUCH_TARGET = 40;
export const MENU_BAR_RADIUS = 16;
export const MENU_SHEET_HEIGHT = 420;
export const MENU_Z_INDEX_BAR = 90;
export const MENU_Z_INDEX_SHEET = 91;
export const MENU_SCRIM_OPACITY = 0.4;
