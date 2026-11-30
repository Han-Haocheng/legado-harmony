import { ReadTheme } from '../../../common/Constants';
import { WidgetColors } from '../../widget/WidgetTheme';
import { EmptyMessage } from '../../widget/components/EmptyMessage';
import { AppText, AppTextStyle } from '../../widget/components/AppText';
import { BookshelfGridItem, BookshelfListItem } from './BookItem';
import { BookUiItem, BookshelfGroupUi } from './BookshelfModels';
import { BookshelfEffect, BookshelfEffectKind, BookshelfIntent, BookshelfIntentKind, BookshelfUiState } from './BookshelfContract';
import {
  BookshelfViewModel, SHELF_ORDER_ASC, SHELF_ORDER_DESC, SHELF_SORT_ADDED, SHELF_SORT_AUTHOR,
  SHELF_SORT_DOUBLE, SHELF_SORT_LATEST, SHELF_SORT_MANUAL, SHELF_SORT_NAME, SHELF_SORT_TIME,
  shelfSortLabel
} from './BookshelfViewModel';
import { ListDataSource } from '../routes/ListDataSource';

/**
 * 书架页。上游：ui/main/bookshelf/BookshelfScreen.kt（1,889 行）
 *
 * 骨架按 docs/ui-baseline.md §3 套模板（2026-11-30 用户口径）：
 *   顶栏     Navigation.title() + menus()（SymbolGlyph 图标 + bindMenu 更多）
 *   分组条   Tabs({ barMode: Scrollable }) + SubTabBarStyle（上游 FilterChip/TabRow）
 *   书籍区   Refresh + Grid/GridItem + LazyForEach（稳定 key = bookUrl）；列表模式 List + LazyForEach
 *   搜索     Search 组件（输入即时过滤）
 *   图标     SymbolGlyph（ellipsis 在本 SDK 无对应符号，用 line_3_horizontal）
 *   空态     EmptyMessage（保持旧文案「书架还是空的，点右上角导入本地书籍」）
 *
 * 数据口径全部走数据面：
 *   分组过滤/搜索 → data/repository/BookshelfQuery.ets（上游 BookDao.flowByUserGroup + matchesSearchKey）
 *   排序         → data/repository/BookshelfRepository.ets（上游 sortBooks，1:1）
 * 页面只做渲染与事件分发，不再自己写过滤/比较器。
 */
const SHEET_NONE: number = 0;
const SHEET_SORT: number = 1;
const SHEET_GROUP: number = 2;
const SHEET_MOVE: number = 3;

const SHELF_SORT_OPTIONS: number[] = [
  SHELF_SORT_TIME, SHELF_SORT_LATEST, SHELF_SORT_NAME, SHELF_SORT_MANUAL, SHELF_SORT_DOUBLE,
  SHELF_SORT_AUTHOR, SHELF_SORT_ADDED
];

@Component
export struct BookshelfScreen {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @State state: BookshelfUiState = new BookshelfUiState();
  @State searchOpen: boolean = false;
  @State groupIndex: number = 0;
  @State refreshing: boolean = false;
  /** 底部弹层：0 无 / 1 排序 / 2 新建分组 / 3 移到分组（一个 bindSheet 按模式切内容） */
  @State sheetMode: number = SHEET_NONE;
  @State groupDraft: string = '';
  /** 长按菜单（bindMenu 的 isShow + 目标 url，不用坐标） */
  @State menuUrl: string = '';
  @State moveTargetUrls: string[] = [];
  /** 网格列数（按宽度断点：<400 → 3，<600 → 4，否则 5） */
  @State columnCount: number = 3;
  @StorageLink('shelfSortCode') sortCode: number = SHELF_SORT_TIME;
  @StorageLink('shelfSortOrder') sortOrder: number = SHELF_ORDER_DESC;
  @StorageLink('shelfLayout') shelfLayout: number = 0;

  onOpenInfo: (bookUrl: string) => void = () => {};
  onOpenShelfSearch: () => void = () => {};
  onOpenBookshelfManage: (groupId: number) => void = () => {};
  onOpenBackup: () => void = () => {};
  onOpenReplaceRules: () => void = () => {};
  onOpenTxtTocRule: () => void = () => {};
  onOpenSourceSearch: () => void = () => {};
  onOpenSourceManage: () => void = () => {};
  onOpenWebServiceTab: () => void = () => {};

