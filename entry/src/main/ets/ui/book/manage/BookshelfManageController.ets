import { Book } from '../../../data/entities/Book';
import { BookGroup } from '../../../data/entities/BookGroup';
import { BookSource } from '../../../data/entities/BookSource';
import { SearchBook } from '../../../data/entities/SearchBook';
import { AppModule } from '../../../di/AppModule';
import { SettingsGateways } from '../../../help/config/settings/SettingsGateways';
import { BookExportSettings } from '../../../help/config/settings/BookExportSettings';
import { BookshelfSettings } from '../../../help/config/settings/BookshelfSettings';
import { Logger } from '../../../utils/AppLog';
import { AppConfigStore } from '../../../help/config/AppConfigStore';
import { ChangeSourceSettings } from '../../../help/config/settings/ChangeSourceSettings';
import {
  BatchChangeBookSourceResult,
  BatchChangeSourceCandidate,
  BatchChangeSourcePreviewItem,
  BatchChangeSourcePreviewStatus,
} from '../../../domain/usecase/ChangeBookSourceUseCase';
import { ChangeSourceWorkflow } from '../info/ChangeSourcePorts';
import { ChangeSourceMigrationOptions } from '../info/BookInfoContract';
import {
  BookshelfManageEffect,
  BookshelfManageIntent,
  BookshelfManageIntentKind,
  BookshelfManageUiState,
  BookshelfSortMode,
  GroupOption,
  selectionOfInvertVisible,
  selectionOfSelectVisible,
  sortBooks,
} from './BookshelfManageModels';

/**
 * 书架管理的读写控制器，承载上游 ui/book/manage/BookshelfManageScreenViewModel.kt（1,128 行）
 * 里"本端数据层能支撑"的那部分行为。
 *
 * 上游能力与本端现状（逐项，都是真实状态，不是伪造）：
 *   ✅ dispatch（Intent 唯一入口）、初始化 / 分组订阅 / 书籍订阅（一次性读改写，见 README）
 *   ✅ 组名刷新、选中集合三入口（统一收口 applySelection）、移入分组、删除书籍
 *   ✅ 换源候选预览的纯控制四动作（skip / select / update / remove）+ 预览跳详情（含未入架落搜索表）
 *   ✅ 变更回传（emitBookChanged / emitBooksChanged → 宿主 onBooksChanged → requestShelfRefresh）
 *   ✅ 导出设置（BookExportSettings 走 help/config 的 ConfigGateway，上游同一个 Gateway）
 *   ✅ 批量换源（domain/usecase/ChangeBookSourceUseCase.batchChangeTo，上游 :818 → :1033 逐本）
 *   ❌ 缓存/下载（CacheBook 服务未移植）、导出执行（ExportBookService 未移植）、
 *      删除源文件（LocalConfig / SAF 未移植）、预览的迁移/加书架执行面（波 2 数据面）
 * 不可用能力统一走 unavailable()，由页面提示"尚未移植"，不静默失败。
 *
 * 一次性读改写（issue #140 波 1 #11/#12 登记项）：上游 initialize → observeGroups/observeBooks 用
 * Flow 订阅，数据变化自动重发；本端没有 Flow 通道，改为「一次性读 + 动作后显式 emitBooksChanged」，
 * 行为等价（数据变化后列表/书架都会刷新），触发机制不同，属 C 类登记（可证范围 = 管理页与书架页的
 * 列表刷新；失效范围 = 无 AppStorage 'shelfRefreshTick' 监听的宿主不会收到通知）。
 */
export class BookshelfManageController {
  state: BookshelfManageUiState = new BookshelfManageUiState();
  private allBooks: Book[] = [];
  /** 上游 _effects：一次性副作用队列，宿主 takeEffects() 取走执行 */
  private effects: BookshelfManageEffect[] = [];

  takeEffects(): BookshelfManageEffect[] {
    const drained: BookshelfManageEffect[] = this.effects;
    this.effects = [];
    return drained;
  }

