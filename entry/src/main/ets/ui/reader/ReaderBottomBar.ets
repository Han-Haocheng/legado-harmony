/**
 * 阅读下栏：两行命令栏（issue #431 C3；口径见 issue #420 §〇 用户原令与 §三 HDS 映射）。
 *
 * 文本形态版式（用户原令逐字）：
 *   行1 = 上一页 | 章节进度 | 下一页
 *   行2 = 书籍信息底栏入口 | 自动翻页 | 朗读界面 | 全文搜索 | 界面设置
 *
 * 分叉协议（issue #431 卡面）：按内容类型分叉，判据 = constant/BookType.ets 的 text / image / video 位
 * （BookType.ets:8 / :16 / :14）。text 形态由 C3 实现；manga 的行2 动作表由 C5(#433) 填充
 * （#424 §四 图片档：目录 / 缩放 / 设置）；video 的行1/行2 由 C6(#434) 填充
 * （#424 §四 视频档：行1 播放/暂停 / 进度；行2 目录 / 速度 / 全屏）。
 * 「界面设置」按类型的差异（#420 §五）属本分叉的一部分，不另开分叉位。
 *
 * 为什么下栏是自研容器、HDS 材质「不可挂」（#420 §三/§四 取证）：
 *   - HdsActionBar 只能承载单行图标按钮组（@hms.hds.HdsActionBar.d.ets primaryButton:32 / startButtons:62
 *     / endButtons:72 / isExpand:93；仓内同一结论见 ui/common/BookSheet.ets:339-340「HDS 侧只有图标型
 *     HdsActionBar，ActionBarButtonOptions 仅 baseIcon/altIcon，无文案钮」），装不下两行命令栏；
 *   - HdsTabs + HdsTabsFloatingStyle 语义是页签栏（@hms.hds.hdsBaseComponent.d.ets:5380 / :5688），不是命令栏；
 *   - hdsMaterial 的 SystemMaterialParams 只挂在 TitleBarStyleOptions(:1455) 与 HdsTabsFloatingStyle(:5453)，
 *     自研容器没有可挂字段（仓内唯一用法 ui/main/FloatingTabBar.ets:1 / :50）；官方对「底部命令栏」无设计页
 *     → 两行栏高度/间距取值「未查到」。
 * 结论：容器自研；外观取阅读主题色板 AppTheme.colorsOf(theme)——其内部即 HosColors 的 sys.color 字色令牌
 * （view/Theme.ets:1-6 / :19-23）；几何取 ReaderMenuDefs 既有常量（行高 48 / 触控热区 40 / 栏圆角 16）。
 *
 * 几何：栏高 = READER_CHROME_BOTTOM_BAR_HEIGHT（2 × MENU_BAR_ROW_HEIGHT，由 ReaderChrome 导出，
 * 与壳的让位高度同源，避免两处各写一个数）。不加行间分割线：2 × 48 与让位严格对齐，Divider 会多出 0.5vp。
 *
 * 动作口径（不新造第二套实现）：行1 走 ReaderActionId（文本/漫画 = PREV_PAGE / NEXT_PAGE 翻页，视频 = VIDEO_PLAY_PAUSE
 * 播放控制），行2 走 ReaderMenuActionId 既有动作 ID；各入口落到的既有行为逐条写在 row1()/row2Actions() 注释里。
 */
import { BookType } from '../../constant/BookType';
import { ReadTheme } from '../../common/Constants';
import { AppTheme, ThemeColors } from '../../view/Theme';
import { READER_CHROME_BOTTOM_BAR_HEIGHT } from './ReaderChrome';
import {
  ReaderMenuActionId,
  ReaderActionId,
  menuLabelOf,
  MENU_BAR_ROW_HEIGHT,
  MENU_BAR_SIDE,
  MENU_BAR_RADIUS,
  MENU_TOUCH_TARGET,
  MENU_AUTO_READ_ACTIVE,
  MENU_LABEL_VIDEO_PAUSE,
  MENU_LABEL_VIDEO_SPEED,
} from './ReaderMenuDefs';

/** 三形态（分叉输入，issue #431 卡面）。 */
export class ReaderContentForm {
  static readonly TEXT: string = 'text';
  static readonly MANGA: string = 'manga';
  static readonly VIDEO: string = 'video';
}

/** BookType 位 → 下栏形态：video 位优先（视频播放面与图片/文本互斥），image 位次之，其余按 text。 */
export function contentFormOf(bookType: number): string {
  if ((bookType & BookType.video) !== 0) {
    return ReaderContentForm.VIDEO;
  }
  if ((bookType & BookType.image) !== 0) {
    return ReaderContentForm.MANGA;
  }
  return ReaderContentForm.TEXT;
}

