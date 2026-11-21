import { ReadTheme } from '../../../common/Constants';
import { AppModule } from '../../../di/AppModule';
import { Logger } from '../../../utils/AppLog';
import { WidgetColors, WidgetTypography } from '../../widget/WidgetTheme';
import { AppScaffold } from '../../widget/components/AppScaffold';
import { GlassMediumFlexibleTopAppBar, TopBarActionButton } from '../../widget/components/TopBar';
import { SearchBar } from '../../widget/components/SearchBars';
import { EmptyMessage } from '../../widget/components/EmptyMessage';
import { MediumPlainButton, SmallPlainButton } from '../../widget/components/Buttons';
import { AppText, AppTextStyle } from '../../widget/components/AppText';
import { AppIcons } from '../../widget/components/AppIcon';
import { BookshelfGridItem, BookshelfListItem } from './BookItem';
import { BookUiItem } from './BookshelfModels';
import {
  BookshelfEffect,
  BookshelfEffectKind,
  BookshelfIntent,
  BookshelfIntentKind,
  BookshelfOverlayKind,
  BookshelfUiState
} from './BookshelfContract';
import { BookshelfViewModel } from './BookshelfViewModel';

/**
 * 书架页。上游：ui/main/bookshelf/BookshelfScreen.kt（1,889 行）
 *
 * 本轮（P1）范围：顶栏 + 分组条 + 网格/列表 + 搜索 + 编辑（多选）模式 + 空态 + 两个弹层
 * （分组选择、删除确认）。按 Lead 决定：拖拽、导入导出、下载/更新目录、书架设置弹层后置。
 *
 * 视觉基线（与老 view/BookshelfView 一致，不追求「更好看」）：
 *   网格 3 列 / 间距 12 / 左右边距 16；列表行高 94（封面 56x78 + 上下 8）；
 *   分组条高 40、选中态为主色描边。
 */
@Component
export struct BookshelfScreen {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @State state: BookshelfUiState = new BookshelfUiState();
  @State searchOpen: boolean = false;
  @State groupSheetOpen: boolean = false;
  @State moveTargetOpen: boolean = false;
  @State pendingDeleteCount: number = 0;
  private viewModel: BookshelfViewModel = new BookshelfViewModel(this.state);
  /** 书架布局/排序与老实现共用同一份持久化键，避免切换实现时观感跳变 */
  @StorageLink('shelfLayout') shelfLayout: number = 0;
  @StorageLink('shelfSort') shelfSort: number = 0;

  onOpenInfo: (bookUrl: string) => void = () => {};
  onOpenShelfSearch: () => void = () => {};

  aboutToAppear(): void {
    this.viewModel.onChanged = () => {
      this.state = this.viewModel.state;
    };
    this.viewModel.onEffect = (effect: BookshelfEffect) => {
      this.handleEffect(effect);
    };
    this.state.gridMode = this.shelfLayout === 0;
    this.state.sort = this.shelfSort;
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

  private onItemTap(item: BookUiItem): void {
    if (this.state.editMode) {
      const intent: BookshelfIntent = BookshelfIntent.of(BookshelfIntentKind.TOGGLE_BOOK_SELECTION);
      intent.bookUrl = item.bookUrl;
      this.dispatch(intent);
      return;
    }
    this.onOpenInfo(item.bookUrl);
  }

  private onItemLongPress(item: BookUiItem): void {
    if (this.state.editMode) {
      return;
    }
    const toggle: BookshelfIntent = BookshelfIntent.of(BookshelfIntentKind.TOGGLE_EDIT_MODE);
    this.dispatch(toggle);
    const select: BookshelfIntent = BookshelfIntent.of(BookshelfIntentKind.TOGGLE_BOOK_SELECTION);
    select.bookUrl = item.bookUrl;
    this.dispatch(select);
  }

  private confirmDelete(): void {
    const count: number = this.state.selectedBookUrls.length;
    if (count === 0) {
      return;
    }
    this.getUIContext().showAlertDialog({
      title: '删除书籍',
      message: '确定删除选中的 ' + count.toString() + ' 本书吗？章节缓存会一并清除。',
      autoCancel: true,
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '删除',
        fontColor: '#C0392B',
        action: () => {
          const intent: BookshelfIntent = BookshelfIntent.of(BookshelfIntentKind.DELETE_BOOKS);
          intent.bookUrls = this.state.selectedBookUrls;
          this.dispatch(intent);
        }
      }
    });
  }

