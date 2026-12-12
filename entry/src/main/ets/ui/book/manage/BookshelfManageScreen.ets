import { common } from '@kit.AbilityKit';
import { Book } from '../../../data/entities/Book';
import { BookSource } from '../../../data/entities/BookSource';
import { BookExportSettings } from '../../../help/config/settings/BookExportSettings';
import { Logger } from '../../../utils/AppLog';
import { BookshelfManageController } from './BookshelfManageController';
import {
  BookshelfManageEffectKind,
  BookshelfManageIntent,
  BookshelfManageIntentKind,
  BookshelfManageUiState,
  GroupOption,
} from './BookshelfManageModels';
import { HosColors, HosType } from '../../theme/HosTokens';
import { AppToast } from '../../common';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

/**
 * 书架管理页。上游：ui/book/manage/BookshelfManageScreen.kt（1,803 行）
 * + BookshelfManageScreenViewModel.kt（1,128 行）
 *
 * 页面结构（与上游顶部栏 / 底部批量操作条对应）：
 *   - 顶栏：返回、标题「书架管理」、分组筛选（按分组筛选 / 全选 / 反选 / 清除选择）；
 *   - 列表：每行封面占位 + 书名 + 作者 + 最新章节 + 进度，点按切换选中；
 *   - 底部批量条：移入分组、删除、导出设置、换源；
 *   - 弹层：分组选择、导出设置（导出格式 / 编码 / 文件名模板 / 是否用替换 / 是否并行）、换源（选目标书源）。
 *
 * 能力边界（真实状态，见 BookshelfManageController 文件头）：
 *   已实现：多选（跨分组）、分组筛选、移入分组、删除书籍（含章节缓存）、导出设置读写、导出执行
 *          （issue #155：picker 选位 + service/bookexport 组装 + 落盘）、
 *          批量换源（BookshelfManageController.batchChangeSource → domain ChangeBookSourceUseCase.batchChangeTo）；
 *   未移植：缓存/下载、删除源文件、批量换源的「候选预览」弹层。
 * 上游的分组内排序切换（MoveBookOrder）属于「手动排序」，需要 Book.order 写回接口，
 * 本端 BookRepository 只有整本 update；本轮不做，避免写坏 order，已在 README 记为遗留。
 */
@Component
export struct BookshelfManageScreen {
  @StorageProp('md3.revision') kitRevision: number = 0;
  @State uiState: BookshelfManageUiState = new BookshelfManageUiState();
  /** 0 无 / 1 分组选择 / 2 导出设置 / 3 换源（选目标书源） */
  @State sheet: number = 0;
  @State busy: boolean = false;
  @State exportSettings: BookExportSettings = new BookExportSettings();
  /** 导出执行进度（issue #155：picker 前后逐本提示） */
  @State exportProgress: string = '';
  /** 换源弹层的启用书源列表与当前选中的目标源 */
  @State changeSourceList: BookSource[] = [];
  @State pendingSourceUrl: string = '';

  onBack: () => void = () => {};
  /**
   * 波 1（issue #140 #43/#44）：书籍/书籍集合变更回传。上游 viewModel.effects 由 Screen.kt:321 收口
   * （NotifyBookChanged 在上游是 Unit——它靠 books Flow 自动刷新）；本端一次性读改写下，
   * 由本回调统一通知：管理页 syncState + 书架页 requestShelfRefresh。
   */
  onBooksChanged: (bookUrls: string[]) => void = () => {};
  /**
   * 集成接线（agent-4）：打开书籍信息。上游 BookshelfManageScreenEffect.OpenBookInfo
   * （BookshelfManageScreenViewModel.kt:1006-1013 → BookshelfManageScreen.kt:323），
   * 由书籍行的下拉「书籍信息」触发；本端用长按菜单等价。
   */
  onOpenBookInfo: (name: string, author: string, bookUrl: string) => void = () => {};
  /** 进入时的分组筛选（-1 = 全部；0 = 未分组；>0 = 自定义分组） */
  initialGroupId: number = -1;

  private controller: BookshelfManageController = new BookshelfManageController();

  aboutToDisappear(): void {
    // 波 3：退出管理页停掉进度 flush 循环（上游 onCleared cancel 的等价物）
    this.controller.stopObservers();
  }