  private emit(effect: BookshelfManageEffect): void {
    this.effects.push(effect);
  }

  /**
   * 上游 dispatch（BookshelfManageScreenViewModel.kt:231）：Intent 唯一入口，按上游 when 顺序分发。
   * 只建波 1 已承接的 kind；数据面动作（下载/缓存/迁移执行/导出开关）等波 2/3 落地后按上游顺序补分支。
   */
  async dispatch(intent: BookshelfManageIntent): Promise<void> {
    if (intent.kind === BookshelfManageIntentKind.INITIALIZE) {
      await this.initialize(intent.groupId);
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.CHANGE_GROUP) {
      await this.changeGroup(intent.groupId);
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.TOGGLE_BOOK_SELECTION) {
      this.toggleBookSelection(intent.bookUrl);
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.SELECT_VISIBLE_BOOKS) {
      this.selectVisibleBooks();
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.INVERT_VISIBLE_BOOKS) {
      this.invertVisibleBooks();
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.CLEAR_BOOK_SELECTION) {
      this.clearBookSelection();
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.MOVE_BOOKS_TO_GROUP) {
      await this.moveSelectedToGroup(intent.groupId);
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.DELETE_BOOKS) {
      await this.deleteSelectedBooks();
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.SKIP_PREVIEW_ITEM) {
      this.skipPreviewItem(intent.bookUrl);
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.SELECT_PREVIEW_CANDIDATE) {
      this.selectPreviewCandidate(intent.bookUrl, intent.candidateIndex);
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.UPDATE_PREVIEW_ITEM) {
      this.updatePreviewItem(intent.bookUrl, intent.source as BookSource, intent.book as Book,
        intent.chapterCount);
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.REMOVE_PREVIEW_ITEM) {
      this.removePreviewItem(intent.bookUrl);
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.OPEN_BOOK_INFO_PREVIEW) {
      await this.openBookInfoPreview(intent.book as Book, intent.chapterCount === 1);
      return;
    }
  }

  /**
   * 上游 initialize（:414）：设分组 → 观察分组/书籍 → 刷新组名 → 重解选中
   * （从书籍详情返回时 Initialize 会重跑，顺带清掉在别处被删掉的选中项）。
   */
  async initialize(groupId: number): Promise<void> {
    this.state.groupId = groupId;
    await this.observeGroups();
    await this.observeBooks(groupId);
    await this.refreshGroupName(groupId);
    this.resolveSelectedBooks();
  }

  /** 上游 observeGroups（:431）改写：Flow 订阅 → 一次性读（只更新 groupList，不动 books） */
  private async observeGroups(): Promise<void> {
    this.state.groupList = await AppModule.bookGroupRepository.flowAll();
  }

  /** 上游 observeBooks（:440）改写：Flow + 排序映射 → 一次性读 + applyFilter（分组过滤与排序口径同前） */
  private async observeBooks(groupId: number): Promise<void> {
    this.state.groupId = groupId;
    this.allBooks = await AppModule.books.getAll();
    this.applyFilter();
  }

  /** 上游 refreshGroupName（:577）：ByID 查组名；查不到（-1/0 等内置分组）回落「无分组」文案 */
  private async refreshGroupName(groupId: number): Promise<void> {
    const group: BookGroup | null = await AppModule.bookGroupRepository.getByID(groupId);
    if (group !== null) {
      this.state.groupName = group.groupName;
    } else if (groupId === -1) {
      // -1 = 全部（本端既有虚拟项文案，setGroup 同口径）；上游无该 id 时回落 no_group 文案
      this.state.groupName = '全部';
    } else {
      this.state.groupName = '无分组';
    }
  }