  private viewModel: BookshelfViewModel = new BookshelfViewModel(this.state);
  /** 每个分组一份 LazyForEach 数据源（全部 + 各分组），reload 后整批重建 */
  private sources: Map<number, ListDataSource> = new Map<number, ListDataSource>();

  aboutToAppear(): void {
    this.viewModel.onChanged = (): void => {
      this.rebuildSources();
      this.state = this.viewModel.state;
    };
    this.viewModel.onEffect = (effect: BookshelfEffect): void => {
      this.handleEffect(effect);
    };
    this.state.sort = this.sortCode;
    this.state.sortAscending = this.sortOrder === SHELF_ORDER_ASC;
    this.state.gridMode = this.shelfLayout === 0;
    this.viewModel.load();
  }

  private handleEffect(effect: BookshelfEffect): void {
    if (effect.kind === BookshelfEffectKind.SHOW_TOAST) {
      this.getUIContext().getPromptAction().showToast({ message: effect.message, duration: 1800 });
    } else if (effect.kind === BookshelfEffectKind.OPEN_BOOK) {
      this.onOpenInfo(effect.bookUrl);
    }
  }

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  private dispatch(intent: BookshelfIntent): void {
    this.viewModel.onIntent(intent);
  }

  /** 全部分组 id（0 = 全部）+ 各分组，供数据源与 Tab 共用一份顺序 */
  private groupIds(): number[] {
    const ids: number[] = [0];
    for (const group of this.state.groups) {
      ids.push(group.groupId);
    }
    return ids;
  }

  private rebuildSources(): void {
    const next: Map<number, ListDataSource> = new Map<number, ListDataSource>();
    for (const gid of this.groupIds()) {
      const items: BookUiItem[] = this.viewModel.booksFor(gid);
      const objs: Object[] = [];
      for (const item of items) {
        objs.push(item);
      }
      const source: ListDataSource = new ListDataSource(objs);
      next.set(gid, source);
    }
    this.sources = next;
  }

  private sourceFor(gid: number): ListDataSource {
    const source: ListDataSource | undefined = this.sources.get(gid);
    if (source === undefined) {
      return new ListDataSource([]);
    }
    return source;
  }

  private columnsTemplate(): string {
    let template: string = '';
    for (let i: number = 0; i < this.columnCount; i++) {
      template = template + '1fr ';
    }
    return template.trim();
  }

  private onAreaChanged(newWidth: number): void {
    let cols: number = 3;
    if (newWidth >= 600) {
      cols = 5;
    } else if (newWidth >= 400) {
      cols = 4;
    }
    if (cols !== this.columnCount) {
      this.columnCount = cols;
    }
  }

  private onTap(item: BookUiItem): void {
    if (this.state.editMode) {
      const intent: BookshelfIntent = BookshelfIntent.of(BookshelfIntentKind.TOGGLE_BOOK_SELECTION);
      intent.bookUrl = item.bookUrl;
      this.dispatch(intent);
      return;
    }
    this.onOpenInfo(item.bookUrl);
  }

  /** 长按：编辑模式外弹条目菜单（上游 BookshelfScreen 长按菜单） */
  private onLongPress(item: BookUiItem): void {
    if (this.state.editMode) {
      return;
    }
    this.menuUrl = item.bookUrl;
  }

  private async refresh(): Promise<void> {
    await this.viewModel.onIntent(BookshelfIntent.of(BookshelfIntentKind.REFRESH_ALL));
    this.refreshing = false;
  }

  private applySort(code: number): void {
    this.sortCode = code;
    const intent: BookshelfIntent = BookshelfIntent.of(BookshelfIntentKind.CHANGE_SORT);
    intent.sort = code;
    this.dispatch(intent);
    this.sheetMode = SHEET_NONE;
  }

  private applySortOrder(order: number): void {
    this.sortOrder = order;
    const intent: BookshelfIntent = BookshelfIntent.of(BookshelfIntentKind.SET_SORT_ORDER);
    intent.sortOrder = order;
    this.dispatch(intent);
    this.sheetMode = SHEET_NONE;
  }

