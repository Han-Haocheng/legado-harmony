/**
 * 阅读菜单动作 ID / 文案 / 图标 / 几何常量表 —— ReaderShell.onMenuAction 的单一事实源。
 *
 * 上游对照：ui/book/read/ReadMenuActionDefs.kt（动作三元组）与 ReadBookMenuBarBottom.kt
 * 的按钮行与滑杆区间；上游 ReadBookConfig.menuIconShowText 默认 true，本端以文字标签为主形态。
 * 图标只用仓内已验证可用的 sys.symbol（AppIcons.ets 同款）。
 * 新增动作 = 先加 ID，再在消费点补分支：文本芯 = ReaderView.onMenuAction（经 ReaderView.onBottomActionSeqChange 转投），
 * 漫画芯 = MangaReaderView.onBottomActionSeqChange（#433 C5 起），视频芯 = VideoPlayerScreen.onBottomActionSeqChange
 * （#434 C6 起）；三处缺一即门禁红。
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
  /** #431 C3 下栏「书籍信息」底栏入口：打开统一 BookSheet（默认标签=上次选中）——
   * 与 C2 上栏尾入口同一条底栏、同一行为（issue #420 §六） */
  static readonly BOOK_SHEET = 'menu_action_book_sheet';
  /** #433 C5：漫画下栏行2「缩放」（落既有缩放动作 MangaReaderView.toggleZoom：1x ↔ 2.5x）；
   *  「目录」「设置」复用 TOC / INTERFACE —— 用户原令「界面设置（按类型不同：文本、图片、视频）」是同一按钮换内容，不新起第二份。 */
  static readonly MANGA_ZOOM = 'menu_action_manga_zoom';
  /** #433 C5：漫画上栏尾入口（原 MangaReaderView.topBar 右侧入口迁入共用 HdsNavigation 标题栏）；
   *  「自动」复用 AUTO_READ。 */
  static readonly MANGA_SOURCE = 'menu_action_manga_source';
  static readonly MANGA_CACHE = 'menu_action_manga_cache';
  static readonly REFRESH_TOC = 'menu_action_refresh_toc';
  static readonly REPLACE = 'menu_action_replace';
  static readonly SOURCE_EDIT = 'menu_action_source_edit';
  static readonly NIGHT = 'menu_action_night';
  static readonly SETTINGS = 'menu_action_settings';
  /** #434 C6：视频下栏行2「全屏」——落既有播放控制 VideoController.requestFullscreen / exitFullscreen
   *  （SDK component/video.d.ts:540 / :550，@since 7；SDK 说明：组件自带全屏只把视频内容设为全屏并显示默认控制器）。
   *  新增 ID 的理由：仓内此前零全屏动作（全树 grep 全屏|fullscreen 只命中设置项文案与无关注释），
   *  与 TOC / INTERFACE 等既有动作不同域，无既有 ID 可复用。 */
  static readonly VIDEO_FULLSCREEN = 'menu_action_video_fullscreen';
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
  static readonly AUTO_READ_TICK = 'reader_action_auto_read_tick';
  static readonly REFRESH_TOC_DONE = 'reader_action_refresh_toc_done';
  /** #434 C6：视频下栏行1 左键「播放/暂停」——落既有 VideoPlayerScreen.togglePlay
   *  （VideoController.start / pause）。与翻页同属行1 动作域，故登记在 ReaderActionId（文案共用 MENU_LABELS）。 */
  static readonly VIDEO_PLAY_PAUSE = 'reader_action_video_play_pause';
}

/** #431 C3：下栏命令的壳→芯单槽投递（seq 触发 + 载荷单槽，芯只消费一次）。
 *  定式抄 ui/widget/components/SearchableSetting.ets:65 / :85-104（@StorageLink seq + 静态单槽：
 *  seq 自增触发 @Watch，芯在回调里取载荷），避免「载荷 @Prop + tick @Prop」两路更新的次序风险。
 *  UI 单线程，不存在并发取用。
 *  #433 C5 起通道同时承载漫画上栏尾入口（自动/换源/缓存）与下栏行1/行2 命令；芯侧消费点各一份（ReaderView / MangaReaderView）。 */
