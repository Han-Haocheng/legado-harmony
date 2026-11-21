import { AppModule } from '../../../di/AppModule';
import { Book } from '../../../data/entities/Book';
import { BookGroup } from '../../../data/entities/BookGroup';
import { Logger } from '../../../utils/AppLog';
import {
  BookUiItem,
  BookshelfGroupUi,
  isBookLocked,
  toBookUiItem,
  toBookshelfGroupUi
} from './BookshelfModels';
import { BookshelfEffect, BookshelfEffectKind, BookshelfIntent, BookshelfIntentKind } from './BookshelfContract';

/**
 * 书架 ViewModel。上游：ui/main/bookshelf/BookshelfViewModel.kt（1,436 行）
 *
 * 本轮（P1）承接的行为：
 *   ChangeGroup / SetSearchKey / SetSearchMode / ToggleEditMode / ExitEditMode / ClearSelection /
 *   SelectAllVisible / InvertVisibleSelection / ToggleBookSelection / MoveBooksToGroup / DeleteBooks /
 *   RefreshBooks / ChangeSort / ToggleLayout / ScrollToTop
 * 未承接（按 Lead 决定后置，遇到时返回「未实现」效应）：
 *   DownloadBooks / RefreshToc / ExportToUri / UploadBookshelf / ImportFromUri / StartDragging /
 *   MoveDragging / FinishDragging / UpdateSetting
 *
 * 与上游的差异：
 * 1. 上游用 StateFlow + collectAsState，本端是「VM 持状态 + onChanged 回调让页面刷新」的简单形式
 *    （与 ui/main 其它页面一致，避免在 ArkTS 里手写 Flow）；
 * 2. 封面预取（BookshelfCoverPreloader）、AI 自动分组不在本层；
 * 3. 私密解锁只做「是否已解锁」的布尔与锁定判定，真正的密码/生物解锁等 PrivateAccessGateway 移植后再接。
 */
export class BookshelfViewModel {
  /** 页面读的状态（写操作后调 onChanged） */
  state: import('./BookshelfContract').BookshelfUiState;
  /** 全量书籍（分组过滤前的原始数据） */
  private allBooks: BookUiItem[] = [];
  /** 页面刷新回调 */
  onChanged: () => void = () => {};
  /** 一次性效应回调（toast / 跳转） */
  onEffect: (effect: BookshelfEffect) => void = () => {};

  constructor(state: import('./BookshelfContract').BookshelfUiState) {
    this.state = state;
  }

  /** 首次加载 / 外部变更后重载 */
  async load(): Promise<void> {
    try {
      const books: Book[] = await AppModule.books.getAll();
      const items: BookUiItem[] = [];
      for (const book of books) {
        items.push(toBookUiItem(book, book.groupId));
      }
      this.allBooks = items;
      await this.loadGroups();
      this.applyFilter();
      this.notify();
    } catch (err) {
      Logger.error('bookshelf load failed: ' + (err as Error).message);
      this.onEffect(BookshelfEffect.toast('读取书架失败'));
    }
  }

  private async loadGroups(): Promise<void> {
    try {
      const groups: BookGroup[] = await AppModule.bookGroups.queryAll();
      const result: BookshelfGroupUi[] = [];
      for (const group of groups) {
        let count: number = 0;
        for (const book of this.allBooks) {
          if (book.groupId === group.groupId) {
            count++;
          }
        }
        result.push(toBookshelfGroupUi(group, count, group.show));
      }
      this.state.groups = result;
      this.state.totalCount = this.allBooks.length;
    } catch (err) {
      Logger.error('loadGroups failed: ' + (err as Error).message);
      this.state.groups = [];
    }
  }

  /** 分组 + 搜索词过滤 + 排序（上游 filteredBooks / reorderedUiBooks 的合并） */
  private applyFilter(): void {
    let list: BookUiItem[] = this.allBooks;
    if (this.state.currentGroupId !== 0) {
      const filtered: BookUiItem[] = [];
      for (const book of list) {
        if (book.groupId === this.state.currentGroupId) {
          filtered.push(book);
        }
      }
      list = filtered;
    }
    const key: string = this.state.searchKey.trim().toLowerCase();
    if (key.length > 0) {
      const matched: BookUiItem[] = [];
      for (const book of list) {
        if (book.name.toLowerCase().indexOf(key) >= 0 || book.author.toLowerCase().indexOf(key) >= 0) {
          matched.push(book);
        }
      }
      list = matched;
    }
    this.state.books = this.sortList(list);
    this.state.loadedCount = this.state.books.length;
  }

  /** 上游 bookSort：0 = 最近阅读 / 1 = 书名 / 2 = 添加时间 */
  private sortList(list: BookUiItem[]): BookUiItem[] {
    const copy: BookUiItem[] = list.slice();
    const ascending: boolean = this.state.sortAscending;
    copy.sort((a: BookUiItem, b: BookUiItem): number => {
      let result: number = 0;
      if (this.state.sort === 1) {
        result = a.name.localeCompare(b.name);
      } else if (this.state.sort === 2) {
        result = a.readTime - b.readTime;
      } else {
        result = a.readTime - b.readTime;
      }
      return ascending ? result : -result;
    });
    return copy;
  }

  private notify(): void {
    this.onChanged();
  }