/** UiTest 组件树读数句柄（卡面判据：三形态切换读数 / 行1 进度读数 / 行2 五入口）。 */
export const READER_BOTTOM_BAR_ID = 'reader_bottom_bar';
export const READER_BOTTOM_ROW1_ID = 'reader_bottom_row1';
export const READER_BOTTOM_ROW2_ID = 'reader_bottom_row2';
export const READER_BOTTOM_ROW2_SLOT_ID = 'reader_bottom_row2_slot';
export const READER_BOTTOM_PROGRESS_ID = 'reader_bottom_progress';
export const READER_BOTTOM_PREV_ID = 'reader_bottom_prev_page';
export const READER_BOTTOM_NEXT_ID = 'reader_bottom_next_page';
export const READER_BOTTOM_ENTRY_ID = 'reader_bottom_entry';
export const READER_BOTTOM_AUTO_READ_ID = 'reader_bottom_auto_read';
export const READER_BOTTOM_ALOUD_ID = 'reader_bottom_aloud';
export const READER_BOTTOM_SEARCH_ID = 'reader_bottom_search';
export const READER_BOTTOM_SETTINGS_ID = 'reader_bottom_settings';
/** #433 C5：漫画行2 两个新入口的句柄（目录 / 缩放；设置复用上面的 SETTINGS 句柄） */
export const READER_BOTTOM_CATALOG_ID = 'reader_bottom_catalog';
export const READER_BOTTOM_ZOOM_ID = 'reader_bottom_zoom';
/** #434 C6：视频行1 播放/暂停与行2 全屏的句柄（目录/速度复用上面的 CATALOG / SETTINGS 句柄） */
export const READER_BOTTOM_PLAY_ID = 'reader_bottom_play_pause';
export const READER_BOTTOM_FULLSCREEN_ID = 'reader_bottom_fullscreen';