  private selectGroup(groupId: number): void {
    this.dispatch(BookshelfIntent.changeGroup(groupId));
    this.groupSheetOpen = false;
  }

  private toggleLayout(): void {
    const intent: BookshelfIntent = BookshelfIntent.of(BookshelfIntentKind.TOGGLE_LAYOUT);
    this.dispatch(intent);
    this.shelfLayout = this.state.gridMode ? 0 : 1;
  }

  private cycleSort(): void {
    const next: number = (this.state.sort + 1) % 3;
    const intent: BookshelfIntent = BookshelfIntent.of(BookshelfIntentKind.CHANGE_SORT);
    intent.sort = next;
    this.dispatch(intent);
    this.shelfSort = next;
  }

  @Builder
  groupChips() {
    Scroll() {
      Row({ space: 8 }) {
        this.groupChip('全部', 0, this.state.currentGroupId === 0)
        ForEach(this.state.groups, (group: import('./BookshelfModels').BookshelfGroupUi) => {
          if (group.visible) {
            this.groupChip(group.groupName + ' ' + group.bookCount.toString(), group.groupId,
              this.state.currentGroupId === group.groupId)
          }
        }, (group: import('./BookshelfModels').BookshelfGroupUi) => group.groupId.toString())
      }
      .padding({ left: 16, right: 16 })
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%')
    .height(44)
  }

  @Builder
  groupChip(label: string, groupId: number, active: boolean) {
    Text(label)
      .fontSize(WidgetTypography.labelMedium)
      .fontColor(active ? this.colors().accent : this.colors().text)
      .padding({ left: 12, right: 12, top: 6, bottom: 6 })
      .borderRadius(16)
      .border({ width: 1, color: active ? this.colors().accent : this.colors().outline })
      .backgroundColor(this.colors().surface)
      .onClick(() => {
        this.selectGroup(groupId);
      })
  }

  @Builder
  gridContent() {
    Grid() {
      ForEach(this.state.books, (item: BookUiItem) => {
        GridItem() {
          BookshelfGridItem({
            item: item,
            editMode: this.state.editMode,
            selected: this.viewModel.isSelected(item.bookUrl),
            locked: this.viewModel.isLocked(item),
            onTap: (book: BookUiItem) => {
              this.onItemTap(book);
            },
            onLongPress: (book: BookUiItem) => {
              this.onItemLongPress(book);
            }
          })
        }
      }, (item: BookUiItem) => item.bookUrl)
    }
    .columnsTemplate('1fr 1fr 1fr')
    .columnsGap(12)
    .rowsGap(16)
    .padding({ left: 16, right: 16, top: 8, bottom: 24 })
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
  }

  @Builder
  listContent() {
    List() {
      ForEach(this.state.books, (item: BookUiItem) => {
        ListItem() {
          BookshelfListItem({
            item: item,
            editMode: this.state.editMode,
            selected: this.viewModel.isSelected(item.bookUrl),
            locked: this.viewModel.isLocked(item),
            onTap: (book: BookUiItem) => {
              this.onItemTap(book);
            },
            onLongPress: (book: BookUiItem) => {
              this.onItemLongPress(book);
            }
          })
        }
      }, (item: BookUiItem) => item.bookUrl)
    }
    .width('100%')
    .layoutWeight(1)
    .divider({ strokeWidth: 0.5, color: this.colors().outline })
    .scrollBar(BarState.Off)
  }

  @Builder
  editBar() {
    Row({ space: 12 }) {
      SmallPlainButton({
        text: '全选',
        onTap: () => {
          this.dispatch(BookshelfIntent.of(BookshelfIntentKind.SELECT_ALL_VISIBLE));
        }
      })
      SmallPlainButton({
        text: '反选',
        onTap: () => {
          this.dispatch(BookshelfIntent.of(BookshelfIntentKind.INVERT_VISIBLE_SELECTION));
        }
      })
      AppText({
        text: '已选 ' + this.state.selectedBookUrls.length.toString(),
        style: AppTextStyle.LABEL_MEDIUM
      })
      Blank()
      SmallPlainButton({
        text: '移动',
        onTap: () => {
          this.moveTargetOpen = true;
        }
      })
      SmallPlainButton({
        text: '删除',
        onTap: () => {
          this.confirmDelete();
        }
      })
      SmallPlainButton({
        text: '完成',
        onTap: () => {
          this.dispatch(BookshelfIntent.of(BookshelfIntentKind.EXIT_EDIT_MODE));
        }
      })
    }
    .width('100%')
    .height(52)
    .padding({ left: 16, right: 16 })
    .backgroundColor(this.colors().surfaceLow)
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  moveTargetSheet() {
    Column({ space: 4 }) {
      AppText({ text: '移动到分组', style: AppTextStyle.BODY_MEDIUM })
      ForEach(this.state.groups, (group: import('./BookshelfModels').BookshelfGroupUi) => {
        Row() {
          AppText({ text: group.groupName, style: AppTextStyle.BODY_MEDIUM })
        }
        .width('100%')
        .padding(12)
        .onClick(() => {
          const intent: BookshelfIntent = BookshelfIntent.of(BookshelfIntentKind.MOVE_BOOKS_TO_GROUP);
          intent.bookUrls = this.state.selectedBookUrls;
          intent.groupId = group.groupId;
          this.dispatch(intent);
          this.moveTargetOpen = false;
        })
      }, (group: import('./BookshelfModels').BookshelfGroupUi) => group.groupId.toString())
    }
    .width('100%')
    .padding(16)
  }

  build() {
    AppScaffold({
      topBar: this.topBarBuilder,
      content: this.contentBuilder
    })
  }

  @Builder
  topBarBuilder() {
    GlassMediumFlexibleTopAppBar({
      title: '书架',
      subtitle: this.state.loadedCount.toString() + ' / ' + this.state.totalCount.toString(),
      actions: this.topActions
    })
  }

  @Builder
  topActions() {
    TopBarActionButton({
      icon: AppIcons.SEARCH,
      contentDescription: '搜索',
      onTap: () => {
        this.searchOpen = !this.searchOpen;
        const intent: BookshelfIntent = BookshelfIntent.of(BookshelfIntentKind.SET_SEARCH_MODE);
        intent.searchMode = this.searchOpen;
        this.dispatch(intent);
      }
    })
    TopBarActionButton({
      icon: AppIcons.MORE,
      contentDescription: '切换布局',
      onTap: () => {
        this.toggleLayout();
      }
    })
    TopBarActionButton({
      icon: AppIcons.UP,
      contentDescription: '切换排序',
      onTap: () => {
        this.cycleSort();
      }
    })
  }

  @Builder
  contentBuilder() {
    Column() {
      if (this.searchOpen) {
        SearchBar({
          query: this.state.searchKey,
          placeholder: '搜索书名或作者',
          autoFocus: true,
          onQueryChange: (value: string) => {
            const intent: BookshelfIntent = BookshelfIntent.of(BookshelfIntentKind.SET_SEARCH_KEY);
            intent.searchKey = value;
            this.dispatch(intent);
          }
        })
      }
      this.groupChips()

      if (this.state.books.length === 0) {
        EmptyMessage({
          text: this.state.searchKey.length > 0 ? '没有匹配的书' : '书架还是空的',
          detail: '导入本地书，或用书源搜书',
          actionText: '导入本地书',
          onAction: () => {
            this.importBooks();
          }
        })
      } else if (this.state.gridMode) {
        this.gridContent()
      } else {
        this.listContent()
      }

      if (this.state.editMode) {
        this.editBar()
      }
    }
    .width('100%')
    .height('100%')
    .bindSheet(this.moveTargetOpen, this.moveTargetSheet(), {
      height: 360,
      dragBar: true
    })
  }

  private async importBooks(): Promise<void> {
    try {
      const imported = await AppModule.importer.importLocalBooks();
      if (imported.length > 0) {
        await this.viewModel.load();
        this.getUIContext().getPromptAction().showToast({
          message: '已导入 ' + imported.length.toString() + ' 本书',
          duration: 1800
        });
      }
    } catch (err) {
      Logger.error('bookshelf import failed: ' + (err as Error).message);
      this.getUIContext().getPromptAction().showToast({ message: '导入失败', duration: 1800 });
    }
  }
}