  /** 重载（本端一次性读的公共入口）：排序设置 + 书籍 + 分组 → applyFilter（移动/删除/换源后调用） */
  async load(): Promise<void> {
    try {
      const bookshelf: BookshelfSettings = SettingsGateways.bookshelf.currentSettings;
      this.state.bookSort = bookshelf.bookshelfSort;
      this.state.bookSortOrder = bookshelf.bookshelfSortOrder;
      this.allBooks = await AppModule.books.getAll();
      this.state.groupList = await AppModule.bookGroupRepository.flowAll();
      this.applyFilter();
    } catch (err) {
      Logger.error('BookshelfManageController.load failed: ' + (err as Error).message);
    }
  }

  /** 分组筛选：-1 = 全部；0 = 未分组；其余为自定义分组（页面直接切换用，不经 dispatch） */
  setGroup(groupId: number): void {
    this.state.groupId = groupId;
    for (const group of this.state.groupList) {
      if (group.groupId === groupId) {
        this.state.groupName = group.groupName;
        break;
      }
    }
    if (groupId === -1) {
      this.state.groupName = '全部';
    }
    this.applyFilter();
  }

  groupOptions(): GroupOption[] {
    const options: GroupOption[] = [];
    options.push(new GroupOption(-1, '全部'));
    options.push(new GroupOption(0, '未分组'));
    for (const group of this.state.groupList) {
      options.push(new GroupOption(group.groupId, group.groupName));
    }
    return options;
  }

  sortLabel(): string {
    return BookshelfSortMode.label(this.state.bookSort)
      + (this.state.bookSortOrder === 1 ? ' ↑' : ' ↓');
  }

  /** 上游 ChangeGroup：切分组 → 重读该组 → 刷新组名（调用顺序与上游一致，见 :425-:429） */
  async changeGroup(groupId: number): Promise<void> {
    this.setGroup(groupId);
    await this.observeBooks(groupId);
    await this.refreshGroupName(groupId);
  }

  /** 上游 applySelection（:368）：三处选中入口统一收口到它 */
  private applySelection(selection: string[]): void {
    this.state.selectedBookUrls = selection;
    this.resolveSelectedBooks();
  }

  toggleBookSelection(bookUrl: string): void {
    const next: string[] = this.state.selectedBookUrls.slice();
    const index: number = next.indexOf(bookUrl);
    if (index >= 0) {
      next.splice(index, 1);
    } else {
      next.push(bookUrl);
    }
    this.applySelection(next);
  }

  selectVisibleBooks(): void {
    this.applySelection(selectionOfSelectVisible(
      this.state.selectedBookUrls, this.visibleBookUrls()));
  }

  invertVisibleBooks(): void {
    this.applySelection(selectionOfInvertVisible(
      this.state.selectedBookUrls, this.visibleBookUrls()));
  }

  clearBookSelection(): void {
    this.applySelection([]);
  }

  /** 上游 moveBooksToGroup：批量落 group，然后重载（选中集合仍在，但实体按最新库重查） */
  async moveSelectedToGroup(groupId: number): Promise<boolean> {
    const urls: string[] = this.state.selectedBookUrls.slice();
    if (urls.length === 0) {
      return false;
    }
    try {
      for (const url of urls) {
        await AppModule.bookGroups.moveBook(url, groupId);
      }
      await this.load();
      this.resolveSelectedBooks();
      // 上游靠 books Flow 自动重发列表；一次性读改写下改为显式回传（见文件头登记）
      this.emitBooksChanged(urls);
      return true;
    } catch (err) {
      Logger.error('moveSelectedToGroup failed: ' + (err as Error).message);
      return false;
    }
  }

  /** 上游 DeleteBooks：删书籍行 + 章节缓存；删除源文件能力未移植 */
  async deleteSelectedBooks(): Promise<number> {
    const urls: string[] = this.state.selectedBookUrls.slice();
    let deleted: number = 0;
    try {
      for (const url of urls) {
        await AppModule.books.delete(url);
        await AppModule.chapters.delByBook(url);
        deleted++;
      }
      this.clearBookSelection();
      await this.load();
      // 上游靠 books Flow 自动重发列表；一次性读改写下改为显式回传（见文件头登记）
      this.emitBooksChanged(urls);
    } catch (err) {
      Logger.error('deleteSelectedBooks failed: ' + (err as Error).message);
    }
    return deleted;
  }

