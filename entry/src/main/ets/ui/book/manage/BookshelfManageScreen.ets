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
import { HosColors, HosRadius, HosType } from '../../theme/HosTokens';
import { AppToast, AppIcons, DropdownRow, SwitchRow } from '../../common';
import { picker } from '@kit.CoreFileKit';
import { AppModule } from '../../../di/AppModule';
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
 *   已实现：多选（跨分组）、分组筛选（顶栏筛选菜单）、移入分组、删除书籍（含章节缓存）、
 *          导出设置读写（导出面板全量控件：类型/字符集下拉 + 自定义字符集/文件名模板 + 6 开关，
 *          Goal #162）、导出执行（issue #155：picker 选位 + service/bookexport 组装 + 落盘）、
 *          批量换源（BookshelfManageController.batchChangeSource → domain ChangeBookSourceUseCase.batchChangeTo）、
 *          下载全部/停止（顶栏更多菜单）、缓存选中（底栏确认后 DOWNLOAD_BOOKS）、日志弹层（Logger 缓冲）、
 *          行内缓存章数/失败文案/删除下载任务、书源管理入口（书架更多菜单，上游 MainRouteSourceManage）。
 *   未移植：批量换源的「候选预览」弹层（控制器在位，入口待视图批次）。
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
  /** 顶栏搜索关键字（上游 searchKey，「筛选书名/作者/书源/分组」） */
  @State searchKey: string = '';
  /** 顶栏搜索激活态（上游 isSearchMode） */
  @State searchMode: boolean = false;
  /** 导出面板目标书籍集合（exportAll = 全部；底栏导出 = 选中；上游 exportSheetBooks） */
  @State exportSheetBooks: Book[] = [];
  /** 导出面板文本分支（上游 exportSheetBooks.any { !it.isImage }） */
  @State exportPanelTextMode: boolean = true;
  /** 导出目录展示文案（上游 ACache exportBookPathKey 的等价读数） */
  @State exportFolderText: string = '';
  /** 文件名模板输入（上游 exportFileNameInput） */
  @State exportFileNameInput: string = '';
  /** 字符集输入（上游 exportCharsetInput） */
  @State exportCharsetInput: string = '';
  /** 日志弹层数据（上游 AppLogSheet 的 LogEntry 列表） */
  @State logLines: string[] = [];
  /** 文件名模板输入弹层开关（上游 showExportFileNameDialog） */
  @State showExportFileNameDialog: boolean = false;
  /** 字符集输入弹层开关（上游 showCharsetDialog） */
  @State showCharsetDialog: boolean = false;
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
  /** 上游书架更多菜单「书源管理」（MainRouteSourceManage）：由宿主导航 */
  onOpenSourceManage: () => void = () => {};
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
    const books: Book[] = this.exportSheetBooks.slice();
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

  /** 上游 exportAll（BookshelfManageScreen.kt:361-363）：全部书进导出面板 */
  private openExportSheet(books: Book[]): void {
    if (books.length === 0) {
      AppToast.show('没有可导出的书籍');
      return;
    }
    let textMode: boolean = false;
    for (const item of books) {
      if (!Book.isImage(item)) {
        textMode = true;
        break;
      }
    }
    this.exportSheetBooks = books;
    this.exportPanelTextMode = textMode;
    this.exportFileNameInput = this.exportSettings.bookExportFileName ?? '';
    this.exportCharsetInput = this.exportSettings.exportCharset;
    this.sheet = 2;
  }

  /** 上游 AppLogSheet（showLogSheet = true，:905 附近）：读 Logger 环形缓冲 */
  private openLogSheet(): void {
    this.logLines = Logger.snapshot();
    this.sheet = 4;
  }

  /** 上游 ListScaffold onSearchToggle（:467-472）：关闭搜索时清关键字 */
  private toggleSearch(active: boolean): void {
    this.searchMode = active;
    if (!active) {
      this.searchKey = '';
    }
  }

  /** 行内缓存章数（上游 remember { viewModel.getCacheCount(book.bookUrl) ?: 0 }，FastScrollLazyColumn 行内） */
  private cacheCountText(book: Book): string {
    const count: number | undefined = this.controller.getCacheCount(book.bookUrl);
    return (count ?? 0).toString() + ' 章';
  }

  /** 行内下载失败文案（上游 getDownloadFailureMessage → stringResource(cache_download_failed, it)） */
  private downloadFailureText(book: Book): string {
    const message: string | null = this.controller.getDownloadFailureMessage(book.bookUrl);
    return message === null ? '' : '缓存失败：' + message;
  }

  /** 上游顶栏「Download all」（dropDownMenuContent 第一项）：运行中=StopDownload，否则确认后 DownloadBooks */
  private onDownloadAllClicked(): void {
    if (this.controller.isDownloadRunning()) {
      this.controller.dispatch(BookshelfManageIntent.of(BookshelfManageIntentKind.STOP_DOWNLOAD))
        .then((): void => {
          this.drainEffects();
        });
      return;
    }
    const urls: string[] = [];
    for (const book of this.uiState.books) {
      urls.push(book.bookUrl);
    }
    const params: AlertDialogParamWithButtons = {
      title: '下载全部',
      message: '全部书籍加入缓存队列？共 ' + urls.length.toString() + ' 本。',
      autoCancel: true,
      primaryButton: {
        value: $r('app.string.cancel'),
        action: () => {
        }
      },
      secondaryButton: {
        value: '下载全部',
        action: () => {
          const intent: BookshelfManageIntent = BookshelfManageIntent.of(BookshelfManageIntentKind.DOWNLOAD_BOOKS);
          intent.bookUrls = urls;
          intent.downloadAllChapters = false;
          this.controller.dispatch(intent).then((): void => {
            this.drainEffects();
          });
        }
      }
    };
    this.getUIContext().showAlertDialog(params);
  }

  /** 上游「缓存选中」fab（fabItems 第 3 项，:385-395）：确认后 DOWNLOAD_BOOKS(选中, 全部章节) */
  private confirmCacheSelected(): void {
    const books: Book[] = this.uiState.selectedBooks.slice();
    if (books.length === 0) {
      AppToast.show('请先选择书籍');
      return;
    }
    const urls: string[] = [];
    for (const book of books) {
      urls.push(book.bookUrl);
    }
    const params: AlertDialogParamWithButtons = {
      title: '缓存选中',
      message: '选中的 ' + books.length.toString() + ' 本书加入缓存队列？',
      autoCancel: true,
      primaryButton: {
        value: $r('app.string.cancel'),
        action: () => {
        }
      },
      secondaryButton: {
        value: '缓存',
        action: () => {
          const intent: BookshelfManageIntent = BookshelfManageIntent.of(BookshelfManageIntentKind.DOWNLOAD_BOOKS);
          intent.bookUrls = urls;
          intent.downloadAllChapters = true;
          this.controller.dispatch(intent).then((): void => {
            this.drainEffects();
          });
        }
      }
    };
    this.getUIContext().showAlertDialog(params);
  }

  /** 上游 ListScaffold export_folder（TinyClickableSettingItem :1057-1064）：picker 选目录 */
  private async pickExportFolder(): Promise<void> {
    const context: common.UIAbilityContext = AppModule.context;
    const options: picker.DocumentSelectOptions = new picker.DocumentSelectOptions();
    const uris: string[] = await new picker.DocumentViewPicker(context).select(options);
    this.exportFolderText = uris.length > 0 ? uris[0] : '';
  }

  /** 上游 SetBookExportFileName 确认（AppAlertDialog onConfirm :1252-1256） */
  private applyExportFileName(): void {
    const intent: BookshelfManageIntent = BookshelfManageIntent.of(BookshelfManageIntentKind.SET_BOOK_EXPORT_FILE_NAME);
    intent.exportFileName = this.exportFileNameInput.length > 0 ? this.exportFileNameInput : null;
    this.controller.dispatch(intent).then((): void => {
      this.exportSettings = this.controller.exportSettings();
      this.drainEffects();
    });
  }

  /** 上游 SetExportCharset 确认（AppAlertDialog onConfirm :1289-1296，空串回退 UTF-8） */
  private applyExportCharset(): void {
    const intent: BookshelfManageIntent = BookshelfManageIntent.of(BookshelfManageIntentKind.SET_EXPORT_CHARSET);
    intent.exportCharset = this.exportCharsetInput.trim().length > 0 ? this.exportCharsetInput.trim() : 'UTF-8';
    this.controller.dispatch(intent).then((): void => {
      this.exportSettings = this.controller.exportSettings();
      this.drainEffects();
    });
  }

  /** 行内书源名（上游行元信息 originName；空回退 origin，再回退本地） */
  private originText(book: Book): string {
    if (book.originName !== undefined && book.originName.length > 0) {
      return book.originName;
    }
    if (book.origin !== undefined && book.origin.length > 0) {
      return book.origin;
    }
    return '本地书籍';
  }

  /** 顶栏搜索过滤（上游 filteredBooks：书名/作者/书源/分组包含，searchKey 空时全量） */
  private visibleBooks(): Book[] {
    const key: string = this.searchKey.trim().toLowerCase();
    if (key.length === 0) {
      return this.uiState.books;
    }
    const out: Book[] = [];
    const options: GroupOption[] = this.controller.groupOptions();
    for (const book of this.uiState.books) {
      let groupLabel: string = '';
      for (const option of options) {
        if (option.groupId === book.group) {
          groupLabel = option.label.toLowerCase();
          break;
        }
      }
      const name: string = book.name.toLowerCase();
      const author: string = book.author.toLowerCase();
      const origin: string = (book.origin ?? '').toLowerCase();
      if (name.indexOf(key) >= 0 || author.indexOf(key) >= 0
        || origin.indexOf(key) >= 0 || groupLabel.indexOf(key) >= 0) {
        out.push(book);
      }
    }
    return out;
  }

  @Builder
  header() {
    Row() {
      // 上游 ListScaffold 自带返回；搜索激活时返回=退出搜索（onBackClick 语义，:467）
      Button(this.searchMode ? $r('app.string.cancel') : $r('app.string.back'))
        .fontSize(HosType.body2)
        .constraintSize({ minHeight: 36 })
        .backgroundColor(HosColors.componentNormal)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
        .onClick(() => {
          if (this.searchMode) {
            this.toggleSearch(false);
          } else {
            this.onBack();
          }
        })
      if (this.searchMode) {
        // 上游 ListScaffold 搜索框（onSearchQueryChange，占位「筛选书名/作者/书源/分组」:504）
        Search({ value: $$this.searchKey, placeholder: '筛选书名/作者/书源/分组' })
          .layoutWeight(1)
          .height(36)
          .onChange((value: string) => {
            this.searchKey = value;
          })
      } else {
        Column() {
          Text(this.uiState.groupName.length > 0 ? this.uiState.groupName
            : $r('app.string.bookshelf_management'))
            .fontSize(HosType.title4)
            .fontWeight(FontWeight.Medium)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          Text('已选 ' + this.selectedCount().toString() + ' 项 · ' + this.controller.sortLabel())
            .fontSize(HosType.caption)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Center)
      }

      // 上游顶栏 actions（topBarActions :484-514）：组列表非空才显示筛选；本端恒显入口 + 更多菜单
      Button(AppIcons.CHEVRON_DOWN)
        .fontSize(HosType.subtitle1)
        .constraintSize({ minHeight: 36, minWidth: 36 })
        .backgroundColor(HosColors.componentNormal)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
        .id('manage.groupFilter')
        .accessibilityText($r('app.string.a11y_group_filter'))
        .bindMenu(this.groupFilterMenu())
      Button(AppIcons.MORE)
        .fontSize(HosType.subtitle1)
        .constraintSize({ minHeight: 36, minWidth: 36 })
        .backgroundColor(HosColors.componentNormal)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
        .id('manage.more')
        .bindMenu(this.moreMenu())
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 8, bottom: 8 })
  }

  /** 上游 topBarActions 的 RoundDropdownMenu（:487-513）：分组筛选，点项 dispatch ChangeGroup */
  @Builder
  groupFilterMenu() {
    Menu() {
      ForEach(this.controller.groupOptions(), (option: GroupOption) => {
        MenuItem({ content: option.label })
          .contentFontColor(this.uiState.groupId === option.groupId
            ? KitTheme.scheme(this.kitRevision).primary : KitTheme.scheme(this.kitRevision).onSurface)
          .onClick(() => {
            this.controller.changeGroup(option.groupId);
            this.syncState();
          })
      }, (option: GroupOption) => 'menu-' + option.groupId.toString())
    }
  }

  /** 上游 dropDownMenuContent（:516-546）：Download all / Export all / 分隔 / Log */
  @Builder
  moreMenu() {
    Menu() {
      MenuItem({ content: $r('app.string.download_all') })
        .onClick(() => {
          this.onDownloadAllClicked();
        })
      MenuItem({ content: $r('app.string.export_all') })
        .onClick(() => {
          this.openExportSheet(this.uiState.books);
        })
      MenuItem({ content: $r('app.string.log') })
        .onClick(() => {
          this.openLogSheet();
        })
    }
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
        // 上游行内元信息（FastScrollLazyColumn itemsIndexed :547-560）：书源名 + 缓存章数 + 失败文案
        Text(this.originText(book) + ' · ' + this.cacheCountText(book))
          .fontSize(HosType.caption)
          .fontColor(KitTheme.scheme(this.kitRevision).outline)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ top: 2 })
        if (this.downloadFailureText(book).length > 0) {
          Text(this.downloadFailureText(book))
            .fontSize(HosType.caption)
            .fontColor(HosColors.warning)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: 2 })
        }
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
      // 上游 DeleteBookDownload（dispatch :245 CacheBook.remove）：清除该书的下载任务
      MenuItem({ content: '删除下载任务' })
        .onClick(() => {
          const intent: BookshelfManageIntent = BookshelfManageIntent.of(BookshelfManageIntentKind.DELETE_BOOK_DOWNLOAD);
          intent.bookUrl = book.bookUrl;
          this.controller.dispatch(intent).then((): void => {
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
      // 波 3（issue #140 #24）：可见书批量缓存；本批改走确认弹层 + DOWNLOAD_BOOKS(全部章节)
      //   （上游 fabItems 第 3 项「缓存选中」BookshelfManageScreen.kt:385-395 的语义承接）
      Button('缓存')
        .fontSize(HosType.body3)
        .constraintSize({ minHeight: 40 })
        .layoutWeight(1)
        .backgroundColor(HosColors.componentNormal)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
        .id('manage.cacheSelected')
        .onClick(() => {
          this.confirmCacheSelected();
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
      // 上游书架更多菜单「书源管理」（MainRouteSourceManage 语义，Goal #162 入口项）
      Button('书源')
        .fontSize(HosType.body3)
        .constraintSize({ minHeight: 40 })
        .layoutWeight(1)
        .backgroundColor(HosColors.componentNormal)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
        .id('manage.sourceEntry')
        .accessibilityText('书源管理')
        .onClick(() => {
          this.onOpenSourceManage();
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

      if (this.exportPanelTextMode) {
        Scroll() {
          Column() {
            // 上游 TinyDropdownSettingItem export_type（:1043-1060，txt/epub）
            DropdownRow({
              title: $r('app.string.export_type'),
              selectedValue: this.exportSettings.exportType.toString(),
              displayEntries: ['txt', 'epub'],
              entryValues: ['0', '1'],
              onValueChange: (value: string) => {
                const intent: BookshelfManageIntent = BookshelfManageIntent.of(BookshelfManageIntentKind.SET_EXPORT_TYPE);
                intent.exportType = Number.parseInt(value, 10);
                this.controller.dispatch(intent).then((): void => {
                  this.exportSettings = this.controller.exportSettings();
                  this.drainEffects();
                });
              }
            })
            // 上游 TinyDropdownSettingItem export_charset（:1061-1072，commonCharsets）
            DropdownRow({
              title: $r('app.string.export_charset'),
              selectedValue: this.exportSettings.exportCharset,
              displayEntries: ['UTF-8', 'GBK', 'GB2312', 'GB18030', 'Big5', 'UTF-16'],
              entryValues: ['UTF-8', 'GBK', 'GB2312', 'GB18030', 'Big5', 'UTF-16'],
              onValueChange: (value: string) => {
                const intent: BookshelfManageIntent = BookshelfManageIntent.of(BookshelfManageIntentKind.SET_EXPORT_CHARSET);
                intent.exportCharset = value;
                this.controller.dispatch(intent).then((): void => {
                  this.exportSettings = this.controller.exportSettings();
                  this.drainEffects();
                });
              }
            })
            // 上游 TinyClickableSettingItem「自定义字符集」（:1073-1081）
            Row() {
              Column() {
                Text('自定义字符集')
                  .fontSize(HosType.subtitle1)
                  .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
                Text(this.exportSettings.exportCharset)
                  .fontSize(HosType.body3)
                  .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
                  .margin({ top: 2 })
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
            }
            .width('100%')
            .padding({ top: 10, bottom: 10 })
            .onClick(() => {
              this.exportCharsetInput = this.exportSettings.exportCharset;
              this.showCharsetDialog = true;
            })
            // 上游 TinyClickableSettingItem export_folder（:1057-1064）
            Row() {
              Column() {
                Text($r('app.string.export_folder'))
                  .fontSize(HosType.subtitle1)
                  .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
                Text(this.exportFolderText.length > 0 ? this.exportFolderText : '未选择')
                  .fontSize(HosType.body3)
                  .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .margin({ top: 2 })
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
            }
            .width('100%')
            .padding({ top: 10, bottom: 10 })
            .onClick(() => {
              this.pickExportFolder();
            })
            // 上游 TinyClickableSettingItem export_file_name（:1083-1091）
            Row() {
              Column() {
                Text($r('app.string.export_file_name'))
                  .fontSize(HosType.subtitle1)
                  .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
                Text(this.exportSettings.bookExportFileName !== null
                  ? this.exportSettings.bookExportFileName
                  : '{name} - {author}')
                  .fontSize(HosType.body3)
                  .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .margin({ top: 2 })
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
            }
            .width('100%')
            .padding({ top: 10, bottom: 10 })
            .onClick(() => {
              this.exportFileNameInput = this.exportSettings.bookExportFileName ?? '';
              this.showExportFileNameDialog = true;
            })
            // 上游 TinySwitchSettingItem ×6（:1101-1160）
            SwitchRow({
              title: '替换净化',
              checked: this.exportSettings.exportUseReplace,
              rowKey: 'exportUseReplace',
              onCheckedChange: (value: boolean) => {
                const intent: BookshelfManageIntent = BookshelfManageIntent.of(BookshelfManageIntentKind.SET_EXPORT_USE_REPLACE);
                intent.enabled = value;
                this.controller.dispatch(intent).then((): void => {
                  this.exportSettings = this.controller.exportSettings();
                  this.drainEffects();
                });
              }
            })
            SwitchRow({
              title: '自定义导出',
              checked: this.exportSettings.enableCustomExport,
              rowKey: 'enableCustomExport',
              onCheckedChange: (value: boolean) => {
                const intent: BookshelfManageIntent = BookshelfManageIntent.of(BookshelfManageIntentKind.SET_ENABLE_CUSTOM_EXPORT);
                intent.enabled = value;
                this.controller.dispatch(intent).then((): void => {
                  this.exportSettings = this.controller.exportSettings();
                  this.drainEffects();
                });
              }
            })
            SwitchRow({
              title: '导出包含章节名',
              checked: !this.exportSettings.exportNoChapterName,
              rowKey: 'exportNoChapterName',
              onCheckedChange: (value: boolean) => {
                const intent: BookshelfManageIntent = BookshelfManageIntent.of(BookshelfManageIntentKind.SET_EXPORT_NO_CHAPTER_NAME);
                intent.enabled = !value;
                this.controller.dispatch(intent).then((): void => {
                  this.exportSettings = this.controller.exportSettings();
                  this.drainEffects();
                });
              }
            })
            SwitchRow({
              title: '导出到WebDav',
              checked: this.exportSettings.exportToWebDav,
              rowKey: 'exportToWebDav',
              onCheckedChange: (value: boolean) => {
                const intent: BookshelfManageIntent = BookshelfManageIntent.of(BookshelfManageIntentKind.SET_EXPORT_TO_WEB_DAV);
                intent.enabled = value;
                this.controller.dispatch(intent).then((): void => {
                  this.exportSettings = this.controller.exportSettings();
                  this.drainEffects();
                });
              }
            })
            SwitchRow({
              title: '导出插图文件',
              checked: this.exportSettings.exportPictureFile,
              rowKey: 'exportPictureFile',
              onCheckedChange: (value: boolean) => {
                const intent: BookshelfManageIntent = BookshelfManageIntent.of(BookshelfManageIntentKind.SET_EXPORT_PICTURE_FILE);
                intent.enabled = value;
                this.controller.dispatch(intent).then((): void => {
                  this.exportSettings = this.controller.exportSettings();
                  this.drainEffects();
                });
              }
            })
            SwitchRow({
              title: '并行导出',
              checked: this.exportSettings.parallelExportBook,
              rowKey: 'parallelExportBook',
              onCheckedChange: (value: boolean) => {
                const intent: BookshelfManageIntent = BookshelfManageIntent.of(BookshelfManageIntentKind.SET_PARALLEL_EXPORT_BOOK);
                intent.enabled = value;
                this.controller.dispatch(intent).then((): void => {
                  this.exportSettings = this.controller.exportSettings();
                  this.drainEffects();
                });
              }
            })
          }
          .width('100%')
        }
        .layoutWeight(1)
        .align(Alignment.Top)
        .scrollBar(BarState.Auto)
      } else {
        // 漫画分支（上游 :1164-1232）：格式下拉 + 导出清单
        Column() {
          DropdownRow({
            title: $r('app.string.feature_manga_export_format'),
            selectedValue: this.exportSettings.mangaExportFormat,
            displayEntries: ['文件夹', 'CBZ'],
            entryValues: ['folder', 'cbz'],
            onValueChange: (value: string) => {
              const intent: BookshelfManageIntent = BookshelfManageIntent.of(BookshelfManageIntentKind.SET_MANGA_EXPORT_FORMAT);
              intent.exportFormat = value;
              this.controller.dispatch(intent).then((): void => {
                this.exportSettings = this.controller.exportSettings();
                this.drainEffects();
              });
            }
          })
          Text('本次导出（' + this.exportSheetBooks.length.toString() + ' 本）')
            .fontSize(HosType.body2)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
            .width('100%')
            .margin({ top: 8, bottom: 4 })
          List({ space: KitTheme.spacing.xs }) {
            ForEach(this.exportSheetBooks, (item: Book) => {
              ListItem() {
                Text(item.name)
                  .fontSize(HosType.body2)
                  .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .width('100%')
                  .padding({ top: 6, bottom: 6 })
              }
            }, (item: Book) => item.bookUrl)
          }
          .layoutWeight(1)
          .width('100%')
        }
        .layoutWeight(1)
      }

      Row({ space: KitTheme.spacing.md }) {
        Button($r('app.string.cancel'))
          .layoutWeight(1)
          .height(44)
          .backgroundColor(HosColors.componentNormal)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .onClick(() => {
            this.sheet = 0;
          })
        Button($r('app.string.export'))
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
                Text(this.searchKey.trim().length > 0 ? '没有匹配的书籍' : '该分组下没有书籍')
                  .fontSize(HosType.body2)
                  .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
              }
              .width('100%')
              .padding({ top: 80 })
            }
          }
          ForEach(this.visibleBooks(), (book: Book) => {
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

      if (this.showExportFileNameDialog) {
        this.exportFileNameDialog()
      }
      if (this.showCharsetDialog) {
        this.exportCharsetDialog()
      }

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

  /** 上游 AppLogSheet（ui/widget/components/log/AppLogSheet.kt）：运行日志 + 清空 */
  @Builder
  logSheet() {
    Column() {
      Row() {
        Text($r('app.string.log'))
          .fontSize(HosType.subtitle1)
          .fontWeight(FontWeight.Medium)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .layoutWeight(1)
        Button('清空')
          .fontSize(HosType.body2)
          .constraintSize({ minHeight: 32 })
          .backgroundColor(HosColors.componentNormal)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .id('manage.logClear')
          .onClick(() => {
            Logger.clear();
            this.logLines = [];
          })
      }
      .width('100%')
      .margin({ bottom: 8 })
      List({ space: KitTheme.spacing.xs }) {
        ForEach(this.logLines, (line: string, index: number) => {
          ListItem() {
            Text(line)
              .fontSize(HosType.caption)
              .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
              .width('100%')
          }
        }, (line: string, index: number) => index.toString() + '-' + line)
      }
      .layoutWeight(1)
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20, top: 16, bottom: 24 })
  }

  /** 文件名模板输入弹层（上游 AppAlertDialog showExportFileNameDialog，:1220-1236） */
  @Builder
  exportFileNameDialog() {
    Column() {
      Column() {
        Text($r('app.string.export_file_name'))
          .fontSize(HosType.subtitle1)
          .fontWeight(FontWeight.Medium)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .width('100%')
        Text('支持 {name} {author} 占位')
          .fontSize(HosType.caption)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
          .width('100%')
          .margin({ top: 4 })
        TextInput({ text: this.exportFileNameInput, placeholder: '{name} - {author}' })
          .height(40)
          .fontSize(HosType.body2)
          .backgroundColor(HosColors.textFieldBackground)
          .margin({ top: 10 })
          .onChange((value: string) => {
            this.exportFileNameInput = value;
          })
        Row({ space: KitTheme.spacing.md }) {
          Button($r('app.string.cancel'))
            .layoutWeight(1)
            .height(40)
            .backgroundColor(HosColors.componentNormal)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
            .onClick(() => {
              this.showExportFileNameDialog = false;
            })
          Button($r('app.string.ok'))
            .layoutWeight(1)
            .height(40)
            .onClick(() => {
              this.showExportFileNameDialog = false;
              this.applyExportFileName();
            })
        }
        .width('100%')
        .margin({ top: 14 })
      }
      .width('86%')
      .padding(KitTheme.spacing.xl)
      .borderRadius(HosRadius.dialog)
      .backgroundColor(HosColors.dialogBackground)
      .onClick(() => {
        // 吃掉冒泡，防止点卡片关掉弹层
      })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor(HosColors.maskLight)
    .onClick(() => {
      this.showExportFileNameDialog = false;
    })
  }

  /** 字符集输入弹层（上游 AppAlertDialog showCharsetDialog，:1238-1300，空串回退 UTF-8） */
  @Builder
  exportCharsetDialog() {
    Column() {
      Column() {
        Text($r('app.string.set_charset'))
          .fontSize(HosType.subtitle1)
          .fontWeight(FontWeight.Medium)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .width('100%')
        TextInput({ text: this.exportCharsetInput, placeholder: 'UTF-8' })
          .height(40)
          .fontSize(HosType.body2)
          .backgroundColor(HosColors.textFieldBackground)
          .margin({ top: 10 })
          .onChange((value: string) => {
            this.exportCharsetInput = value;
          })
        Row({ space: KitTheme.spacing.md }) {
          Button($r('app.string.cancel'))
            .layoutWeight(1)
            .height(40)
            .backgroundColor(HosColors.componentNormal)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
            .onClick(() => {
              this.showCharsetDialog = false;
            })
          Button($r('app.string.ok'))
            .layoutWeight(1)
            .height(40)
            .onClick(() => {
              this.showCharsetDialog = false;
              this.applyExportCharset();
            })
        }
        .width('100%')
        .margin({ top: 14 })
      }
      .width('86%')
      .padding(KitTheme.spacing.xl)
      .borderRadius(HosRadius.dialog)
      .backgroundColor(HosColors.dialogBackground)
      .onClick(() => {
        // 吃掉冒泡
      })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor(HosColors.maskLight)
    .onClick(() => {
      this.showCharsetDialog = false;
    })
  }

  @Builder
  sheetContent() {
    Column() {
      if (this.sheet === 2) {
        this.exportSheet()
      } else if (this.sheet === 3) {
        this.changeSourceSheet()
      } else if (this.sheet === 4) {
        this.logSheet()
      } else {
        this.groupSheet()
      }
    }
    .width('100%')
  }
}