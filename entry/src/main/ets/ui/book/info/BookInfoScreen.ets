import { BookGroup } from '../../../data/entities/BookGroup';
import { BookSource } from '../../../data/entities/BookSource';
import { SearchBook } from '../../../service/source/schedule/SourceScheduler';
import { ActionBarButton } from '@kit.UIDesignKit';
import { ShellActionBar } from '../../shell/ShellActionBar';
import { ColorMetrics } from '@ohos.arkui.node';
import {
  BookInfoBookUi,
  BookInfoIntent,
  BookInfoIntentKind,
  BookInfoUiState
} from './BookInfoContract';
import { BookInfoViewModel } from './BookInfoViewModel';
import {
  DetailGroupSheet,
  DetailCoverSheet,
  DetailShelfDeleteSheet,
  DetailSourceSheet
} from './detail/DetailSheets';
import {
  DetailMenuKeys,
  detailMenuIntentOf,
  detailMenuLabel,
  DetailRemarkOverlay
} from './detail/DetailOverlays';
import { DetailHead } from './detail/DetailHead';
import { DetailIntro } from './detail/DetailIntro';
import { DetailMetaCard } from './detail/DetailMetaCard';
import { HosSpacing } from '../../theme/HosTokens';
import { DetailTheme } from './detail/theme/detailTheme';

/**
 * 书籍详情屏（HDS 壳，issue #172 UI 重设计规格 v1 §4.4 W2-D）。
 * 上游：ui/book/info/BookInfoScreen.kt（2551 行）。
 *
 * 本文件是旧 BookInfoScreen.ets（907 行，页内自绘 topBar + Stack 叠层）的替换实现：
 *   顶栏页内拆除（消除叠层；标题栏由 pages/Index.ets 的 HdsNavDestination.titleBar 承载，
 *   菜单 14 项经 bindMenu 收进顶栏挂点，键序 = 上游 books 菜单逐字对齐）；
 *   正文 = 头部信息 → 阅读按钮 → 菜单栏（目录/加入书架/换源/分组）→ 元信息卡 → 简介
 *   → 本地文件缺失提示；
 *   操作面板 = 单层 bindSheet（分组/封面/换源/删除，规格 §3.3 层级两层制）；
 *   备注 = 页内浮层。
 *
 * 事件面（实测取证 2026-12-12）：HdsActionBar 的 ActionBarButton 在本机 SDK 26.0.1 的
 * @hms.hds.HdsActionBar.d.ets 类本体（:316）无 onClick 字段；构造选项接口 ActionBarButtonOptions
 * 的 onClick?: Callback<void>（:175）传入后编译报 not assignable（实测）。据此 primary 槽落
 * ArkUI Button（HDS 兜底口径，PR 登记缺口）；startButtons/endButtons 仅样式槽，本屏不依赖。
 *
 * 组件形态：不持有业务状态，state 由 BookInfoViewModel 持有，version 触发重建
 * （@Prop 深拷贝会丢类实例原型，传 vm + version 与旧屏写法一致）。
 */
@Component
export struct BookInfoScreen {
  vm: BookInfoViewModel | null = null;
  /** 每次 ViewModel 状态变化由宿主 +1，驱动本组件重建 */
  @Prop version: number = 0;
  @Prop theme: number = 0;
  onIntent: (intent: BookInfoIntent) => void = () => {};
  onBack: () => void = () => {};
  onSearchInSource: (sourceUrl: string, keyword: string) => Promise<SearchBook[]> =
    () => Promise.resolve(new Array<SearchBook>());

  /**
   * 取当前 ViewModel 快照。
   *
   * 首行 markVersion 不是摆设：vm 是普通成员（@Prop 深拷贝会丢类原型），ArkUI 观察不到它
   * 内部字段，只认「本帧 update 回调里读过的状态变量」。不在这里读一次 @Prop version，
   * 宿主把 version +1 之后本组件一个元素都不会重渲染（旧屏实测：详情页永远停在首帧空壳）。
   */
  private state(): BookInfoUiState {
    BookInfoScreen.markVersion(this.version);
    if (this.vm === null) {
      return new BookInfoUiState();
    }
    return this.vm.snapshot();
  }

  /**
   * 只为在渲染帧里读一次 @Prop version、把调用方登记到 version 的依赖表上（函数体故意为空）。
   * 写成方法而不是 local 变量赋值，是为了不触发未使用变量告警，且让用途可检索。
   */
  private static markVersion(version: number): void {
  }

  private book(): BookInfoBookUi | null {
    return this.state().book;
  }

  private groups(): BookGroup[] {
    return this.vm === null ? [] : this.vm.groupsSnapshot();
  }

  private sources(): BookSource[] {
    return this.vm === null ? [] : this.vm.sourcesSnapshot();
  }

  // ---------------------------------------------------------------- 展示 helper

  private sourceText(): string {
    const book = this.book();
    if (book === null) {
      return '';
    }
    if (book.isLocal) {
      return '本地书籍';
    }
    return book.originName;
  }

  private isLocalBook(): boolean {
    const book = this.book();
    return book !== null && book.isLocal;
  }