  /** 上游 books 列表投影：分组过滤 + 排序 */
  private applyFilter(): void {
    let filtered: Book[] = this.allBooks;
    if (this.state.groupId === 0) {
      filtered = this.allBooks.filter((book: Book) => book.groupId === 0);
    } else if (this.state.groupId !== -1) {
      filtered = this.allBooks.filter((book: Book) => book.groupId === this.state.groupId);
    }
    this.state.books = sortBooks(filtered, this.state.bookSort, this.state.bookSortOrder);
  }

  visibleBookUrls(): string[] {
    const urls: string[] = [];
    for (const book of this.state.books) {
      urls.push(book.bookUrl);
    }
    return urls;
  }

  /** 上游 resolveSelectedBooks：回查实体（书可能在本页之外被删，url 不能继续留在选中集合） */
  private resolveSelectedBooks(): void {
    const resolved: Book[] = [];
    const stillExists: string[] = [];
    for (const url of this.state.selectedBookUrls) {
      const book: Book | undefined = this.allBooks.find((item: Book) => item.bookUrl === url);
      if (book !== undefined) {
        resolved.push(book);
        stillExists.push(url);
      }
    }
    this.state.selectedBookUrls = stillExists;
    this.state.selectedBooks = resolved;
  }

  // ---------------- 导出设置（上游 BookExportSettingsGateway） ----------------

  exportSettings(): BookExportSettings {
    return SettingsGateways.bookExport.currentSettings;
  }

  saveExportSettings(transform: (current: BookExportSettings) => BookExportSettings): void {
    SettingsGateways.bookExport.update(transform);
  }

  // ---------------- 批量换源 ----------------

  /**
   * 上游 batchChangeBookSource 读的是「换源设置里的迁移开关」（ChangeSourceSettings），
   * 不是页面临时状态 —— 与详情页换源共用同一份设置，两个入口语义才一致。
   */
  currentChangeSourceOptions(): ChangeSourceMigrationOptions {
    const settings: ChangeSourceSettings = ChangeSourceSettings.read(AppConfigStore.preferences);
    const options: ChangeSourceMigrationOptions = new ChangeSourceMigrationOptions();
    options.migrateChapters = settings.migrateChapters;
    options.migrateReadingProgress = settings.migrateReadingProgress;
    options.migrateGroup = settings.migrateGroup;
    options.migrateCover = settings.migrateCover;
    options.migrateCategory = settings.migrateCategory;
    options.migrateRemark = settings.migrateRemark;
    options.migrateAuthor = settings.migrateAuthor;
    options.migrateReadConfig = settings.migrateReadConfig;
    options.deleteDownloadedChapters = settings.deleteDownloadedChapters;
    return options;
  }

  /** 批量换源的目标源下拉：启用中的书源（上游同一个 bookSourceDao.enabled 过滤） */
  async loadEnabledSources(): Promise<BookSource[]> {
    try {
      return await AppModule.bookSources.getAllEnabled();
    } catch (err) {
      Logger.error('BookshelfManageController.loadEnabledSources failed: ' + (err as Error).message);
      return [];
    }
  }