  /** 单入口：与上游 onIntent 对齐（只分发本层已承接的意图） */
  async onIntent(intent: BookshelfIntent): Promise<void> {
    if (intent.kind === BookshelfIntentKind.CHANGE_GROUP) {
      this.state.currentGroupId = intent.groupId;
      this.applyFilter();
      this.notify();
      return;
    }
    if (intent.kind === BookshelfIntentKind.SET_SEARCH_KEY) {
      this.state.searchKey = intent.searchKey;
      this.applyFilter();
      this.notify();
      return;
    }
    if (intent.kind === BookshelfIntentKind.SET_SEARCH_MODE) {
      this.state.searchMode = intent.searchMode;
      if (!intent.searchMode) {
        this.state.searchKey = '';
        this.applyFilter();
      }
      this.notify();
      return;
    }
    if (intent.kind === BookshelfIntentKind.TOGGLE_EDIT_MODE) {
      this.state.editMode = !this.state.editMode;
      if (!this.state.editMode) {
        this.state.selectedBookUrls = [];
      }
      this.notify();
      return;
    }
    if (intent.kind === BookshelfIntentKind.EXIT_EDIT_MODE) {
      this.state.editMode = false;
      this.state.selectedBookUrls = [];
      this.notify();
      return;
    }
    if (intent.kind === BookshelfIntentKind.CLEAR_SELECTION) {
      this.state.selectedBookUrls = [];
      this.notify();
      return;
    }
    if (intent.kind === BookshelfIntentKind.SELECT_ALL_VISIBLE) {
      const urls: string[] = [];
      for (const book of this.state.books) {
        urls.push(book.bookUrl);
      }
      this.state.selectedBookUrls = urls;
      this.notify();
      return;
    }
    if (intent.kind === BookshelfIntentKind.INVERT_VISIBLE_SELECTION) {
      const selected: string[] = this.state.selectedBookUrls;
      const inverted: string[] = [];
      for (const book of this.state.books) {
        if (selected.indexOf(book.bookUrl) < 0) {
          inverted.push(book.bookUrl);
        }
      }
      this.state.selectedBookUrls = inverted;
      this.notify();
      return;
    }
    if (intent.kind === BookshelfIntentKind.TOGGLE_BOOK_SELECTION) {
      const selected: string[] = this.state.selectedBookUrls.slice();
      const index: number = selected.indexOf(intent.bookUrl);
      if (index >= 0) {
        selected.splice(index, 1);
      } else {
        selected.push(intent.bookUrl);
      }
      this.state.selectedBookUrls = selected;
      this.notify();
      return;
    }
    if (intent.kind === BookshelfIntentKind.MOVE_BOOKS_TO_GROUP) {
      await this.moveToGroup(intent.bookUrls, intent.groupId);
      return;
    }
    if (intent.kind === BookshelfIntentKind.DELETE_BOOKS) {
      await this.deleteBooks(intent.bookUrls);
      return;
    }
    if (intent.kind === BookshelfIntentKind.CHANGE_SORT) {
      this.state.sort = intent.sort;
      this.applyFilter();
      this.notify();
      return;
    }
    if (intent.kind === BookshelfIntentKind.TOGGLE_LAYOUT) {
      this.state.gridMode = !this.state.gridMode;
      this.notify();
      return;
    }
    if (intent.kind === BookshelfIntentKind.SCROLL_TO_TOP) {
      this.onEffect(BookshelfEffect.scrollToTop());
      return;
    }
    if (intent.kind === BookshelfIntentKind.REFRESH_BOOKS || intent.kind === BookshelfIntentKind.REFRESH_ALL) {
      await this.load();
      return;
    }
    // 其余意图：本轮未承接，明确提示而不是静默丢弃
    this.onEffect(BookshelfEffect.toast('该功能尚未移植'));
  }

  private async moveToGroup(bookUrls: string[], groupId: number): Promise<void> {
    try {
      for (const url of bookUrls) {
        const book: Book | null = await AppModule.books.getBook(url);
        if (book !== null) {
          const copy: Book = Book.copyOf(book);
          copy.groupId = groupId;
          await AppModule.books.update(copy);
        }
      }
      this.state.selectedBookUrls = [];
      this.state.editMode = false;
      await this.load();
      this.onEffect(BookshelfEffect.toast('已移动'));
    } catch (err) {
      Logger.error('moveToGroup failed: ' + (err as Error).message);
      this.onEffect(BookshelfEffect.toast('移动失败'));
    }
  }

  private async deleteBooks(bookUrls: string[]): Promise<void> {
    try {
      for (const url of bookUrls) {
        await AppModule.books.delete(url);
      }
      this.state.selectedBookUrls = [];
      this.state.editMode = false;
      await this.load();
      this.onEffect(BookshelfEffect.toast('已删除'));
    } catch (err) {
      Logger.error('deleteBooks failed: ' + (err as Error).message);
      this.onEffect(BookshelfEffect.toast('删除失败'));
    }
  }

  /** 条目的锁定态（上游 isLocked）：本轮 private 相关字段恒为「未启用」 */
  isLocked(item: BookUiItem): boolean {
    let isPrivateGroup: boolean = false;
    for (const group of this.state.groups) {
      if (group.groupId === item.groupId && group.isPrivate) {
        isPrivateGroup = true;
        break;
      }
    }
    return isBookLocked(isPrivateGroup, this.state.privateEnabled, this.state.privateUnlocked,
      this.state.verifyOnOpenBook);
  }

  isSelected(bookUrl: string): boolean {
    return this.state.selectedBookUrls.indexOf(bookUrl) >= 0;
  }
}