  private remarkText(): string {
    const book = this.book();
    if (book === null || book.remark === null || book.remark.length === 0) {
      return '';
    }
    return book.remark;
  }

  /** 备注编辑初值（编辑浮层需要 null 透传时给空串） */
  private remarkDraftText(): string {
    const book = this.book();
    if (book === null || book.remark === null) {
      return '';
    }
    return book.remark;
  }

  private currentCoverPath(): string {
    const book = this.book();
    if (book === null || book.coverPath === null) {
      return '';
    }
    return book.coverPath;
  }

  private currentGroup(): number {
    const book = this.book();
    return book === null ? 0 : book.group;
  }

  private currentName(): string {
    const book = this.book();
    return book === null ? '' : book.name;
  }

  /** 章节数：读 UiState.chapterCount（行值 + 本次读到目录长度已在 ViewModel 合并），0 = 未知 */
  private chapterCountText(): string {
    const count: number = this.state().chapterCount;
    if (count > 0) {
      return '共 ' + count.toString() + ' 章';
    }
    return '章节数未知';
  }

  private groupText(): string {
    const state: BookInfoUiState = this.state();
    if (state.groupNames !== null && state.groupNames.length > 0) {
      return state.groupNames;
    }
    return '无分组';
  }

  // ---------------------------------------------------------------- 菜单（顶栏挂点受控）

  @State menuOpenState: boolean = false;
  /** 菜单轮询句柄（aboutToAppear 起，aboutToDisappear 清） */
  private menuPollTimerId: number = -1;

  aboutToAppear(): void {
    // 顶栏菜单挂点由 pages/Index.ets 经 AppStorage 触发（shellDetailMenuOpen）；
    // 非 @Entry 组件没有 onPageShow 生命周期，用 200ms 轮询消费该旗标（页面生命周期内开销可忽略）。
    this.menuPollTimerId = setInterval(() => {
      const flag: boolean = AppStorage.get<boolean>('shellDetailMenuOpen') === true;
      if (flag) {
        this.menuOpenState = true;
        AppStorage.setOrCreate<boolean>('shellDetailMenuOpen', false);
      }
    }, 200);
  }

  aboutToDisappear(): void {
    if (this.menuPollTimerId >= 0) {
      clearInterval(this.menuPollTimerId);
      this.menuPollTimerId = -1;
    }
  }

  private menuOpen(): boolean {
    return this.menuOpenState;
  }

  /**
   * 菜单项：14 项键序 1:1（DetailOverlays.DetailMenuKeys），文案/动作位 1:1 平移旧屏 menuItems()。
   * 开关动作分派后 UiState 翻转（version 触发重建），菜单重开时文案随新状态走。
   */
  private menuItems(): MenuElement[] {
    const state: BookInfoUiState = this.state();
    const items: MenuElement[] = [];
    for (const key of DetailMenuKeys.ALL) {
      const menuKey: string = key;
      items.push({
        value: detailMenuLabel(menuKey, state),
        action: () => {
          this.menuOpenState = false;
          this.onIntent(detailMenuIntentOf(menuKey));
        }
      });
    }
    return items;
  }

  // ---------------------------------------------------------------- 阅读按钮（HDS 兜底）

  /** 阅读按钮底色（accent 令牌，深色自动跟随） */
  private buttonColor(): ColorMetrics {
    return ColorMetrics.resourceColor(DetailTheme.accent);
  }

  /** 阅读按钮图标/文字色 */
  private buttonIconColor(): ColorMetrics {
    return ColorMetrics.resourceColor(DetailTheme.text);
  }

  // ---------------------------------------------------------------- 组件

  @Builder
  menuAction(label: string, icon: Resource, onTap: () => void) {
    Column({ space: HosSpacing.xs }) {
      Image(icon)
        .width(22)
        .height(22)
        .fillColor(DetailTheme.text)
        .draggable(false)
      Text(label)
        .fontSize(DetailTheme.rowCaption)
        .fontColor(DetailTheme.text)
        .maxLines(1)
        .textAlign(TextAlign.Center)
    }
    .layoutWeight(1)
    .constraintSize({ minHeight: 52 })
    .justifyContent(FlexAlign.Center)
    .accessibilityText(label)
    .onClick(() => {
      onTap();
    })
  }

  /**
   * 菜单栏（目录/加入书架/换源/分组）：对应上游 BookInfoActions 中非主按钮的动作位，
   * 旧屏 Flex wrap chips 的替代形态（HDS 图标按钮行）。
   */
  @Builder
  detailMenuRow() {
    Row({ space: HosSpacing.sm }) {
      this.menuAction('目录', $r('sys.symbol.book_pages'), () => {
        this.onIntent(BookInfoIntent.of(BookInfoIntentKind.TOC_CLICK));
      })
      this.menuAction(this.state().inBookshelf ? '已入架' : '加入书架', $r('sys.symbol.folder'), () => {
        this.onIntent(BookInfoIntent.of(BookInfoIntentKind.SHELF_CLICK));
      })
      this.menuAction('换源', $r('sys.symbol.swap'), () => {
        this.onIntent(BookInfoIntent.of(BookInfoIntentKind.CHANGE_SOURCE_CLICK));
      })
      this.menuAction('分组', $r('sys.symbol.person_2'), () => {
        this.onIntent(BookInfoIntent.of(BookInfoIntentKind.GROUP_CLICK));
      })
    }
    .width('100%')
    .padding({ left: HosSpacing.lg, right: HosSpacing.lg, top: HosSpacing.sm })
  }