  /**
   * 上游 BookshelfManageScreenViewModel.batchChangeBookSource → 逐本 changeTo。
   * 逐本语义由 domain 用例承担：本地书 / 同源跳过，搜索或目录失败计入 failed，不中断队列。
   *
   * 返回计数供页面提示；进度写进 state.changeSourceProgress（页面直接显示）。
   */
  async batchChangeSource(source: BookSource): Promise<BatchChangeBookSourceResult> {
    const books: Book[] = this.state.selectedBooks.slice();
    this.state.isChangingSource = true;
    this.state.changeSourceProgress = '0 / ' + books.length.toString();
    this.state.changeSourceMessage =
      '开始换源：' + books.length.toString() + ' 本 → ' + source.bookSourceName;
    this.state.changeSourceError = '';
    let result: BatchChangeBookSourceResult = new BatchChangeBookSourceResult(0, 0, 0);
    try {
      result = await ChangeSourceWorkflow.batchChangeTo(books, source, this.currentChangeSourceOptions(),
        (current: number, total: number, bookName: string): void => {
          this.state.changeSourceProgress = current.toString() + ' / ' + total.toString() + '  ' + bookName;
        });
      let message: string = '换源完成：成功 ' + result.changedCount.toString()
        + ' 本，失败 ' + result.failedCount.toString()
        + ' 本，跳过 ' + result.skippedCount.toString() + ' 本';
      // 降级项不是「成功」的一部分：逐项显示，避免用户以为阅读器已跟着换源刷新。
      if (result.warnings.length > 0) {
        message += '（降级 ' + result.warnings.length.toString() + ' 项：' + result.warnings[0] + '）';
      }
      this.state.changeSourceMessage = message;
      this.state.selectedBookUrls = [];
      this.state.selectedBooks = [];
      await this.load();
    } catch (err) {
      this.state.changeSourceError = '批量换源失败：' + (err as Error).message;
      Logger.error('BookshelfManageController.batchChangeSource failed: ' + (err as Error).message);
    } finally {
      this.state.isChangingSource = false;
      this.state.changeSourceProgress = '';
    }
    return result;
  }

  // ---------------- 换源候选预览：纯控制四动作 + 移除 + 跳详情（上游 :889-:1017） ----------------
  // 上游把「批量换源」拆成两段：先 prepare 出候选预览列表（数据面，波 2/3 接），再对预览逐项
  // skip / select / update / remove / open。本波先补齐控制流与状态断言；items 的装填入口在波 2/3。

  /** 上游 skipPreviewItem（:917）：该预览项置 Skipped（不可变更新，其余项原样） */
  private skipPreviewItem(oldBookUrl: string): void {
    this.state.batchChangePreviewItems = this.state.batchChangePreviewItems.map(
      (item: BatchChangeSourcePreviewItem) => {
        if (item.oldBook.bookUrl === oldBookUrl) {
          return new BatchChangeSourcePreviewItem(item.oldBook, item.candidates, item.selectedCandidateIndex,
            BatchChangeSourcePreviewStatus.SKIPPED);
        }
        return item;
      });
  }

  /** 上游 selectPreviewCandidate（:931）：候选下标夹到 [0, size-1]，状态置 Matched */
  private selectPreviewCandidate(oldBookUrl: string, candidateIndex: number): void {
    this.state.batchChangePreviewItems = this.state.batchChangePreviewItems.map(
      (item: BatchChangeSourcePreviewItem) => {
        if (item.oldBook.bookUrl === oldBookUrl) {
          const clamped: number = Math.min(Math.max(candidateIndex, 0), Math.max(item.candidates.length - 1, 0));
          return new BatchChangeSourcePreviewItem(item.oldBook, item.candidates, clamped,
            BatchChangeSourcePreviewStatus.MATCHED);
        }
        return item;
      });
  }

  /** 上游 updatePreviewItem（:951）：新候选插到队首、选中下标归 0、状态置 Matched（章数写回候选书） */
  private updatePreviewItem(oldBookUrl: string, source: BookSource, book: Book, chapterCount: number): void {
    this.state.batchChangePreviewItems = this.state.batchChangePreviewItems.map(
      (item: BatchChangeSourcePreviewItem) => {
        if (item.oldBook.bookUrl === oldBookUrl) {
          book.totalChapterNum = chapterCount;
          const candidates: BatchChangeSourceCandidate[] =
            [new BatchChangeSourceCandidate(source, book, chapterCount)];
          for (const existing of item.candidates) {
            candidates.push(existing);
          }
          return new BatchChangeSourcePreviewItem(item.oldBook, candidates, 0,
            BatchChangeSourcePreviewStatus.MATCHED);
        }
        return item;
      });
  }