  aboutToAppear(): void {
    // 上游 Initialize 走 dispatch（Screen.kt → Initialize，issue #140 波 1 #1）：
    // 初始分组 != -1 时由 reload 的 changeGroup 分支承接（与 dispatch CHANGE_GROUP 同一实现）；
    // -1 时走 dispatch INITIALIZE 保留组名/选中重解的 initialize 语义。
    if (this.initialGroupId === -1) {
      this.controller.dispatch(BookshelfManageIntent.initialize(-1))
        .then((): void => {
          this.syncState();
          this.drainEffects();
        });
    }
    this.reload();
  }

  /**
   * 导出执行（issue #155）：选中书逐本「picker 选位 → 组装 → 落盘」，进度走 exportProgress 展示。
   * 与批量换源同一 busy 串行化；导出完成后统一 syncState（emitBookChanged 已在 Controller 内发出）。
   */
  private async startExport(): Promise<void> {
    const books: Book[] = this.uiState.selectedBooks.slice();
    if (books.length === 0) {
      AppToast.show('请先选择要导出的书籍');
      return;
    }
    this.sheet = 0;
    this.busy = true;
    this.exportProgress = '';
    try {
      const succeeded: number = await this.controller.exportBooks(books, this.exportSettings,
        (done: number, total: number, name: string): void => {
          this.exportProgress = done.toString() + ' / ' + total.toString() + '  ' + name;
        });
      this.syncState();
      this.drainEffects();
      const skipped: number = books.length - succeeded;
      let message: string = '导出完成：成功 ' + succeeded.toString() + ' 本';
      if (skipped > 0) {
        message += '（取消或失败 ' + skipped.toString() + ' 本）';
      }
      AppToast.show(message);
    } finally {
      this.busy = false;
      this.exportProgress = '';
    }
  }

  private async reload(): Promise<void> {
    this.busy = true;
    try {
      await this.controller.load();
      if (this.initialGroupId !== -1) {
        await this.controller.changeGroup(this.initialGroupId);
        this.initialGroupId = -1;
      }
      this.syncState();
      this.drainEffects();
    } finally {
      this.busy = false;
    }
  }

  private syncState(): void {
    this.uiState = this.controller.state;
    this.uiState.selectedBookUrls = this.controller.state.selectedBookUrls.slice();
    this.uiState.selectedBooks = this.controller.state.selectedBooks.slice();
    this.uiState.books = this.controller.state.books.slice();
    this.uiState.groupList = this.controller.state.groupList.slice();
    this.exportSettings = this.controller.exportSettings();
  }


  /**
   * 上游 Screen 的 effects 收集（BookshelfManageScreen.kt:316-324）：逐条消费控制器的副作用。
   * ShowMessage → AppToast（上游 :320 toastOnUi）；OpenBookInfo → onOpenBookInfo（上游 :322-324）；
   * NOTIFY_BOOK(S)_CHANGED → onBooksChanged（上游 :321 NotifyBookChanged 是 Unit、刷新靠 books Flow；
   * 本端一次性读改写为显式通知，见 Controller 文件头登记）。
   */
  private drainEffects(): void {
    for (const effect of this.controller.takeEffects()) {
      if (effect.kind === BookshelfManageEffectKind.SHOW_MESSAGE) {
        AppToast.show(effect.message);
      } else if (effect.kind === BookshelfManageEffectKind.OPEN_BOOK_INFO) {
        this.onOpenBookInfo(effect.name, effect.author, effect.bookUrl);
      } else if (effect.kind === BookshelfManageEffectKind.NOTIFY_BOOK_CHANGED) {
        this.onBookChangedEffect([effect.bookUrl]);
      } else if (effect.kind === BookshelfManageEffectKind.NOTIFY_BOOKS_CHANGED) {
        this.onBookChangedEffect(effect.bookUrls);
      }
    }
  }

  /** 变更回传收口：先同步本页状态，再交宿主刷新书架（#43/#44 判据：回调 ≥1 次） */
  private onBookChangedEffect(bookUrls: string[]): void {
    this.syncState();
    this.onBooksChanged(bookUrls);
  }

  private selectedCount(): number {
    return this.uiState.selectedBookUrls.length;
  }

  private isSelected(book: Book): boolean {
    return this.uiState.selectedBookUrls.indexOf(book.bookUrl) >= 0;
  }