export class ReaderBottomActionJump {
  private static pending: string = '';

  static push(actionId: string): void {
    ReaderBottomActionJump.pending = actionId;
  }

  /** 取走并清空：返回空串 = 本次没有待执行命令（重复触发不再执行）。 */
  static take(): string {
    const actionId: string = ReaderBottomActionJump.pending;
    ReaderBottomActionJump.pending = '';
    return actionId;
  }
}

/** 「书籍信息底栏入口」文案的唯一真源（C2 上栏尾入口与 C3 下栏入口同一条底栏、同文案）。 */
export const MENU_LABEL_BOOK_SHEET: string = '书籍信息';

/** #434 C6 视频档按 #424 §四最终版式的分叉文案（同一动作按形态换文案，文案仍只在本表定义）：
 *  「速度」= 视频档的界面设置入口（复用 INTERFACE ID，落既有 VideoSettingsPanel）；
 *  「暂停」= 行1 播放键的播放中态。 */
export const MENU_LABEL_VIDEO_SPEED: string = '速度';
export const MENU_LABEL_VIDEO_PAUSE: string = '暂停';

/** 菜单/下栏命令文案（上游 stringResource 的本端字符串）。 */
export const MENU_LABELS: Map<string, string> = new Map<string, string>([
  [ReaderMenuActionId.TOC, '目录'],
  [ReaderMenuActionId.BOOKMARK, '书签'],
  [ReaderMenuActionId.MARKING, '笔记'],
  // #431 C3：搜索/界面/朗读三项文案按用户原令（#420 §〇 下栏行2）统一为「全文搜索 / 界面设置 / 朗读界面」，
  // 唯一真源仍是本表（下栏与菜单面板都读这里，不另起一份文案）
  [ReaderMenuActionId.SEARCH, '全文搜索'],
  [ReaderMenuActionId.INTERFACE, '界面设置'],
  [ReaderMenuActionId.BRIGHTNESS, '亮度'],
  [ReaderMenuActionId.READ_ALOUD, '朗读界面'],
  [ReaderMenuActionId.AUTO_READ, '自动翻页'],
  [ReaderMenuActionId.BOOK_SHEET, MENU_LABEL_BOOK_SHEET],
  [ReaderMenuActionId.REFRESH_TOC, '刷新目录'],
  [ReaderMenuActionId.REPLACE, '替换净化'],
  [ReaderMenuActionId.SOURCE_EDIT, '编辑书源'],
  [ReaderMenuActionId.NIGHT, '夜间'],
  [ReaderMenuActionId.SETTINGS, '更多设置'],
  // #434 C6 视频形态行2：
  //   「目录」复用 TOC 文案、「速度」见 MENU_LABEL_VIDEO_SPEED（复用 INTERFACE）、「全屏」为新增 ID
  [ReaderMenuActionId.VIDEO_FULLSCREEN, '全屏'],
  // #433 C5 漫画形态三入口文案（下栏行2 的「缩放」+ 上栏尾入口的「换源」「缓存」；
  // 目录/设置复用 TOC / INTERFACE 的既有文案，自动复用 AUTO_READ）
  [ReaderMenuActionId.MANGA_ZOOM, '缩放'],
  [ReaderMenuActionId.MANGA_SOURCE, '换源'],
  [ReaderMenuActionId.MANGA_CACHE, '缓存'],
  // #431 C3 下栏行1 的翻页文案（键是 ReaderActionId，与上列菜单动作 ID 不同域，共用本表以免起第二份文案）
  [ReaderActionId.PREV_PAGE, '上一页'],
  [ReaderActionId.NEXT_PAGE, '下一页'],
  // #434 C6 视频档行1 左键基文案（播放中态见 MENU_LABEL_VIDEO_PAUSE）
  [ReaderActionId.VIDEO_PLAY_PAUSE, '播放']
]);

/** 动作 ID → 文案（MENU_LABELS 的唯一取用出口；各处不再各写一遍 undefined 兜底）。 */
export function menuLabelOf(actionId: string): string {
  const label: string | undefined = MENU_LABELS.get(actionId);
  return label !== undefined ? label : actionId;
}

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