  /** 上游 removePreviewItem（:1017）：预览队列去掉该项 + cacheVersion 自增 */
  private removePreviewItem(oldBookUrl: string): void {
    const remaining: BatchChangeSourcePreviewItem[] = [];
    for (const item of this.state.batchChangePreviewItems) {
      if (item.oldBook.bookUrl !== oldBookUrl) {
        remaining.push(item);
      }
    }
    this.state.batchChangePreviewItems = remaining;
    this.state.cacheVersion = this.state.cacheVersion + 1;
  }

  /**
   * 上游 openBookInfoPreview（:1006）：未入架的候选书先把实体落搜索表
   * （详情页 initData 按 bookUrl 查不到书会按「临时书」兜底，落表后才能查到），再发 OpenBookInfo。
   */
  private async openBookInfoPreview(book: Book, inBookshelf: boolean): Promise<void> {
    if (!inBookshelf) {
      const searchBook: SearchBook = BookshelfManageController.toSearchBook(book);
      await AppModule.searchRepository.saveSearchBooks([searchBook]);
    }
    this.emit(BookshelfManageEffect.openBookInfo(book.bookUrl, book.name, book.author));
  }

  /**
   * 上游 Book.toSearchBook()（app/src/main/java/io/legado/app/data/entities/Book.kt:385）的字段映射。
   * model/webBook/BookList.ets:255 已有一份同映射（私有静态，实体方法归属别的写域，同因先例）；
   * 本文件不能 import 它，只能按上游逐字再映一份 —— 族登记见 docs/facts/reuse-index.json
   * 的 bookToSearchBook，实体方法落地后两份一起删。
   */
  private static toSearchBook(book: Book): SearchBook {
    const searchBook: SearchBook = new SearchBook();
    searchBook.bookUrl = book.bookUrl;
    searchBook.origin = book.origin;
    searchBook.originName = book.originName;
    searchBook.originOrder = book.originOrder;
    searchBook.name = book.name;
    searchBook.author = book.author;
    searchBook.kind = book.kind;
    searchBook.coverUrl = book.coverUrl;
    searchBook.intro = book.intro;
    searchBook.wordCount = book.wordCount;
    searchBook.latestChapterTitle = book.latestChapterTitle;
    searchBook.tocUrl = book.tocUrl;
    searchBook.type = book.type;
    searchBook.variable = book.variable;
    searchBook.infoHtml = book.infoHtml;
    searchBook.tocHtml = book.tocHtml;
    return searchBook;
  }

  // ---------------- 变更回传（上游 :1118-:1126 + 一次性读改写） ----------------

  /**
   * 上游 emitBookChanged（:1118）：cacheVersion 自增 + NotifyBookChanged 副作用。
   * 本端 NotifyBookChanged 由页面收口成 syncState + requestShelfRefresh（见 Screen.onBooksChanged）。
   */
  private emitBookChanged(bookUrl: string): void {
    this.state.cacheVersion = this.state.cacheVersion + 1;
    this.emit(BookshelfManageEffect.notifyBookChanged(bookUrl));
  }

  /**
   * 上游 emitBooksChanged（:1123）：空集早退 + cacheVersion 自增（上游无副作用，靠 Flow 重发列表）。
   * 一次性读改写下补一条 NOTIFY_BOOKS_CHANGED：书架页（MainNavigator.requestShelfRefresh）
   * 与管理页（syncState）都重读库 —— 这是 #11/#12 登记的行为等价替代，不是上游原语义。
   */
  private emitBooksChanged(bookUrls: string[]): void {
    if (bookUrls.length === 0) {
      return;
    }
    this.state.cacheVersion = this.state.cacheVersion + 1;
    this.emit(BookshelfManageEffect.notifyBooksChanged(bookUrls));
  }

  // ---------------- 未移植能力的统一提示 ----------------

  /** 上游 CacheBook / ExportBookService / ChangeBookSourceUseCase 的占位 */
  unavailable(capability: string): string {
    return capability + '尚未移植（依赖 ' + capability + ' 服务）';
  }
}