  private progressText(book: Book): string {
    if (book.totalChapterNum <= 0) {
      return '进度未知';
    }
    const current: number = book.durChapterIndex + 1;
    const percent: number = Math.floor(current * 100 / book.totalChapterNum);
    return current.toString() + '/' + book.totalChapterNum.toString() + '（' + percent.toString() + '%）';
  }

  /**
   * 上游底部批量条「换源」（BookshelfManageScreen.kt:811 BatchChangeBookSource）：
   * 先校验选中，再拉启用书源开弹层（上游弹层里选源 + 勾迁移项，本端迁移项沿用换源设置）。
   */
  private async openChangeSourceSheet(): Promise<void> {
    if (this.selectedCount() === 0) {
      AppToast.show('请先选择书籍');
      return;
    }
    this.changeSourceList = await this.controller.loadEnabledSources();
    if (this.changeSourceList.length === 0) {
      AppToast.show('没有启用中的书源');
      return;
    }
    this.pendingSourceUrl = '';
    this.sheet = 3;
  }

  /** 确认批量换源：逐本 changeTo，完成后提示成功 / 失败 / 跳过计数 */
  private async confirmChangeSource(): Promise<void> {
    let source: BookSource | null = null;
    for (const item of this.changeSourceList) {
      if (item.bookSourceUrl === this.pendingSourceUrl) {
        source = item;
        break;
      }
    }
    if (source === null) {
      AppToast.show('请选择目标书源');
      return;
    }
    const target: BookSource = source;
    this.sheet = 0;
    this.busy = true;
    await this.controller.batchChangeSource(target);
    this.busy = false;
    this.syncState();
    if (this.uiState.changeSourceError.length > 0) {
      AppToast.show(this.uiState.changeSourceError);
      return;
    }
    AppToast.show(this.uiState.changeSourceMessage);
  }

  private confirmDelete(): void {
    const count: number = this.selectedCount();
    if (count === 0) {
      AppToast.show('请先选择书籍');
      return;
    }
    const params: AlertDialogParamWithButtons = {
      title: '删除书籍？',
      message: '确定要删除选中的 ' + count.toString() + ' 本书吗？章节缓存会一并清除。',
      autoCancel: true,
      primaryButton: {
        value: $r('app.string.cancel'),
        action: () => {
        }
      },
      secondaryButton: {
        value: $r('app.string.delete'),
        fontColor: HosColors.warning,
        action: () => {
          this.deleteSelected();
        }
      }
    };
    this.getUIContext().showAlertDialog(params);
  }

  private async deleteSelected(): Promise<void> {
    this.busy = true;
    try {
      const deleted: number = await this.controller.deleteSelectedBooks();
      this.syncState();
      this.drainEffects();
      AppToast.show('已删除 ' + deleted.toString() + ' 本书');
    } catch (err) {
      Logger.error('deleteSelected failed: ' + (err as Error).message);
      AppToast.show('删除失败');
    } finally {
      this.busy = false;
    }
  }

  private async moveToGroup(groupId: number): Promise<void> {
    if (this.selectedCount() === 0) {
      AppToast.show('请先选择书籍');
      return;
    }
    this.sheet = 0;
    this.busy = true;
    try {
      const moved: boolean = await this.controller.moveSelectedToGroup(groupId);
      this.syncState();
      this.drainEffects();
      AppToast.show(moved ? '已移入分组' : '移入分组失败');
    } finally {
      this.busy = false;
    }
  }