  private toggleLayout(): void {
    this.shelfLayout = this.shelfLayout === 0 ? 1 : 0;
    this.dispatch(BookshelfIntent.of(BookshelfIntentKind.TOGGLE_LAYOUT));
  }

  private importLocal(): void {
    this.dispatch(BookshelfIntent.of(BookshelfIntentKind.IMPORT_LOCAL_BOOKS));
  }

  private createGroup(): void {
    const name: string = this.groupDraft.trim();
    if (name.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: '分组名称不能为空', duration: 1500 });
      return;
    }
    this.groupDraft = '';
    this.sheetMode = SHEET_NONE;
    this.viewModel.createGroup(name);
  }

  private confirmDelete(urls: string[]): void {
    if (urls.length === 0) {
      return;
    }
    this.getUIContext().showAlertDialog({
      title: '删除书籍',
      message: '确定删除选中的 ' + urls.length.toString() + ' 本书吗？章节缓存会一并清除。',
      autoCancel: true,
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '删除',
        fontColor: '#D33A3A',
        action: () => {
          const intent: BookshelfIntent = BookshelfIntent.of(BookshelfIntentKind.DELETE_BOOKS);
          intent.bookUrls = urls;
          this.dispatch(intent);
        }
      }
    });
  }

  private openMoveSheet(urls: string[]): void {
    this.moveTargetUrls = urls;
    this.sheetMode = SHEET_MOVE;
  }

  @Builder
  menuBar() {
    Row({ space: 6 }) {
      SymbolGlyph($r('sys.symbol.magnifyingglass'))
        .fontSize(22)
        .fontColor([this.colors().text])
        .padding(8)
        .accessibilityText('搜索书架')
        .focusable(true)
        .onClick(() => {
          this.searchOpen = !this.searchOpen;
          const intent: BookshelfIntent = BookshelfIntent.of(BookshelfIntentKind.SET_SEARCH_MODE);
          intent.searchMode = this.searchOpen;
          this.dispatch(intent);
        })
      SymbolGlyph($r('sys.symbol.square_and_arrow_down'))
        .fontSize(22)
        .fontColor([this.colors().text])
        .padding(8)
        .accessibilityText('导入本地书籍')
        .focusable(true)
        .onClick(() => {
          this.importLocal();
        })
      SymbolGlyph($r('sys.symbol.line_3_horizontal'))
        .fontSize(22)
        .fontColor([this.colors().text])
        .padding(8)
        .accessibilityText('更多操作')
        .focusable(true)
        .bindMenu([
          {
            value: '搜索书架',
            action: () => {
              this.onOpenShelfSearch();
            }
          },
          {
            value: '导入本地书籍',
            action: () => {
              this.importLocal();
            }
          },
          {
            value: '新建分组',
            action: () => {
              this.sheetMode = SHEET_GROUP;
            }
          },
          {
            value: '排序方式',
            action: () => {
              this.sheetMode = SHEET_SORT;
            }
          },
          {
            value: '切换布局',
            action: () => {
              this.toggleLayout();
            }
          },
          {
            value: '书架管理',
            action: () => {
              this.onOpenBookshelfManage(this.state.currentGroupId === 0 ? -1 : this.state.currentGroupId);
            }
          },
          {
            value: '备份与恢复',
            action: () => {
              this.onOpenBackup();
            }
          },
          {
            value: '替换净化',
            action: () => {
              this.onOpenReplaceRules();
            }
          },
          {
            value: 'TXT 分章规则',
            action: () => {
              this.onOpenTxtTocRule();
            }
          },
          {
            value: '搜书',
            action: () => {
              this.onOpenSourceSearch();
            }
          },
          {
            value: '书源管理',
            action: () => {
              this.onOpenSourceManage();
            }
          },
          {
            value: 'Web 服务',
            action: () => {
              this.onOpenWebServiceTab();
            }
          }
        ])
    }
    .padding({ right: 8 })
  }

  /**
   * 长按菜单内容。不带参数：目标 url 从 this.menuUrl 取（bindMenu 的 CustomBuilder 只接受无参 builder，
   * 与仓库里 bindSheet(this.sheetContent()) 的既有写法一致）。
   */
  @Builder
  bookMenu() {
    Menu() {
      MenuItem({ content: '书籍详情' })
        .onClick(() => {
          const url: string = this.menuUrl;
          this.menuUrl = '';
          this.onOpenInfo(url);
        })
      MenuItem({ content: '移到分组' })
        .onClick(() => {
          const url: string = this.menuUrl;
          this.menuUrl = '';
          this.openMoveSheet([url]);
        })
      MenuItem({ content: '删除' })
        .onClick(() => {
          const url: string = this.menuUrl;
          this.menuUrl = '';
          this.confirmDelete([url]);
        })
    }
  }

  @Builder
  gridCell(item: BookUiItem) {
    GridItem() {
      BookshelfGridItem({
        item: item,
        editMode: this.state.editMode,
        selected: this.viewModel.isSelected(item.bookUrl),
        locked: this.viewModel.isLocked(item),
        onTap: (it: BookUiItem): void => {
          this.onTap(it);
        },
        onLongPress: (it: BookUiItem): void => {
          this.onLongPress(it);
        }
      })
    }
    .bindMenu(this.menuUrl === item.bookUrl, this.bookMenu(), {
      onDisappear: () => {
        this.menuUrl = '';
      }
    })
  }

  @Builder
  listCell(item: BookUiItem) {
    ListItem() {
      BookshelfListItem({
        item: item,
        editMode: this.state.editMode,
        selected: this.viewModel.isSelected(item.bookUrl),
        locked: this.viewModel.isLocked(item),
        onTap: (it: BookUiItem): void => {
          this.onTap(it);
        },
        onLongPress: (it: BookUiItem): void => {
          this.onLongPress(it);
        }
      })
    }
    .bindMenu(this.menuUrl === item.bookUrl, this.bookMenu(), {
      onDisappear: () => {
        this.menuUrl = '';
      }
    })
  }

  @Builder
  gridContent(gid: number) {
    Grid() {
      LazyForEach(this.sourceFor(gid), (obj: Object) => {
        this.gridCell(obj as BookUiItem)
      }, (obj: Object) => (obj as BookUiItem).bookUrl)
    }
    .columnsTemplate(this.columnsTemplate())
    .columnsGap(12)
    .rowsGap(16)
    .cachedCount(6)
    .padding({ left: 16, right: 16, top: 8, bottom: 24 })
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .onAreaChange((oldValue: Area, newValue: Area) => {
      this.onAreaChanged(Number(newValue.width));
    })
  }

  @Builder
  listContent(gid: number) {
    List() {
      LazyForEach(this.sourceFor(gid), (obj: Object) => {
        this.listCell(obj as BookUiItem)
      }, (obj: Object) => (obj as BookUiItem).bookUrl)
    }
    .width('100%')
    .layoutWeight(1)
    .divider({ strokeWidth: 0.5, color: this.colors().outline })
    .scrollBar(BarState.Off)
  }

  @Builder
  bookArea(gid: number) {
    Refresh({ refreshing: $$this.refreshing }) {
      if (this.sourceFor(gid).totalCount() === 0) {
        EmptyMessage({
          text: this.state.searchKey.length > 0 ? '没有找到匹配的书'
            : (gid === 0 ? '书架还是空的' : '这个分组还没有书'),
          detail: this.state.searchKey.length > 0 ? '换个关键词再试'
            : (gid === 0 ? '书架还是空的，点右上角导入本地书籍' : '长按书选「移到分组」把书放进来'),
          actionText: gid === 0 && this.state.searchKey.length === 0 ? '导入本地书' : '',
          onAction: () => {
            this.importLocal();
          }
        })
      } else if (this.state.gridMode) {
        this.gridContent(gid)
      } else {
        this.listContent(gid)
      }
    }
    .width('100%')
    .height('100%')
    .onRefreshing(() => {
      this.refreshing = true;
      this.refresh();
    })
  }

  @Builder
  groupTabs() {
    Tabs({ index: this.groupIndex }) {
      TabContent() {
        this.bookArea(0)
      }
      .tabBar(SubTabBarStyle.of('全部'))

      ForEach(this.state.groups, (group: BookshelfGroupUi) => {
        if (group.visible) {
          TabContent() {
            this.bookArea(group.groupId)
          }
          .tabBar(SubTabBarStyle.of(group.groupName + ' ' + group.bookCount.toString()))
        }
      }, (group: BookshelfGroupUi) => group.groupId.toString())
    }
    .barMode(BarMode.Scrollable)
    .barHeight(48)
    .barBackgroundColor(this.colors().surface)
    .width('100%')
    .layoutWeight(1)
    .onChange((index: number) => {
      this.groupIndex = index;
      let gid: number = 0;
      let at: number = 1;
      for (const group of this.state.groups) {
        if (!group.visible) {
          continue;
        }
        if (at === index) {
          gid = group.groupId;
          break;
        }
        at = at + 1;
      }
      const intent: BookshelfIntent = BookshelfIntent.of(BookshelfIntentKind.CHANGE_GROUP);
      intent.groupId = gid;
      this.dispatch(intent);
    })
  }

  @Builder
  sortSheet() {
    Column({ space: 4 }) {
      AppText({ text: '排序方式', style: AppTextStyle.TITLE_SMALL })
      ForEach(SHELF_SORT_OPTIONS, (code: number) => {
        // 用 Button 承载整行：Row + focusable(true) 在本 SDK 上不产生 tab 停靠点（设备实测 9 行全部不可达），
        // 而 Button 天然进 tab 序。视觉靠透明背景 + padding(0) 保持原样。
        Button({ type: ButtonType.Normal, stateEffect: false }) {
          Row() {
            AppText({ text: shelfSortLabel(code), style: AppTextStyle.BODY_MEDIUM })
            Blank()
            if (this.state.sort === code) {
              SymbolGlyph($r('sys.symbol.checkmark'))
                .fontSize(18)
                .fontColor([this.colors().accent])
            }
          }
          .width('100%')
          .padding({ top: 12, bottom: 12 })
        }
        .width('100%')
        .padding(0)
        .backgroundColor(Color.Transparent)
        .accessibilityText('排序 ' + shelfSortLabel(code))
        .onClick(() => {
          this.applySort(code);
        })
      }, (code: number) => 'sort_' + code.toString())

      Button({ type: ButtonType.Normal, stateEffect: false }) {
        Row() {
          AppText({ text: '升序', style: AppTextStyle.BODY_MEDIUM })
          Blank()
          if (this.state.sortAscending) {
            SymbolGlyph($r('sys.symbol.checkmark'))
              .fontSize(18)
              .fontColor([this.colors().accent])
          }
        }
        .width('100%')
        .padding({ top: 12, bottom: 4 })
      }
      .width('100%')
      .padding(0)
      .backgroundColor(Color.Transparent)
      .accessibilityText('升序')
      .onClick(() => {
        this.applySortOrder(SHELF_ORDER_ASC);
      })

      Button({ type: ButtonType.Normal, stateEffect: false }) {
        Row() {
          AppText({ text: '降序', style: AppTextStyle.BODY_MEDIUM })
          Blank()
          if (!this.state.sortAscending) {
            SymbolGlyph($r('sys.symbol.checkmark'))
              .fontSize(18)
              .fontColor([this.colors().accent])
          }
        }
        .width('100%')
        .padding({ top: 4, bottom: 12 })
      }
      .width('100%')
      .padding(0)
      .backgroundColor(Color.Transparent)
      .accessibilityText('降序')
      .onClick(() => {
        this.applySortOrder(SHELF_ORDER_DESC);
      })
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 12, bottom: 24 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  groupSheet() {
    Column({ space: 12 }) {
      AppText({ text: '新建分组', style: AppTextStyle.TITLE_SMALL })
      TextInput({ placeholder: '分组名称', text: this.groupDraft })
        .height(44)
        .onChange((value: string) => {
          this.groupDraft = value;
        })
      Row({ space: 12 }) {
        Button('取消')
          .layoutWeight(1)
          .height(44)
          .backgroundColor(this.colors().surfaceLow)
          .fontColor(this.colors().text)
          .onClick(() => {
            this.sheetMode = SHEET_NONE;
          })
        Button('保存')
          .layoutWeight(1)
          .height(44)
          .backgroundColor(this.colors().accent)
          .enabled(this.groupDraft.trim().length > 0)
          .onClick(() => {
            this.createGroup();
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 16, bottom: 24 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  moveSheet() {
    Column({ space: 4 }) {
      AppText({ text: '移动到分组', style: AppTextStyle.TITLE_SMALL })
      ForEach(this.state.groups, (group: BookshelfGroupUi) => {
        Row() {
          AppText({ text: group.groupName, style: AppTextStyle.BODY_MEDIUM })
        }
        .width('100%')
        .padding({ top: 12, bottom: 12 })
        .accessibilityText('移动到分组 ' + group.groupName)
        .onClick(() => {
          const intent: BookshelfIntent = BookshelfIntent.of(BookshelfIntentKind.MOVE_BOOKS_TO_GROUP);
          intent.bookUrls = this.moveTargetUrls;
          intent.groupId = group.groupId;
          this.dispatch(intent);
          this.sheetMode = SHEET_NONE;
        })
      }, (group: BookshelfGroupUi) => 'move_' + group.groupId.toString())
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 12, bottom: 24 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  editBar() {
    Row({ space: 12 }) {
      Button('全选')
        .fontSize(13)
        .height(36)
        .backgroundColor(this.colors().surfaceLow)
        .fontColor(this.colors().text)
        .onClick(() => {
          this.dispatch(BookshelfIntent.of(BookshelfIntentKind.SELECT_ALL_VISIBLE));
        })
      Button('反选')
        .fontSize(13)
        .height(36)
        .backgroundColor(this.colors().surfaceLow)
        .fontColor(this.colors().text)
        .onClick(() => {
          this.dispatch(BookshelfIntent.of(BookshelfIntentKind.INVERT_VISIBLE_SELECTION));
        })
      AppText({ text: '已选 ' + this.state.selectedBookUrls.length.toString(), style: AppTextStyle.LABEL_MEDIUM })
      Blank()
      Button('移动')
        .fontSize(13)
        .height(36)
        .backgroundColor(this.colors().surfaceLow)
        .fontColor(this.colors().text)
        .onClick(() => {
          this.openMoveSheet(this.state.selectedBookUrls);
        })
      Button('删除')
        .fontSize(13)
        .height(36)
        .backgroundColor('#F3E2DE')
        .fontColor('#B3462F')
        .onClick(() => {
          this.confirmDelete(this.state.selectedBookUrls);
        })
      Button('完成')
        .fontSize(13)
        .height(36)
        .onClick(() => {
          this.dispatch(BookshelfIntent.of(BookshelfIntentKind.EXIT_EDIT_MODE));
        })
    }
    .width('100%')
    .height(52)
    .padding({ left: 16, right: 16 })
    .backgroundColor(this.colors().surfaceLow)
    .alignItems(VerticalAlign.Center)
  }

  build() {
    Navigation() {
      Column() {
        if (this.searchOpen) {
          Search({ value: this.state.searchKey, placeholder: '搜索书名或作者' })
            .width('100%')
            .height(40)
            .margin({ left: 16, right: 16, top: 8, bottom: 8 })
            .onChange((value: string) => {
              const intent: BookshelfIntent = BookshelfIntent.of(BookshelfIntentKind.SET_SEARCH_KEY);
              intent.searchKey = value;
              this.dispatch(intent);
            })
        }
        this.groupTabs()
        if (this.state.editMode) {
          this.editBar()
        }
      }
      .width('100%')
      .height('100%')
    }
    .title('书架')
    .titleMode(NavigationTitleMode.Mini)
    .hideBackButton(true)
    .hideToolBar(true)
    .menus(this.menuBar)
    .mode(NavigationMode.Stack)
    .backgroundColor(this.colors().background)
    .bindSheet(this.sheetMode !== SHEET_NONE, this.sheetContent(), {
      height: SheetSize.MEDIUM,
      dragBar: true,
      onDisappear: () => {
        this.sheetMode = SHEET_NONE;
      }
    })
  }

  @Builder
  sheetContent() {
    if (this.sheetMode === SHEET_SORT) {
      this.sortSheet()
    } else if (this.sheetMode === SHEET_GROUP) {
      this.groupSheet()
    } else if (this.sheetMode === SHEET_MOVE) {
      this.moveSheet()
    }
  }
}
