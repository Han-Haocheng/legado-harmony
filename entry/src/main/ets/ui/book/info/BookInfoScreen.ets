import { common } from '@kit.AbilityKit';
import { systemShare } from '@kit.ShareKit';
import { BookGroup } from '../../../data/entities/BookGroup';
import { BookSource } from '../../../data/entities/BookSource';
import { SearchBook } from '../../../service/source/schedule/SourceScheduler';
import { SearchBook as RelatedSearchBook } from '../../../data/entities/SearchBook';
import { ConflictBookSummary } from '../../../domain/usecase/AddToBookshelfUseCase';
import { ShellFeedback } from '../../shell/ShellFeedback';
import { ReadRecordFormatter } from '../../book/readRecord/ReadRecordFormatter';
import {
  BookInfoBookUi,
  BookInfoIntent,
  BookInfoIntentKind,
  BookInfoSheetKind,
  BookInfoUiState,
  ChangeSourceMigrationOptions,
  RelatedBooksUi
} from './BookInfoContract';
import { BookInfoViewModel } from './BookInfoViewModel';
import {
  DetailConflictSheet,
  DetailCoverSheet,
  DetailGroupSheet,
  DetailReadRecordSheet,
  DetailShelfDeleteSheet,
  DetailSourceSheet,
  DetailVariableSheet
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
 * 书籍详情屏（HDS 壳，issue #172 UI 重设计规格 v1 §4.4 W2-D；2026-12-13 补全批次）。
 * 上游：ui/book/info/BookInfoScreen.kt（2551 行）。
 *
 * 本文件是旧 BookInfoScreen.ets（907 行，页内自绘 topBar + Stack 叠层）的替换实现：
 *   顶栏页内拆除（消除叠层；标题栏由 pages/Index.ets 的 HdsNavDestination.titleBar 承载，
 *   菜单经 bindMenu 收进顶栏挂点，键面/条件位 = 上游 BookInfoOverflowMenu 逐条对齐）；
 *   正文 = 头部信息 → 阅读按钮 → 菜单栏（目录/加入书架/换源/分组）→ 本地文件缺失提示
 *   → 元信息卡 → 简介 → 阅读记录摘要行（A1）→ 关联书籍横排（A10）；
 *   操作面板 = 单层 bindSheet（分组/封面/换源/删除/阅读记录/变量，规格 §3.3 层级两层制；
 *   冲突面板是 bindSheet 的内容体，不加第二层）；
 *   备注 = 页内浮层；分享 = 系统分享面板（@kit.ShareKit systemShare）。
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

  /** 菜单项：键面/条件位/文案 = DetailOverlays 单源；开关动作分派后 UiState 翻转，文案随新状态走 */
  private menuItems(): MenuElement[] {
    const state: BookInfoUiState = this.state();
    const items: MenuElement[] = [];
    for (const key of DetailMenuKeys.ALL) {
      const menuKey: string = key;
      if (!DetailMenuKeys.visible(menuKey, state)) {
        continue;
      }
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

  // ---------------------------------------------------------------- 动作面

  /** 系统分享面板（上游 BookInfoTopBarActions 的 Share 钮 → SourceCallBack 分享回调；本端落 systemShare） */
  private shareBook(): void {
    const book = this.book();
    if (book === null) {
      return;
    }
    try {
      const data: systemShare.SharedData = new systemShare.SharedData({
        utd: 'general.hyperlink',
        content: book.bookUrl
      });
      data.addRecord({
        utd: 'general.plain-text',
        content: '《' + book.name + '》' + book.author + '\n' + book.bookUrl
      });
      const controller: systemShare.ShareController = new systemShare.ShareController(data);
      const host = this.getUIContext().getHostContext();
      if (host === undefined) {
        this.onIntent(BookInfoIntent.menu(2));
        return;
      }
      controller.show(host as common.UIAbilityContext, { selectionMode: systemShare.SelectionMode.SINGLE })
        .then((): void => {
        })
        .catch((err: Error): void => {
          ShellFeedback.show(this.getUIContext(), '分享失败：' + err.message);
        });
    } catch (err) {
      // ShareKit 不可达时退剪贴板复制语义（上游 Share 的兜底也是拿书目信息）
      this.onIntent(BookInfoIntent.menu(2));
    }
  }

  // ---------------------------------------------------------------- 组件

  /** label 收 getter：@Builder 按值传参不参与跟踪（708c5f6 同坑），闭包在帧内重读 state 才能跟着数据翻转 */
  @Builder
  menuAction(label: () => string, icon: Resource, onTap: () => void) {
    Column({ space: HosSpacing.xs }) {
      Image(icon)
        .width(22)
        .height(22)
        .fillColor(DetailTheme.text)
        .draggable(false)
      Text(label())
        .fontSize(DetailTheme.rowCaption)
        .fontColor(DetailTheme.text)
        .maxLines(1)
        .textAlign(TextAlign.Center)
    }
    .layoutWeight(1)
    .constraintSize({ minHeight: 52 })
    .justifyContent(FlexAlign.Center)
    .accessibilityText(label())
    .onClick(() => {
      onTap();
    })
  }

  /**
   * 菜单栏（目录/加入书架/换源/分组/分享）：上游 BookInfoActions 4 卡（书架/目录/换源/阅读记录）
   * 的本端等价位 + 分享。分组在卡面常驻（上游是长按书架卡，见 PORTING.md §4）。
   */
  @Builder
  detailMenuRow() {
    Row({ space: HosSpacing.sm }) {
      this.menuAction((): string => '目录', $r('sys.symbol.book_pages'), () => {
        this.onIntent(BookInfoIntent.of(BookInfoIntentKind.TOC_CLICK));
      })
      this.menuAction((): string => this.state().inBookshelf ? '已在书架' : '加入书架', $r('sys.symbol.folder'), () => {
        this.onIntent(BookInfoIntent.of(BookInfoIntentKind.SHELF_CLICK));
      })
      this.menuAction((): string => '换源', $r('sys.symbol.swap'), () => {
        this.onIntent(BookInfoIntent.of(BookInfoIntentKind.CHANGE_SOURCE_CLICK));
      })
      this.menuAction((): string => '分组', $r('sys.symbol.person_2'), () => {
        this.onIntent(BookInfoIntent.of(BookInfoIntentKind.GROUP_CLICK));
      })
      this.menuAction((): string => '分享', $r('sys.symbol.paperplane'), () => {
        this.shareBook();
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

  /** 阅读记录摘要行（上游 BookInfoSummary 的进度行 + ReadRecordSheet 入口；有数据才显示） */
  @Builder
  readRecordRow() {
    Row({ space: HosSpacing.sm }) {
      Column({ space: HosSpacing.xs }) {
        Text('阅读记录')
          .fontSize(DetailTheme.rowTitle)
          .fontColor(DetailTheme.text)
          .width('100%')
          .textAlign(TextAlign.Start)
        Text('累计 ' + ReadRecordFormatter.formatDuration(this.state().readRecordTotalTime))
          .fontSize(DetailTheme.rowCaption)
          .fontColor(DetailTheme.subText)
          .width('100%')
          .textAlign(TextAlign.Start)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Text('查看')
        .fontSize(DetailTheme.rowTitle)
        .fontColor(DetailTheme.accent)
        .padding(HosSpacing.sm)
        .accessibilityText('查看阅读记录')
        .onClick(() => {
          this.onIntent(BookInfoIntent.of(BookInfoIntentKind.READ_RECORD_CLICK));
        })
    }
    .width('100%')
    .padding(HosSpacing.md)
    .margin({ left: HosSpacing.lg, right: HosSpacing.lg, top: HosSpacing.sm })
    .borderRadius(DetailTheme.cardRadius)
    .backgroundColor(DetailTheme.card)
  }

  /** 关联书籍单卡（封面/首字色块 + 书名，点书 = 打开该书详情；抽成 @Builder 消手拼嵌套） */
  @Builder
  relatedBookCard(item: RelatedSearchBook) {
    Column({ space: HosSpacing.xs }) {
      if (item.coverUrl !== null && item.coverUrl.length > 0) {
        Image(item.coverUrl)
          .width(72)
          .height(102)
          .borderRadius(DetailTheme.cardRadius)
          .objectFit(ImageFit.Cover)
          .alt(item.name)
      } else {
        Text(item.name.substring(0, 1))
          .fontSize(DetailTheme.sheetTitle)
          .fontColor(DetailTheme.text)
          .width(72)
          .height(102)
          .textAlign(TextAlign.Center)
          .backgroundColor(DetailTheme.card)
          .borderRadius(DetailTheme.cardRadius)
      }
      Text(item.name)
        .fontSize(DetailTheme.rowCaption)
        .fontColor(DetailTheme.subText)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width(72)
        .textAlign(TextAlign.Center)
    }
    .accessibilityText(item.name + ' ' + item.author)
    .onClick(() => {
      this.onIntent(BookInfoIntent.relatedBookClick(item));
    })
  }

  /** 关联书籍横排（上游 RelatedBooksBanner；点书 = 打开该书详情，More = 跳发现页） */
  @Builder
  relatedBooksRow() {
    Column({ space: HosSpacing.sm }) {
      ForEach(this.state().relatedBooks, (module: RelatedBooksUi) => {
        Column({ space: HosSpacing.sm }) {
          Row() {
            Text(module.title.length > 0 ? module.title : '关联书籍')
              .fontSize(DetailTheme.rowTitle)
              .fontWeight(FontWeight.Medium)
              .fontColor(DetailTheme.text)
              .layoutWeight(1)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .textAlign(TextAlign.Start)
            if (module.resolvedUrl.length > 0) {
              Text('更多')
                .fontSize(DetailTheme.rowCaption)
                .fontColor(DetailTheme.accent)
                .padding({ left: HosSpacing.sm, right: HosSpacing.xs, top: HosSpacing.sm, bottom: HosSpacing.sm })
                .accessibilityText('查看更多' + module.title)
                .onClick(() => {
                  this.onIntent(BookInfoIntent.relatedBooksMore(module.resolvedUrl));
                })
            }
          }
          .width('100%')

          Scroll() {
            Row({ space: HosSpacing.sm }) {
              ForEach(module.books, (item: RelatedSearchBook) => {
                this.relatedBookCard(item)
              }, (item: RelatedSearchBook) => item.bookUrl)
            }
          }
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
          .width('100%')
        }
        .width('100%')
      }, (module: RelatedBooksUi) => module.key)
    }
    .width('100%')
    .padding(HosSpacing.md)
    .margin({ left: HosSpacing.lg, right: HosSpacing.lg, top: HosSpacing.sm })
    .borderRadius(DetailTheme.cardRadius)
    .backgroundColor(DetailTheme.card)
  }

  /** bindSheet 的单层内容体（分组/封面/换源/删除/阅读记录/变量/冲突；NONE = 占位空列） */
  @Builder
  sheetContent() {
    if (this.state().sheet === BookInfoSheetKind.GROUP_PICKER) {
      DetailGroupSheet({
        groups: this.groups(),
        currentGroup: this.currentGroup(),
        onConfirm: (groupId: number) => {
          this.onIntent(BookInfoIntent.selectGroup(groupId));
        }
      })
    } else if (this.state().sheet === BookInfoSheetKind.COVER_PICKER) {
      DetailCoverSheet({
        currentCover: this.currentCoverPath(),
        onSelect: (coverUrl: string) => {
          this.onIntent(BookInfoIntent.selectCover(coverUrl));
        }
      })
    } else if (this.state().sheet === BookInfoSheetKind.SOURCE_PICKER) {
      DetailSourceSheet({
        sources: this.sources(),
        initialKeyword: this.currentName(),
        onSearch: (sourceUrl: string, keyword: string): Promise<SearchBook[]> => {
          return this.onSearchInSource(sourceUrl, keyword);
        },
        onReplace: (intent: BookInfoIntent) => {
          this.onIntent(intent);
        },
        onAddAsNewBook: (intent: BookInfoIntent) => {
          this.onIntent(intent);
        }
      })
    } else if (this.state().sheet === BookInfoSheetKind.SHELF_DELETE) {
      DetailShelfDeleteSheet({
        bookName: this.currentName(),
        deleteOriginal: this.state().deleteOriginal,
        onConfirm: (deleteOriginal: boolean) => {
          const intent: BookInfoIntent = BookInfoIntent.of(BookInfoIntentKind.SHELF_DELETE_CONFIRM);
          intent.deleteOriginal = deleteOriginal;
          this.onIntent(intent);
        },
        onDismiss: () => {
          this.onIntent(BookInfoIntent.of(BookInfoIntentKind.DISMISS_SHEET));
        }
      })
    } else if (this.state().sheet === BookInfoSheetKind.READ_RECORD) {
      DetailReadRecordSheet({
        totalReadTime: this.state().readRecordTotalTime,
        timelineDays: this.state().readRecordTimelineDays,
        onDismiss: () => {
          this.onIntent(BookInfoIntent.of(BookInfoIntentKind.DISMISS_SHEET));
        }
      })
    } else if (this.state().sheet === BookInfoSheetKind.VARIABLE) {
      DetailVariableSheet({
        title: this.variableTitle(),
        comment: this.variableComment(),
        initialValue: this.variableValue(),
        onSave: (value: string) => {
          this.onIntent(BookInfoIntent.updateVariable(value));
          this.onIntent(BookInfoIntent.saveVariable());
        },
        onDismiss: () => {
          this.onIntent(BookInfoIntent.of(BookInfoIntentKind.DISMISS_SHEET));
        }
      })
    } else if (this.state().shelfConflict !== null) {
      DetailConflictSheet({
        conflict: this.state().shelfConflict,
        isResolving: this.state().isResolvingShelfConflict,
        onOpenExistingBook: (summary: ConflictBookSummary) => {
          const intent: BookInfoIntent = BookInfoIntent.of(BookInfoIntentKind.OPEN_SHELF_CONFLICT_BOOK);
          intent.summary = summary;
          this.onIntent(intent);
        },
        onCoexist: (existingBookUrl: string, options: ChangeSourceMigrationOptions) => {
          const intent: BookInfoIntent = BookInfoIntent.of(BookInfoIntentKind.COEXIST_WITH_SHELF_CONFLICT);
          intent.existingBookUrl = existingBookUrl;
          intent.options = options;
          this.onIntent(intent);
        },
        onMigrate: (existingBookUrl: string, options: ChangeSourceMigrationOptions) => {
          const intent: BookInfoIntent = BookInfoIntent.of(BookInfoIntentKind.MIGRATE_SHELF_CONFLICT);
          intent.existingBookUrl = existingBookUrl;
          intent.options = options;
          this.onIntent(intent);
        },
        onDismiss: () => {
          this.onIntent(BookInfoIntent.of(BookInfoIntentKind.DISMISS_SHELF_CONFLICT));
        }
      })
    } else {
      Column()
        .width('100%')
        .height(1)
    }
  }

  private currentName(): string {
    const book = this.book();
    return book === null ? '' : book.name;
  }

  /** VARIABLE 面板三参（title/value/comment）从 VM 的 pendingSheet 载荷取 */
  private variableTitle(): string {
    if (this.vm === null) {
      return '设置变量';
    }
    const pending = this.vm.pendingSheetSnapshot();
    if (pending === null || pending.editor === null) {
      return '设置变量';
    }
    return pending.editor.title;
  }

  private variableValue(): string {
    if (this.vm === null) {
      return '';
    }
    const pending = this.vm.pendingSheetSnapshot();
    if (pending === null || pending.editor === null) {
      return '';
    }
    return pending.editor.value;
  }

  private variableComment(): string {
    if (this.vm === null) {
      return '';
    }
    const pending = this.vm.pendingSheetSnapshot();
    if (pending === null || pending.editor === null) {
      return '';
    }
    return pending.editor.comment;
  }

  private sheetOpen(): boolean {
    const state: BookInfoUiState = this.state();
    return state.sheet !== BookInfoSheetKind.NONE || state.shelfConflict !== null;
  }

  private hasRecordData(): boolean {
    const state: BookInfoUiState = this.state();
    return state.readRecordTotalTime > 0 || state.readRecordTimelineDays.length > 0;
  }

  private hasRelatedBooks(): boolean {
    return this.state().relatedBooks.length > 0;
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

            if (this.hasRecordData()) {
              this.readRecordRow()
            }

            if (this.hasRelatedBooks()) {
              this.relatedBooksRow()
            }

            Column().height(HosSpacing.xxl)
          }
          .width('100%')
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .align(Alignment.Top)
        .width('100%')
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
    .bindSheet($$this.sheetOpenState, this.sheetContent(), {
      height: 520,
      dragBar: true,
      showClose: false,
      onDisappear: () => {
        this.onIntent(BookInfoIntent.of(BookInfoIntentKind.DISMISS_SHEET));
      }
    })
  }

  @State sheetOpenState: boolean = false;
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
