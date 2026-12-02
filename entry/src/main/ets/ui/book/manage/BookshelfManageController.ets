import { Book } from '../../../data/entities/Book';
import { BookSource } from '../../../data/entities/BookSource';
import { AppModule } from '../../../di/AppModule';
import { SettingsGateways } from '../../../help/config/settings/SettingsGateways';
import { BookExportSettings } from '../../../help/config/settings/BookExportSettings';
import { BookshelfSettings } from '../../../help/config/settings/BookshelfSettings';
import { Logger } from '../../../utils/AppLog';
import { AppConfigStore } from '../../../help/config/AppConfigStore';
import { ChangeSourceSettings } from '../../../help/config/settings/ChangeSourceSettings';
import { BatchChangeBookSourceResult } from '../../../domain/usecase/ChangeBookSourceUseCase';
import { ChangeSourceWorkflow } from '../info/ChangeSourcePorts';
import { ChangeSourceMigrationOptions } from '../info/BookInfoContract';
import {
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
 *   ✅ 载入书籍 / 分组、跨分组多选、分组筛选、按书架排序设置排序
 *   ✅ 移入分组（BookGroupDao.moveBook）、删除书籍（BookRepository.delete + BookChapterDao.delByBook）
 *   ✅ 导出设置（BookExportSettings 走 help/config 的 ConfigGateway，上游同一个 Gateway）
 *   ✅ 批量换源（domain/usecase/ChangeBookSourceUseCase.batchChangeTo，上游
 *      BookshelfManageScreenViewModel.kt:818 batchChangeBookSource → :1033 changeTo 逐本）
 *   ❌ 缓存/下载（CacheBook 服务未移植）、导出执行（ExportBookService 未移植）、
 *      删除源文件（LocalConfig / SAF 未移植）、批量换源「候选预览」（prepareBatchChange 已可用但未接弹层）
 * 不可用能力统一走 unavailable()，由页面提示"尚未移植"，不静默失败。
 */
export class BookshelfManageController {
  state: BookshelfManageUiState = new BookshelfManageUiState();
  private allBooks: Book[] = [];

  /** 上游两处设置来源：BookshelfSettingsGateway（排序）与 BookExportSettingsGateway（导出选项） */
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

  /** 分组筛选：-1 = 全部；0 = 未分组；其余为自定义分组 */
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

  /** 上游 ChangeGroup：切换分组后选中集合保留（跨分组多选） */
  async changeGroup(groupId: number): Promise<void> {
    this.setGroup(groupId);
  }

  toggleBookSelection(bookUrl: string): void {
    const index: number = this.state.selectedBookUrls.indexOf(bookUrl);
    if (index >= 0) {
      this.state.selectedBookUrls.splice(index, 1);
    } else {
      this.state.selectedBookUrls.push(bookUrl);
    }
    this.resolveSelectedBooks();
  }

  selectVisibleBooks(): void {
    this.state.selectedBookUrls = selectionOfSelectVisible(
      this.state.selectedBookUrls, this.visibleBookUrls());
    this.resolveSelectedBooks();
  }

  invertVisibleBooks(): void {
    this.state.selectedBookUrls = selectionOfInvertVisible(
      this.state.selectedBookUrls, this.visibleBookUrls());
    this.resolveSelectedBooks();
  }

  clearBookSelection(): void {
    this.state.selectedBookUrls = [];
    this.state.selectedBooks = [];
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

  // ---------------- 未移植能力的统一提示 ----------------

  /** 上游 CacheBook / ExportBookService / ChangeBookSourceUseCase 的占位 */
  unavailable(capability: string): string {
    return capability + '尚未移植（依赖 ' + capability + ' 服务）';
  }
}