  /** 本地书源文件读不到的显式状态（备份恢复只带回书籍行），文案自旧屏 localFileMissingNote 平移 */
  @Builder
  localFileMissingNote() {
    Column({ space: HosSpacing.xs }) {
      Text('本地文件缺失')
        .fontSize(DetailTheme.rowTitle)
        .fontWeight(FontWeight.Medium)
        .fontColor(DetailTheme.danger)
        .width('100%')
        .textAlign(TextAlign.Start)
      Text('这本书只剩书架记录，源文件已不在本机（备份恢复不携带书籍文件）。重新导入同一个文件即可接着读，分组与进度会接回原记录。')
        .fontSize(DetailTheme.rowCaption)
        .fontColor(DetailTheme.subText)
        .width('100%')
        .textAlign(TextAlign.Start)
    }
    .width('100%')
    .padding(HosSpacing.md)
    .margin({ left: HosSpacing.lg, right: HosSpacing.lg, top: HosSpacing.md })
    .borderRadius(DetailTheme.cardRadius)
    .backgroundColor(DetailTheme.card)
  }

  build() {
    Stack() {
      Column() {
        Scroll() {
          Column() {
            DetailHead({
              book: this.book(),
              chapterCount: this.state().chapterCount,
              isTocLoading: this.state().isTocLoading,
              onIntent: (intent: BookInfoIntent) => {
                this.onIntent(intent);
              }
            })

            Row() {
              Blank()
              Button('开始阅读')
                .height(40)
                .padding({ left: HosSpacing.xxl, right: HosSpacing.xxl })
                .backgroundColor(DetailTheme.accent)
                .fontColor(DetailTheme.text)
                .accessibilityText('开始阅读')
                .onClick(() => {
                  this.onIntent(BookInfoIntent.of(BookInfoIntentKind.READ_CLICK));
                })
              Blank()
            }
            .width('100%')
            .padding({ top: HosSpacing.sm, bottom: HosSpacing.sm })

            this.detailMenuRow()

            if (this.state().localFileMissing) {
              this.localFileMissingNote()
            }

            DetailMetaCard({
              chapterText: this.chapterCountText(),
              groupText: this.groupText(),
              sourceText: this.sourceText().length > 0 ? this.sourceText() : '—',
              remarkText: this.remarkText().length > 0 ? this.remarkText() : '—'
            })

            DetailIntro({
              introText: this.state().introText,
              remark: this.remarkText(),
              onIntent: (intent: BookInfoIntent) => {
                this.onIntent(intent);
              }
            })

            Column().height(HosSpacing.xxl)
          }
          .width('100%')
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .align(Alignment.Top)
        .width('100%')

        ShellActionBar({
          slots: {
            primaryButton: new ActionBarButton({
              baseIcon: $r('sys.symbol.play_fill'),
              accessibilityText: '开始阅读',
              backgroundColor: this.buttonColor(),
              iconFillColor: this.buttonIconColor()
            })
          }
        })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(DetailTheme.bg)

      if (this.state().dialog === 1) {
        DetailRemarkOverlay({
          initialRemark: this.remarkDraftText(),
          onConfirm: (remark: string) => {
            this.onIntent(BookInfoIntent.updateRemark(remark));
          },
          onDismiss: () => {
            this.onIntent(BookInfoIntent.of(BookInfoIntentKind.DISMISS_DIALOG));
          }
        })
      }
    }
    .width('100%')
    .height('100%')
    .bindMenu(this.menuOpen(), this.menuItems(), {
      onDisappear: () => {
        this.menuOpenState = false;
      }
    })
  }
}

// ------------------------------ 预览（@Preview 专段；mock 数据，不依赖 AppModule） ------------------------------

function previewBookInfoViewModel(): BookInfoViewModel {
  const vm: BookInfoViewModel = new BookInfoViewModel();
  return vm;
}

function previewBookInfoBook(): BookInfoBookUi {
  const ui = new BookInfoBookUi();
  ui.name = '诡秘之主';
  ui.author = '爱潜水的乌贼';
  ui.originName = '示例书源';
  ui.durChapterTitle = '第一百二十章 愚者';
  return ui;
}

@Preview({ title: 'BookInfoScreen', deviceType: 'phone', width: 1080, height: 2340, colorMode: 'light' })
@Component
struct BookInfoScreenPreview {
  build() {
    Column() {
      BookInfoScreen({
        vm: previewBookInfoViewModel(),
        version: 0,
        theme: 0,
        onIntent: () => {},
        onBack: () => {},
        onSearchInSource: () => Promise.resolve(new Array<SearchBook>())
      })
    }
    .backgroundColor(DetailTheme.bg)
  }
}