  @Builder
  header() {
    Row() {
      Button($r('app.string.back'))
        .fontSize(HosType.body2)
        .constraintSize({ minHeight: 36 })
        .backgroundColor(HosColors.componentNormal)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
        .onClick(() => {
          this.onBack();
        })
      Column() {
        Text($r('app.string.bookshelf_management'))
          .fontSize(HosType.title4)
          .fontWeight(FontWeight.Medium)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
        Text('已选 ' + this.selectedCount().toString() + ' 项 · ' + this.controller.sortLabel())
          .fontSize(HosType.caption)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Center)

      Button(this.uiState.groupName.length > 0 ? this.uiState.groupName : '分组')
        .fontSize(HosType.body2)
        .constraintSize({ minHeight: 36 })
        .backgroundColor(HosColors.componentNormal)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
        .onClick(() => {
          this.sheet = 1;
        })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 8, bottom: 8 })
  }

  @Builder
  selectionBar() {
    Row({ space: KitTheme.spacing.sm }) {
      Button($r('app.string.select_all'))
        .fontSize(HosType.body3)
        .constraintSize({ minHeight: 32 })
        .layoutWeight(1)
        .backgroundColor(HosColors.componentNormal)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
        .onClick(() => {
          this.controller.selectVisibleBooks();
          this.syncState();
        })
      Button($r('app.string.revert_selection'))
        .fontSize(HosType.body3)
        .constraintSize({ minHeight: 32 })
        .layoutWeight(1)
        .backgroundColor(HosColors.componentNormal)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
        .onClick(() => {
          this.controller.invertVisibleBooks();
          this.syncState();
        })
      Button('清除选择')
        .fontSize(HosType.body3)
        .constraintSize({ minHeight: 32 })
        .layoutWeight(1)
        .backgroundColor(HosColors.componentNormal)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
        .onClick(() => {
          this.controller.clearBookSelection();
          this.syncState();
        })
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 4, bottom: 4 })
  }

  @Builder
  bookRow(book: Book) {
    Row() {
      // 勾选指示用文本字形：ArkUI Checkbox 的 group/name 语义在批量列表里没有收益，且可选态由行点击统一处理
      Text(this.isSelected(book) ? '☑' : '☐')
        .fontSize(HosType.title4)
        .fontColor(this.isSelected(book) ? KitTheme.scheme(this.kitRevision).primary : KitTheme.scheme(this.kitRevision).outline)
        .width(24)
        .textAlign(TextAlign.Center)

      Column() {
        Text(book.name)
          .fontSize(HosType.subtitle1)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text((book.author.length > 0 ? book.author : '未知作者')
          + '  ·  ' + (book.group !== undefined ? '分组 ' + book.group.toString() : '未分组'))
          .fontSize(HosType.caption)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
          .margin({ top: 2 })
        Text(book.latestChapterTitle !== null && book.latestChapterTitle.length > 0
          ? book.latestChapterTitle
          : '暂无最新章节')
          .fontSize(HosType.caption)
          .fontColor(KitTheme.scheme(this.kitRevision).outline)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ top: 2 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .margin({ left: 8 })

      Text(this.progressText(book))
        .fontSize(HosType.caption)
        .fontColor(KitTheme.scheme(this.kitRevision).primary)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 10, bottom: 10 })
    .backgroundColor(this.isSelected(book) ? KitTheme.scheme(this.kitRevision).secondaryContainer : KitTheme.scheme(this.kitRevision).surface)
    .onClick(() => {
      this.controller.toggleBookSelection(book.bookUrl);
      this.syncState();
    })
    // 集成接线（agent-4）：上游书籍行有下拉菜单（含「书籍信息」），本端用长按菜单等价
    .bindContextMenu(this.bookMenu(book), ResponseType.LongPress)
  }

  /** 书籍行菜单：上游「书籍信息」+ 波 3「缓存/停止缓存」（上游 :677 ToggleBookDownload） */
  @Builder
  bookMenu(book: Book) {
    Menu() {
      MenuItem({ content: $r('app.string.book_info') })
        .onClick(() => {
          // 上游 BookshelfManageScreen.kt:826 dispatch(OpenBookInfoPreview(book, inBookshelf=true))；
          // 未入架的候选书由控制器先落搜索表（openBookInfoPreview），选中集内的书都在架。
          this.controller.dispatch(BookshelfManageIntent.openBookInfoPreview(book, true))
            .then((): void => {
              this.drainEffects();
            });
        })
      MenuItem({ content: this.controller.isBookDownloading(book.bookUrl)
        || this.controller.isBookPreparingDownload(book.bookUrl) ? '停止缓存' : '缓存' })
        .onClick(() => {
          this.controller.dispatch(BookshelfManageIntent.of(BookshelfManageIntentKind.TOGGLE_BOOK_DOWNLOAD))
            .then((): void => {
              this.drainEffects();
            });
        })
    }
  }

  @Builder
  bottomBar() {
    Row({ space: KitTheme.spacing.sm }) {
      Button($r('app.string.move_to_group'))
        .fontSize(HosType.body3)
        .constraintSize({ minHeight: 40 })
        .layoutWeight(1)
        .onClick(() => {
          this.sheet = 1;
        })
      Button($r('app.string.delete'))
        .fontSize(HosType.body3)
        .constraintSize({ minHeight: 40 })
        .layoutWeight(1)
        .backgroundColor(HosColors.warning)
        .onClick(() => {
          this.confirmDelete();
        })
      Button($r('app.string.export'))
        .fontSize(HosType.body3)
        .constraintSize({ minHeight: 40 })
        .layoutWeight(1)
        .backgroundColor(HosColors.componentNormal)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
        .onClick(() => {
          this.exportSettings = this.controller.exportSettings();
          this.sheet = 2;
        })
      // 波 3（issue #140 #24）：可见书批量缓存（上游 StartDownloadForVisibleBooks；下载弹层归视图面）
      Button('缓存')
        .fontSize(HosType.body3)
        .constraintSize({ minHeight: 40 })
        .layoutWeight(1)
        .backgroundColor(HosColors.componentNormal)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
        .onClick(() => {
          if (this.selectedCount() === 0) {
            AppToast.show('请先选择书籍');
            return;
          }
          this.controller.dispatch(BookshelfManageIntent.of(BookshelfManageIntentKind.START_DOWNLOAD_FOR_VISIBLE_BOOKS))
            .then((): void => {
              this.syncState();
              this.drainEffects();
            });
        })
      Button($r('app.string.change_origin'))
        .fontSize(HosType.body3)
        .constraintSize({ minHeight: 40 })
        .layoutWeight(1)
        .backgroundColor(HosColors.componentNormal)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
        .onClick(() => {
          this.openChangeSourceSheet();
        })
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 8, bottom: 12 })
    .backgroundColor(KitTheme.scheme(this.kitRevision).surface)
  }

  @Builder
  groupSheet() {
    Column() {
      Text($r('app.string.move_to_group'))
        .fontSize(HosType.subtitle1)
        .fontWeight(FontWeight.Medium)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
        .width('100%')
        .margin({ bottom: 8 })
      ForEach(this.controller.groupOptions(), (option: GroupOption) => {
        Row() {
          Text(option.label)
            .fontSize(HosType.subtitle1)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
            .layoutWeight(1)
          if (this.uiState.groupId === option.groupId) {
            Text('✓')
              .fontSize(HosType.body2)
              .fontColor(KitTheme.scheme(this.kitRevision).primary)
          }
        }
        .width('100%')
        .padding({ top: 12, bottom: 12 })
        .onClick(() => {
          if (this.selectedCount() > 0) {
            this.moveToGroup(option.groupId);
          } else {
            this.controller.changeGroup(option.groupId);
            this.syncState();
            this.sheet = 0;
          }
        })
      }, (option: GroupOption) => option.groupId.toString())
      Text('选中书籍时点分组 = 移入该分组；未选中时点分组 = 切换筛选')
        .fontSize(HosType.caption)
        .fontColor(KitTheme.scheme(this.kitRevision).outline)
        .width('100%')
        .margin({ top: 8 })
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 16, bottom: 24 })
  }

  @Builder
  exportSheet() {
    Column() {
      Text('导出设置')
        .fontSize(HosType.subtitle1)
        .fontWeight(FontWeight.Medium)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
        .width('100%')
        .margin({ bottom: 8 })

      Row() {
        Text($r('app.string.replace_purify'))
          .fontSize(HosType.subtitle1)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.exportSettings.exportUseReplace })
          .onChange((isOn: boolean) => {
            // 本批（Goal #162）：导出开关改走 dispatch 单一入口（上游 SetExportUseReplace :305-:310）
            const intent: BookshelfManageIntent = BookshelfManageIntent.of(BookshelfManageIntentKind.SET_EXPORT_USE_REPLACE);
            intent.enabled = isOn;
            this.controller.dispatch(intent)
              .then((): void => {
                this.exportSettings = this.controller.exportSettings();
                this.drainEffects();
              });
          })
      }
      .width('100%')
      .padding({ top: 8, bottom: 8 })

      Row() {
        Text($r('app.string.export_charset'))
          .fontSize(HosType.subtitle1)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .layoutWeight(1)
        Text(this.exportSettings.exportCharset)
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
      }
      .width('100%')
      .padding({ top: 8, bottom: 8 })

      Row() {
        Text('导出文件名模板')
          .fontSize(HosType.subtitle1)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .layoutWeight(1)
        Text(this.exportSettings.bookExportFileName !== null
          ? this.exportSettings.bookExportFileName
          : '{name} - {author}')
          .fontSize(HosType.body3)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('50%')
      }
      .width('100%')
      .padding({ top: 8, bottom: 8 })

      Row() {
        Text('并行导出')
          .fontSize(HosType.subtitle1)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.exportSettings.parallelExportBook })
          .onChange((isOn: boolean) => {
            // 本批：同上走 dispatch（上游 SetParallelExportBook :342-:346）
            const intent: BookshelfManageIntent = BookshelfManageIntent.of(BookshelfManageIntentKind.SET_PARALLEL_EXPORT_BOOK);
            intent.enabled = isOn;
            this.controller.dispatch(intent)
              .then((): void => {
                this.exportSettings = this.controller.exportSettings();
                this.drainEffects();
              });
          })
      }
      .width('100%')
      .padding({ top: 8, bottom: 8 })

      Row({ space: KitTheme.spacing.md }) {
        Button($r('app.string.cancel'))
          .layoutWeight(1)
          .height(44)
          .backgroundColor(HosColors.componentNormal)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .onClick(() => {
            this.sheet = 0;
          })
        Button('开始导出')
          .layoutWeight(1)
          .height(44)
          .onClick(() => {
            this.startExport();
          })
      }
      .width('100%')
      .margin({ top: 16 })
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 16, bottom: 24 })
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        this.header()
        this.selectionBar()
        List() {
          if (this.uiState.books.length === 0) {
            ListItem() {
              Column() {
                Text('该分组下没有书籍')
                  .fontSize(HosType.body2)
                  .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
              }
              .width('100%')
              .padding({ top: 80 })
            }
          }
          ForEach(this.uiState.books, (book: Book) => {
            ListItem() {
              this.bookRow(book)
            }
          }, (book: Book) => book.bookUrl)
        }
        .width('100%')
        .layoutWeight(1)
        .backgroundColor(KitTheme.scheme(this.kitRevision).background)
        .margin({ bottom: 64 })
      }
      .width('100%')
      .height('100%')

      this.bottomBar()

      if (this.busy) {
        Column() {
          LoadingProgress()
            .width(40)
            .height(40)
            .color(KitTheme.scheme(this.kitRevision).primary)
          if (this.exportProgress.length > 0) {
            Text(this.exportProgress)
              .fontSize(HosType.body2)
              .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
              .margin({ top: 12 })
          }
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor(HosColors.maskLight)
      }
    }
    .width('100%')
    .height('100%')
    .bindSheet(this.sheet !== 0, this.sheetContent(), {
      height: this.sheet === 2 ? 420 : 460,
      dragBar: true,
      showClose: false,
      onDisappear: () => {
        this.sheet = 0;
      }
    })
  }

  @Builder
  changeSourceSheet() {
    Column({ space: KitTheme.spacing.sm }) {
      Text('批量换源')
        .fontSize(HosType.subtitle1)
        .fontWeight(FontWeight.Medium)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
        .width('100%')
      Text('把选中的 ' + this.selectedCount().toString() + ' 本书换到目标书源；本地书与已在该源的书会跳过。')
        .fontSize(HosType.caption)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
        .width('100%')
      List({ space: KitTheme.spacing.xs }) {
        ForEach(this.changeSourceList, (item: BookSource) => {
          ListItem() {
            Row() {
              Text(item.bookSourceName)
                .fontSize(HosType.body2)
                .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
                .layoutWeight(1)
              Text(this.pendingSourceUrl === item.bookSourceUrl ? '已选' : '')
                .fontSize(HosType.caption)
                .fontColor(KitTheme.scheme(this.kitRevision).primary)
            }
            .width('100%')
            .constraintSize({ minHeight: 44 })
            .padding({ left: KitTheme.spacing.md, right: KitTheme.spacing.md })
          }
          .onClick(() => {
            this.pendingSourceUrl = item.bookSourceUrl;
          })
        }, (item: BookSource) => item.bookSourceUrl)
      }
      .layoutWeight(1)
      .width('100%')
      Button('开始换源')
        .width('100%')
        .constraintSize({ minHeight: 44 })
        .enabled(this.pendingSourceUrl.length > 0)
        .onClick(() => {
          this.confirmChangeSource();
        })
    }
    .width('100%')
    .height('100%')
    .padding(KitTheme.spacing.md)
  }

  @Builder
  sheetContent() {
    Column() {
      if (this.sheet === 2) {
        this.exportSheet()
      } else if (this.sheet === 3) {
        this.changeSourceSheet()
      } else {
        this.groupSheet()
      }
    }
    .width('100%')
  }
}