@Component
export struct ReaderBottomBar {
  /** 分叉输入：ReaderContentForm.TEXT / MANGA / VIDEO（宿主取 contentFormOf(book.type)） */
  @Prop contentForm: string = ReaderContentForm.TEXT;
  /** 行1 中列：章节进度读数（宿主走既有 durIndex / chapterCount 链算出的 progressText） */
  @Prop progressText: string = '';
  /** 行2 自动翻页入口的状态位（既有 autoReadActive @State） */
  @Prop autoReadActive: boolean = false;
  /** #434 C6：视频形态行1 左键状态位（true = 播放中，键面文案取 MENU_LABEL_VIDEO_PAUSE）——
   *  壳从视频芯上行取（VideoPlayerScreen.onBottomStateChange 的 playing）；text/manga 形态不消费，恒 false */
  @Prop videoPlaying: boolean = false;
  /** 阅读主题（ReadTheme.LIGHT / DARK / EYE）——外观取 AppTheme.colorsOf(theme) */
  @Prop theme: number = ReadTheme.LIGHT;
  /** 命令上抛：行1 = ReaderActionId.PREV_PAGE / NEXT_PAGE；行2 = ReaderMenuActionId.*（见表） */
  onAction: (actionId: string) => void = (_actionId: string) => {};

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }

  /**
   * 行2 动作表（按形态分叉的唯一真源）。
   * text 五入口落到的既有行为（宿主 ReaderView.onMenuAction 既有分支，不新造）：
   *   BOOK_SHEET  → openToc()：统一书籍底栏 BookSheet，默认标签=上次选中（默认目录；目录/书籍信息/书签/笔记四页）
   *   AUTO_READ   → 既有自动翻页开关（autoReadActive + startAutoReadTimer / stopAutoReadTimer）
   *   READ_ALOUD  → 既有朗读动作（aloudAvailable 门控 + ReadAloud.play / pause / resume）
   *   SEARCH      → openSearch()：既有书内搜索面板（InBookSearchSheet）
   *   INTERFACE   → sheetType = SHEET_SETTINGS：既有 SettingsSheet 入口（界面设置）
   * manga / video：动作表由 C5(#433) / C6(#434) 填充（三形态行2 均已非空）。
   */
  private row2Actions(): string[] {
    if (this.contentForm === ReaderContentForm.TEXT) {
      return [
        ReaderMenuActionId.BOOK_SHEET,
        ReaderMenuActionId.AUTO_READ,
        ReaderMenuActionId.READ_ALOUD,
        ReaderMenuActionId.SEARCH,
        ReaderMenuActionId.INTERFACE
      ];
    }
    if (this.contentForm === ReaderContentForm.MANGA) {
      // #433 C5（表来源 = #424 §四「图片（漫画）」行2：目录 / 缩放 / 设置）
      //   目录 → 既有目录入口：MangaReaderView.openSheet(MangaReaderSheet.CATALOG) → MangaCatalogView
      //   缩放 → 既有缩放动作：MangaReaderView.toggleZoom（1x ↔ 2.5x，与双击同一条）
      //   设置 → MangaReaderView.openCategory(READING) → MangaSettingsView（本书设置，走既有 onBool/onNumber 回调链）
      //   目录/设置复用 TOC / INTERFACE 两个既有 ID（「按类型不同」的同一按钮换内容），只有「缩放」是漫画新增 ID
      return [
        ReaderMenuActionId.TOC,
        ReaderMenuActionId.MANGA_ZOOM,
        ReaderMenuActionId.INTERFACE
      ];
    }
    if (this.contentForm === ReaderContentForm.VIDEO) {
      // #434 C6（表来源 = #424 §四「视频」行2：目录 / 速度 / 全屏）
      //   目录 → 既有章节入口：VideoPlayerScreen.showChapters → chapterSheet()（本屏既有章节 List，选中即换章重播）
      //   速度 → 既有界面设置留桩：VideoPlayerScreen.showVideoSettings → VideoSettingsPanel（#474 已备 bindSheet）；
      //         复用 INTERFACE ID（「界面设置」是同一按钮按类型换内容），文案按视频档取「速度」
      //   全屏 → 新增 VIDEO_FULLSCREEN，落既有播放控制 VideoController.requestFullscreen / exitFullscreen
      //         （video.d.ts:540 / :550，@since 7），键面状态由 VideoPlayerScreen.onFullscreenChange 同步
      return [
        ReaderMenuActionId.TOC,
        ReaderMenuActionId.INTERFACE,
        ReaderMenuActionId.VIDEO_FULLSCREEN
      ];
    }
    return [];
  }

  /** 自动翻页入口开启时显示状态文案（MENU_AUTO_READ_ACTIVE），供「自动翻页状态位」读数。 */
  private labelOf(actionId: string): string {
    if (actionId === ReaderMenuActionId.AUTO_READ && this.autoReadActive) {
      return MENU_AUTO_READ_ACTIVE;
    }
    // #434 C6：视频档按形态/状态换文案（基文案仍取 MENU_LABELS，不新起文案源）
    if (this.contentForm === ReaderContentForm.VIDEO) {
      if (actionId === ReaderActionId.VIDEO_PLAY_PAUSE && this.videoPlaying) {
        return MENU_LABEL_VIDEO_PAUSE;
      }
      if (actionId === ReaderMenuActionId.INTERFACE) {
        return MENU_LABEL_VIDEO_SPEED;
      }
    }
    return menuLabelOf(actionId);
  }

  /** 五入口的组件树句柄（按动作 ID 取）。 */
  private idOf(actionId: string): string {
    if (actionId === ReaderMenuActionId.BOOK_SHEET) {
      return READER_BOTTOM_ENTRY_ID;
    }
    // #433 C5：漫画行2 两个新入口的句柄（设置复用 READER_BOTTOM_SETTINGS_ID）
    if (actionId === ReaderMenuActionId.TOC) {
      return READER_BOTTOM_CATALOG_ID;
    }
    if (actionId === ReaderMenuActionId.MANGA_ZOOM) {
      return READER_BOTTOM_ZOOM_ID;
    }
    // #434 C6：视频行1 播放/暂停 + 行2 全屏（目录/速度复用 CATALOG / SETTINGS 句柄）
    if (actionId === ReaderActionId.VIDEO_PLAY_PAUSE) {
      return READER_BOTTOM_PLAY_ID;
    }
    if (actionId === ReaderMenuActionId.VIDEO_FULLSCREEN) {
      return READER_BOTTOM_FULLSCREEN_ID;
    }
    if (actionId === ReaderMenuActionId.AUTO_READ) {
      return READER_BOTTOM_AUTO_READ_ID;
    }
    if (actionId === ReaderMenuActionId.READ_ALOUD) {
      return READER_BOTTOM_ALOUD_ID;
    }
    if (actionId === ReaderMenuActionId.SEARCH) {
      return READER_BOTTOM_SEARCH_ID;
    }
    if (actionId === ReaderMenuActionId.INTERFACE) {
      return READER_BOTTOM_SETTINGS_ID;
    }
    return '';
  }

  @Builder
  row1Button(actionId: string, nodeId: string) {
    Text(this.labelOf(actionId))
      .fontSize(14)
      .fontColor(this.colors().accent)
      .layoutWeight(1)
      .textAlign(TextAlign.Center)
      .maxLines(1)
      .padding({ top: 12, bottom: 12 })
      .id(nodeId)
      .accessibilityText(this.labelOf(actionId))
      .onClick(() => {
        this.onAction(actionId);
      })
  }

  /** 行1 中列读数（三形态同件：文本=章节进度、漫画=页/章序号、视频=mm:ss 播放进度）。 */
  @Builder
  row1Progress() {
    Text(this.progressText)
      .fontSize(12)
      .fontColor(this.colors().subText)
      .width(150)
      .textAlign(TextAlign.Center)
      .maxLines(1)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
      .id(READER_BOTTOM_PROGRESS_ID)
      .accessibilityText((this.contentForm === ReaderContentForm.VIDEO ? '播放进度 ' : '章节进度 ') + this.progressText)
  }

  @Builder
  row1() {
    Row() {
      if (this.contentForm === ReaderContentForm.VIDEO) {
        // #434 C6 视频行1 = 播放/暂停 | 进度（#424 §四）：左键是播放控制（无翻页语义），
        // 右键位不摆控件，用等宽 Blank 让读数保持居中（两行栏高度与另两形态一致）
        this.row1Button(ReaderActionId.VIDEO_PLAY_PAUSE, READER_BOTTOM_PLAY_ID)
        this.row1Progress()
        Blank().layoutWeight(1)
      } else {
        this.row1Button(ReaderActionId.PREV_PAGE, READER_BOTTOM_PREV_ID)
        this.row1Progress()
        this.row1Button(ReaderActionId.NEXT_PAGE, READER_BOTTOM_NEXT_ID)
      }
    }
    .width('100%')
    .height(MENU_BAR_ROW_HEIGHT)
    .padding({ left: MENU_BAR_SIDE, right: MENU_BAR_SIDE })
    .id(READER_BOTTOM_ROW1_ID)
  }

  @Builder
  row2Button(actionId: string) {
    Text(this.labelOf(actionId))
      .fontSize(13)
      .fontColor(this.autoReadActive && actionId === ReaderMenuActionId.AUTO_READ
        ? this.colors().accent : this.colors().text)
      .layoutWeight(1)
      .textAlign(TextAlign.Center)
      .maxLines(1)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
      .constraintSize({ minHeight: MENU_TOUCH_TARGET })
      .padding({ left: 2, right: 2, top: 12, bottom: 12 })
      .id(this.idOf(actionId))
      .accessibilityText(this.labelOf(actionId))
      .onClick(() => {
        this.onAction(actionId);
      })
  }

  @Builder
  row2() {
    Row() {
      ForEach(this.row2Actions(), (actionId: string) => {
        this.row2Button(actionId)
      }, (actionId: string) => actionId)
    }
    .width('100%')
    .height(MENU_BAR_ROW_HEIGHT)
    .padding({ left: MENU_BAR_SIDE, right: MENU_BAR_SIDE })
    .id(READER_BOTTOM_ROW2_ID)
  }

  /** 动作表为空的形态仍渲染等高空槽，两行栏高度不变（现 text/manga/video 三形态行2 均非空）。 */
  @Builder
  row2Slot() {
    Column()
      .width('100%')
      .height(MENU_BAR_ROW_HEIGHT)
      .id(READER_BOTTOM_ROW2_SLOT_ID)
  }

  build() {
    Column() {
      this.row1()
      if (this.row2Actions().length > 0) {
        this.row2()
      } else {
        this.row2Slot()
      }
    }
    .width('100%')
    .height(READER_CHROME_BOTTOM_BAR_HEIGHT)
    .backgroundColor(this.colors().surface)
    .borderRadius({ topLeft: MENU_BAR_RADIUS, topRight: MENU_BAR_RADIUS })
    .id(READER_BOTTOM_BAR_ID)
  }
}

// ------------------------------ 预览（@Preview 专段；静态 mock，不触 AppModule） ------------------------------

@Preview({ title: 'ReaderBottomBar', deviceType: 'phone', width: 1080, height: 2340, colorMode: 'light' })
@Component
struct ReaderBottomBarPreview {
  build() {
    Column() {
      ReaderBottomBar({
        contentForm: ReaderContentForm.TEXT,
        progressText: '3/120 · 2/5 · 3%',
        autoReadActive: false,
        theme: ReadTheme.LIGHT,
        onAction: (_actionId: string): void => {}
      })
    }
    .width('100%')
    .height(200)
    .justifyContent(FlexAlign.End)
  }
}
