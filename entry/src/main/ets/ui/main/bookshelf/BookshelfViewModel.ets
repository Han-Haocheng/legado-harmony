import { AppModule } from '../../../di/AppModule';
import { MainNavigator } from '../MainNavigator';
import { Book } from '../../../data/entities/Book';
import { BookGroup } from '../../../data/entities/BookGroup';
import { BookShelfItem } from '../../../data/entities/BookShelfItem';
import { TagGroupRule } from '../../../data/entities/TagGroupRule';
import { AppDatabase } from '../../../data/AppDatabase';
import { BookshelfQuery } from '../../../data/repository/BookshelfQuery';
import { Logger } from '../../../utils/AppLog';
import { BookUiItem, BookshelfGroupUi, isBookLocked, toBookUiItem, toBookshelfGroupUi } from './BookshelfModels';
import { BookshelfEffect, BookshelfIntent, BookshelfIntentKind, BookshelfUiState } from './BookshelfContract';
import { refreshTocUseCase } from './RefreshTocPorts';
import { RefreshTocResult } from '../../../domain/usecase/RefreshTocUseCase';
import { SettingsGateways } from '../../../help/config/settings/SettingsGateways';

/**
 * 排序码：与上游 bookSort 取值一致（上游 data/repository/BookshelfRepository.kt:22-48）。
 * 分组上设了 bookSort >= 0 时，分组覆盖全局设置（上游 sortBooks 第一行）。
 */
export const SHELF_SORT_TIME: number = 0;
export const SHELF_SORT_LATEST: number = 1;
export const SHELF_SORT_NAME: number = 2;
export const SHELF_SORT_MANUAL: number = 3;
export const SHELF_SORT_DOUBLE: number = 4;
export const SHELF_SORT_AUTHOR: number = 5;
/** 本端扩展：加入时间（books.add_time；上游没有这个排序项，保留是因为旧书架一直有） */
export const SHELF_SORT_ADDED: number = 6;

/** 排序方向：与上游 bookshelfSortOrder 一致（0 升序 / 1 降序） */
export const SHELF_ORDER_ASC: number = 0;
export const SHELF_ORDER_DESC: number = 1;

/**
 * 上游 AppConst.MAX_THREAD（constant/AppConst.kt:27 = 9）：更新目录的并发上限。
 * 本端 constant/ 暂无该常量（不在本卡写域）；归位后删掉这里、改引 constant/AppConst。
 */
export const REFRESH_TOC_MAX_THREAD: number = 9;

/** 排序项文案（页面菜单与设置弹层共用一个来源） */
export function shelfSortLabel(code: number): string {
  if (code === SHELF_SORT_LATEST) {
    return '按最新章节';
  }
  if (code === SHELF_SORT_NAME) {
    return '按书名';
  }
  if (code === SHELF_SORT_MANUAL) {
    return '手动排序';
  }
  if (code === SHELF_SORT_DOUBLE) {
    return '按最近有变化';
  }
  if (code === SHELF_SORT_AUTHOR) {
    return '按作者';
  }
  if (code === SHELF_SORT_ADDED) {
    return '按加入时间';
  }
  return '按阅读进度';
}

/**
 * 排序项默认方向：时间类默认降序，名称/手动默认升序。
 * 旧 5 档（shelfSort 0-4）各自固定方向，迁移到「排序码 + 方向」两键后由本函数给出默认值。
 */
export function shelfSortDefaultOrder(code: number): number {
  if (code === SHELF_SORT_NAME || code === SHELF_SORT_MANUAL || code === SHELF_SORT_AUTHOR) {
    return SHELF_ORDER_ASC;
  }
  return SHELF_ORDER_DESC;
}

/**
 * 书架排序的唯一实现：Book → 上游排序行 → BookshelfRepository.sortBooks → Book。
 *
 * 新书架（本文件 ViewModel）、BookshelfRouteScreen、BookshelfManagePanel 共用本函数，
 * 禁止再写第二份比较器。group 非空且 bookSort >= 0 时由分组覆盖全局排序码（上游 sortBooks 第一行）。
 */
export function sortBooksByCode(list: Book[], group: BookGroup | null, code: number, order: number): Book[] {
  if (code === SHELF_SORT_ADDED) {
    // 本端扩展档：上游没有「加入时间」，按 books.add_time 排（旧书架一直有这一档）
    const copy: Book[] = list.slice();
    copy.sort((a: Book, b: Book): number => order === SHELF_ORDER_ASC ? a.addTime - b.addTime : b.addTime - a.addTime);
    return copy;
  }
  const rows: BookShelfItem[] = [];
  for (const book of list) {
    rows.push(toSortRow(book));
  }
  const sortedRows: BookShelfItem[] = AppModule.bookshelfRepository.sortBooks(rows, group, code, order);
  const byUrl: Map<string, Book> = new Map<string, Book>();
  for (const book of list) {
    byUrl.set(book.bookUrl, book);
  }
  const out: Book[] = [];
  for (const row of sortedRows) {
    const book: Book | undefined = byUrl.get(row.bookUrl);
    if (book !== undefined) {
      out.push(book);
    }
  }
  return out;
}

/** Book → 上游排序行（只用排序涉及的列） */
function toSortRow(book: Book): BookShelfItem {
  const row: BookShelfItem = new BookShelfItem();
  row.bookUrl = book.bookUrl;
  row.name = book.name;
  row.author = book.author;
  row.latestChapterTime = book.latestChapterTime;
  row.durChapterTime = book.durChapterTime;
  row.order = book.order;
  return row;
}

/**
 * 书架 ViewModel。上游：ui/main/bookshelf/BookshelfViewModel.kt（1,436 行）
 *
 * 本轮承接：分组（位掩码过滤）/ 排序（6 种上游排序 + 方向 + 分组覆盖）/ 搜索（5 字段）/
 * 删除 / 批量选择与移动 / 刷新 / 导入。
 *
 * 口径（与上游一致，不再各自实现）：
 *   过滤 → data/repository/BookshelfQuery.ets（上游 BookDao.flowByUserGroup + matchesSearchKey）
 *   排序 → data/repository/BookshelfRepository.ets（上游 BookshelfRepository.sortBooks，1:1）
 * 私有书籍解锁（PrivateAccessGateway）与封面预取仍未移植，私有字段恒为「未启用」。
 */
export class BookshelfViewModel {
  state: BookshelfUiState;
  /** 分组过滤前的全量书籍（Book 实体，过滤/排序都在这层做） */
  private allBooks: Book[] = [];
  /** 分组实体（要 bookSort 覆盖，UI 投影里没有） */
  private groupEntities: BookGroup[] = [];
  onChanged: () => void = () => {};
  onEffect: (effect: BookshelfEffect) => void = () => {};

  constructor(state: BookshelfUiState) {
    this.state = state;
  }

  /** 首次加载 / 外部变更后重载 */
  async load(): Promise<void> {
    try {
      const books: Book[] = await AppModule.books.getAll();
      const groups: BookGroup[] = await AppModule.bookGroupRepository.flowAll();
      this.allBooks = books;
      this.groupEntities = groups;
      const groupUis: BookshelfGroupUi[] = [];
      for (const group of groups) {
        groupUis.push(toBookshelfGroupUi(group, this.countInGroup(group.groupId), group.show));
      }
      this.state.groups = groupUis;
      this.state.totalCount = books.length;
      this.applyFilter();
      this.notify();
    } catch (err) {
      Logger.error('bookshelf load failed: ' + (err as Error).message);
      this.onEffect(BookshelfEffect.toast('读取书架失败'));
    }
  }

  /** 某分组下的书数（位掩码口径，与上面过滤同一条判据） */
  private countInGroup(groupId: number): number {
    let count: number = 0;
    for (const book of this.allBooks) {
      if (BookshelfQuery.matchesGroup(book.groupId, groupId)) {
        count = count + 1;
      }
    }
    return count;
  }

  /**
   * 某个分组的可见书（分组 + 搜索 + 排序），页面按分组各取一份用于 LazyForEach。
   * 「全部」= BookshelfQuery.GROUP_ALL。
   */
  booksFor(groupId: number): BookUiItem[] {
    const filtered: Book[] = BookshelfQuery.filterBooks(this.allBooks, groupId, this.state.searchKey);
    const sorted: Book[] = this.sortBooks(filtered, groupId);
    const items: BookUiItem[] = [];
    for (const book of sorted) {
      items.push(toBookUiItem(book, book.groupId));
    }
    return items;
  }

  private applyFilter(): void {
    this.state.books = this.booksFor(this.state.currentGroupId);
    this.state.loadedCount = this.state.books.length;
  }

  private sortBooks(list: Book[], groupId: number): Book[] {
    const order: number = this.state.sortAscending ? SHELF_ORDER_ASC : SHELF_ORDER_DESC;
    return sortBooksByCode(list, this.findGroup(groupId), this.state.sort, order);
  }

  private findGroup(groupId: number): BookGroup | null {
    for (const group of this.groupEntities) {
      if (group.groupId === groupId) {
        return group;
      }
    }
    return null;
  }

  private notify(): void {
    this.onChanged();
  }

  /** 单入口：与上游 onIntent 对齐（只分发已承接的意图，其余明确提示） */
  async onIntent(intent: BookshelfIntent): Promise<void> {
    if (intent.kind === BookshelfIntentKind.CHANGE_GROUP) {
      this.state.currentGroupId = intent.groupId;
      this.persistGroupFilter(intent.groupId);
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
      }
      this.applyFilter();
      this.notify();
      return;
    }
    if (intent.kind === BookshelfIntentKind.CHANGE_SORT) {
      this.state.sort = intent.sort;
      this.applyFilter();
      this.notify();
      return;
    }
    if (intent.kind === BookshelfIntentKind.SET_SORT_ORDER) {
      this.state.sortAscending = intent.sortOrder === SHELF_ORDER_ASC;
      this.applyFilter();
      this.notify();
      return;
    }
    if (intent.kind === BookshelfIntentKind.TOGGLE_LAYOUT) {
      this.state.gridMode = !this.state.gridMode;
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
      // 2026-12-13 用户令：全清后已无选择对象，编辑态随之退出，不残留空编辑态
      this.state.selectedBookUrls = [];
      this.state.editMode = false;
      this.notify();
      return;
    }
    if (intent.kind === BookshelfIntentKind.SELECT_ALL_VISIBLE) {
      // 上游 BookshelfViewModel selectAllVisible：当前分组可见书（state.books）全量入选
      const urls: string[] = [];
      for (const book of this.state.books) {
        urls.push(book.bookUrl);
      }
      this.state.selectedBookUrls = urls;
      this.notify();
      return;
    }
    if (intent.kind === BookshelfIntentKind.INVERT_VISIBLE_SELECTION) {
      // 上游 invertVisibleSelection：可见范围内反选（未选入选、已选移除）
      const next: string[] = [];
      for (const book of this.state.books) {
        if (this.state.selectedBookUrls.indexOf(book.bookUrl) < 0) {
          next.push(book.bookUrl);
        }
      }
      this.state.selectedBookUrls = next;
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
    if (intent.kind === BookshelfIntentKind.DELETE_BOOKS) {
      await this.deleteBooks(intent.bookUrls);
      return;
    }
    if (intent.kind === BookshelfIntentKind.REFRESH_BOOKS || intent.kind === BookshelfIntentKind.REFRESH_ALL) {
      await this.load();
      return;
    }
    if (intent.kind === BookshelfIntentKind.IMPORT_LOCAL_BOOKS) {
      await this.importLocalBooks();
      return;
    }
    if (intent.kind === BookshelfIntentKind.SCROLL_TO_TOP) {
      this.onEffect(BookshelfEffect.scrollToTop());
      return;
    }
    this.onEffect(BookshelfEffect.toast('该功能尚未移植'));
  }

  /**
   * 标签过滤持久化（2026-12-13 用户令）：与 shelfLayout/shelfSortCode 同一条
   * AppStorage+PersistentStorage 机制（pages/Index.ets persistProp 块注册键），不建第二套存储。
   * 写 = 点选标签即时存 groupId（CHANGE_GROUP 入口）；读 = 页面 aboutToAppear 恢复；
   * 持久化值失效（标签被删）由页面清键回落「全部」。
   */
  private persistGroupFilter(groupId: number): void {
    AppStorage.setOrCreate<number>('shelfGroupFilter', groupId);
  }

  /** 上次保存的标签过滤 groupId（未保存过 = 0「全部」） */
  static savedGroupFilter(): number {
    const saved: number | undefined = AppStorage.get<number>('shelfGroupFilter');
    return saved === undefined ? 0 : saved;
  }

  /** 清除标签过滤键（持久化值失效时回落「全部」） */
  static clearSavedGroupFilter(): void {
    AppStorage.setOrCreate<number>('shelfGroupFilter', 0);
  }

  /**
   * 注册持久化键（页面 aboutToAppear 调用一次）。官方约束：persistProp 必须晚于
   * loadContent 回调（UI 实例初始化成功）才生效——组件期调用天然满足该时序。
   * pages/Index.ets 在本车道禁碰清单内，键注册落书架车道（机制与 shelfLayout 等
   * 同一条 AppStorage+PersistentStorage 链，仅注册点不同，偏离已在 PR 正文说明）。
   */
  static ensureGroupFilterPersistence(): void {
    PersistentStorage.persistProp('shelfGroupFilter', 0);
  }

  /** 选择态全量归零（2026-12-13 用户令：离开书架回家不残留；与 EXIT_EDIT_MODE 同语义） */
  resetSelection(): void {
    this.state.editMode = false;
    this.state.selectedBookUrls = [];
    this.notify();
  }

  /**
   * 选中书籍的标签并集（books.group 位或）——选择模式「标签处理」Sheet 的初始勾选态
   * （2026-12-13 用户令 #183 选择模式规格勾选 1：初始勾选 = 选中书籍标签并集视图）。
   */
  tagMaskOfSelected(bookUrls: string[]): number {
    let mask: number = 0;
    for (const url of bookUrls) {
      for (const book of this.allBooks) {
        if (book.bookUrl === url) {
          mask = mask | book.group;
          break;
        }
      }
    }
    return mask;
  }

  /**
   * 批量加标签（勾选）：books.group 位或上组位，只加不减——与 BookExtensions.applyTagGroupRules /
   * TagGroupRuleApplier 同一条位掩码口径（number 32 位有符号位或的 C 类退化见彼处 TODO）。
   * 写入走 AppModule.books.updateAll（上游 update(vararg) 对应物），只写变化的行。
   */
  async addBooksTag(bookUrls: string[], groupId: number): Promise<void> {
    await this.writeBooksTag(bookUrls, groupId, true);
  }

  /** 批量移除标签（取消勾选）：books.group 按位清零该组位；只写变化的行。 */
  async removeBooksTag(bookUrls: string[], groupId: number): Promise<void> {
    await this.writeBooksTag(bookUrls, groupId, false);
  }

  private async writeBooksTag(bookUrls: string[], groupId: number, add: boolean): Promise<void> {
    try {
      const updates: Book[] = [];
      for (const url of bookUrls) {
        for (const book of this.allBooks) {
          if (book.bookUrl !== url) {
            continue;
          }
          const next: number = add ? (book.group | groupId) : (book.group & ~groupId);
          if (next !== book.group) {
            const copy: Book = Book.copyOf(book);
            copy.group = next;
            updates.push(copy);
          }
          break;
        }
      }
      if (updates.length > 0) {
        await AppModule.books.updateAll(updates);
      }
      await this.load();
      this.onEffect(BookshelfEffect.toast(add ? '已加标签' : '已移除标签'));
    } catch (err) {
      Logger.error('writeBooksTag failed: ' + (err as Error).message);
      this.onEffect(BookshelfEffect.toast('标签更新失败'));
    }
  }

  /**
   * 批量删除：上游 DeleteBooksUseCase 的顺序是「先删目录、再删书行」，中途失败时书架行还在可重试。
   * 本地源文件删除（deleteOriginal）与书源回调端口尚未接入，见报告未验证项。
   */
  private async deleteBooks(bookUrls: string[]): Promise<void> {
    try {
      let done: number = 0;
      for (const url of bookUrls) {
        await AppModule.chapters.delByBook(url);
        await AppModule.books.delete(url);
        done = done + 1;
      }
      this.state.selectedBookUrls = [];
      this.state.editMode = false;
      await this.load();
      this.onEffect(BookshelfEffect.toast('已删除 ' + done.toString() + ' 本书'));
    } catch (err) {
      Logger.error('deleteBooks failed: ' + (err as Error).message);
      this.onEffect(BookshelfEffect.toast('删除失败'));
    }
  }

  /** 新建分组（上游 GroupManageSheet 的「新建」）：order 取现有分组数，与旧书架页 saveGroup 一致 */
  async createGroup(groupName: string): Promise<void> {
    const name: string = groupName.trim();
    if (name.length === 0) {
      this.onEffect(BookshelfEffect.toast('分组名称不能为空'));
      return;
    }
    try {
      const group: BookGroup = new BookGroup();
      group.groupName = name;
      group.order = this.groupEntities.length;
      await AppModule.bookGroups.insert(group);
      await this.load();
      this.onEffect(BookshelfEffect.toast('已创建分组'));
    } catch (err) {
      Logger.error('createGroup failed: ' + (err as Error).message);
      this.onEffect(BookshelfEffect.toast('创建分组失败'));
    }
  }

  /** 标签分组规则列表（上游 ui/tagGroupRule/TagGroupRuleViewModel 的 flowAll；本端一次性快照） */
  async tagGroupRules(): Promise<TagGroupRule[]> {
    try {
      return await AppModule.tagGroupRuleRepository.getAll();
    } catch (err) {
      Logger.error('tagGroupRules failed: ' + (err as Error).message);
      return [];
    }
  }

  /**
   * 已有自定义分组名（groupId > 0，排除内置负 id 组）。规则编辑面的「选已有分组」数据源。
   * 注：上游 TagGroupRuleEditSheet 的分组名是**纯输入框**（pin 2e2c63c 该文件 :123-131），没有下拉；
   * 本端加下拉是为少造空组（手打错字会被 applyTagGroupRules 的 getByName→新建 变成一个空组），
   * 属前端面交互改进，不动数据语义，输入框仍保留（新组名照样能手打）。
   */
  async bookGroupNames(): Promise<string[]> {
    try {
      const groups: BookGroup[] = await AppModule.bookGroupRepository.flowAll();
      const names: string[] = [];
      const seen: Set<string> = new Set<string>();
      for (const group of groups) {
        if (group.groupId > 0 && group.groupName.length > 0 && !seen.has(group.groupName)) {
          seen.add(group.groupName);
          names.push(group.groupName);
        }
      }
      return names;
    } catch (err) {
      Logger.error('bookGroupNames failed: ' + (err as Error).message);
      return [];
    }
  }

  /**
   * 新增一条标签分组规则。成功返回 null，失败返回给用户看的原因（前端面文案，不是上游契约）。
   * 上游 Profile 侧的规则编辑走 TagGroupRuleEditSheet + 表单校验；本端最小编辑面只校验「非空 + 正则可编译」。
   */
  async addTagGroupRule(pattern: string, groupName: string): Promise<string | null> {
    const trimmedPattern: string = pattern.trim();
    const trimmedGroupName: string = groupName.trim();
    if (trimmedPattern.length === 0 || trimmedGroupName.length === 0) {
      return '正则和分组名都不能为空';
    }
    try {
      new RegExp(trimmedPattern);
    } catch (err) {
      return '正则不合法：' + (err as Error).message;
    }
    try {
      const rule: TagGroupRule = new TagGroupRule();
      rule.pattern = trimmedPattern;
      rule.groupName = trimmedGroupName;
      // 追加到末尾：dao.maxOrder 是 COALESCE(MAX(order), -1)，+1 得到 0,1,2… 的稳定顺序（表按 order 升序读）
      rule.order = (await AppModule.tagGroupRuleRepository.getMaxOrder()) + 1;
      await AppModule.tagGroupRuleRepository.insert([rule]);
      return null;
    } catch (err) {
      Logger.error('addTagGroupRule failed: ' + (err as Error).message);
      return '添加规则失败';
    }
  }

  /** 删除一条标签分组规则 */
  async deleteTagGroupRule(rule: TagGroupRule): Promise<void> {
    try {
      await AppModule.tagGroupRuleRepository.delete([rule]);
    } catch (err) {
      Logger.error('deleteTagGroupRule failed: ' + (err as Error).message);
      this.onEffect(BookshelfEffect.toast('删除规则失败'));
    }
  }

  /**
   * 应用标签分组规则（上游 ui/tagGroupRule/TagGroupRuleViewModel.syncGroups:228-237：
   * bookRepository.getAll + repository.getAll + applyTagGroupRules，成功提示「分组同步完成」）。
   * 上游 2 参 applyTagGroupRules 自己开事务（appDb.runInTransaction）；本端事务入口在数据层，这里包一层。
   * 规则为空时不再静默成功：明确提示「没有规则可应用」并返回 false（界面上的按钮同时置灰）。
   */
  async applyTagGroupRules(): Promise<boolean> {
    try {
      const rules: TagGroupRule[] = await AppModule.tagGroupRuleRepository.getAll();
      if (rules.length === 0) {
        this.onEffect(BookshelfEffect.toast('没有标签分组规则可应用，先添加规则'));
        return false;
      }
      await AppDatabase.withTransaction(async (): Promise<void> => {
        await AppModule.tagGroupRuleApplier.applyInCurrentTransaction();
      });
      await this.load();
      this.onEffect(BookshelfEffect.toast('分组同步完成'));
      return true;
    } catch (err) {
      Logger.error('applyTagGroupRules failed: ' + (err as Error).message);
      this.onEffect(BookshelfEffect.toast('应用标签分组规则失败'));
      return false;
    }
  }

  private async importLocalBooks(): Promise<void> {
    try {
      const imported: Book[] = await AppModule.importer.importLocalBooks();
      // #279：加书成功点统一广播 shelfRefreshTick，书架经 onShelfRefreshTick 单一权威路径重载（不再页内直呼 load）
      MainNavigator.requestShelfRefresh();
      if (imported.length === 1) {
        this.onEffect(BookshelfEffect.toast('已导入《' + imported[0].name + '》'));
      } else if (imported.length > 1) {
        this.onEffect(BookshelfEffect.toast('已导入 ' + imported.length.toString() + ' 本书'));
      }
    } catch (err) {
      Logger.error('importLocalBooks failed: ' + (err as Error).message);
      // #345：失败原因透出（与 ImportBookScreen.importSelected 同口径）——「暂不支持 MOBI/AZW3」
      // 这类明确原因必须让用户看到，不再一律吞成「请确认文件格式」。
      this.onEffect(BookshelfEffect.toast('导入失败：' + (err as Error).message));
    }
  }

  /** 条目的锁定态（上游 isLocked）：私有网关未移植，privateEnabled 恒 false */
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

  /**
   * 检查更新（上游 BookshelfViewModel.upToc:1164-1168 + enqueueTocUpdate:1170-1187 + startUpTocJobLocked:1205-1228）。
   *
   * 上游口径：筛选 !isLocal && canUpdate → bookshelfRefreshingLimit 截断 → 队列去重 →
   * onEachParallel(updateConcurrency) 并发逐本走 refreshTocUseCase.execute；updateConcurrency =
   * downloadCacheSettings.threadCount 收敛到 1..AppConst.MAX_THREAD。
   *
   * 本端形态差异（内部实现）：上游是常驻队列 Job（waitUpTocBooks + upTocJob，为「边预取边更新」的服务态）；
   * 本端书架页只有一个入口，改成一次调用跑完的 worker 池（并发上限同上游），不做跨调用常驻队列。
   * 结果不静默：逐本给出 RefreshTocResult，结束后按「成功本数 / 新增章数 / 失败本数 + 首个失败原因」汇报，
   * 失败本的书在库里有 BookType.updateError 标（见 RefreshTocUseCase.markUpdateError）。
   */
  async checkUpdateAll(): Promise<void> {
    const settings = SettingsGateways.bookshelf.currentSettings;
    const limit: number = settings.bookshelfRefreshingLimit;
    const candidates: Book[] = [];
    for (const book of this.allBooks) {
      if (!Book.isLocal(book) && book.canUpdate) {
        candidates.push(book);
      }
    }
    const targets: Book[] = limit > 0 ? candidates.slice(0, limit) : candidates;
    if (targets.length === 0) {
      this.onEffect(BookshelfEffect.toast('没有可更新的书籍'));
      return;
    }
    const concurrency: number = Math.min(
      Math.max(SettingsGateways.downloadCache.currentSettings.threadCount, 1),
      REFRESH_TOC_MAX_THREAD);
    this.state.refreshing = true;
    this.notify();
    const results: RefreshTocResult[] = [];
    let cursor: number = 0;
    const worker = async (): Promise<void> => {
      while (true) {
        const index: number = cursor;
        cursor = cursor + 1;
        if (index >= targets.length) {
          return;
        }
        const book: Book = targets[index];
        this.state.updatingCount = this.state.updatingCount + 1;
        this.notify();
        try {
          results.push(await refreshTocUseCase().execute(book.bookUrl));
        } catch (err) {
          results.push(new RefreshTocResult(book.bookUrl, false, (err as Error).message, 0, 0, []));
        }
        this.state.updatingCount = this.state.updatingCount - 1;
        this.notify();
      }
    };
    const workers: Promise<void>[] = [];
    for (let index: number = 0; index < Math.min(concurrency, targets.length); index++) {
      workers.push(worker());
    }
    await Promise.all(workers);
    let successCount: number = 0;
    let newChapterCount: number = 0;
    const failures: string[] = [];
    for (const result of results) {
      if (result.success) {
        successCount = successCount + 1;
        newChapterCount = newChapterCount + result.newChapterCount;
      } else {
        failures.push(result.errorMessage);
        Logger.error('refreshToc failed: ' + result.bookUrl + ' -> ' + result.errorMessage);
      }
    }
    let message: string = '检查更新完成：' + successCount.toString() + ' 本成功，新增 '
      + newChapterCount.toString() + ' 章';
    if (failures.length > 0) {
      message = message + '，' + failures.length.toString() + ' 本失败（' + failures[0] + '）';
    }
    this.onEffect(BookshelfEffect.toast(message));
    await this.load();
    this.state.refreshing = false;
    this.notify();
  }

  /**
   * 重命名分组（W2-v2 标签设置 Sheet，上游 GroupManageSheet 重命名对应物）：
   * 改 groupName 持久化后重读库；名字为空/重复时静默拒绝（Sheet 侧已拦，这里兜底）。
   */
  async renameGroup(groupId: number, newName: string): Promise<void> {
    const name: string = newName.trim();
    if (name.length === 0) {
      return;
    }
    for (const group of this.groupEntities) {
      if (group.groupId !== groupId && group.groupName === name) {
        this.onEffect(BookshelfEffect.toast('已有同名标签'));
        return;
      }
    }
    for (const group of this.groupEntities) {
      if (group.groupId === groupId) {
        group.groupName = name;
        try {
          await AppModule.bookGroups.update(group);
        } catch (err) {
          Logger.error('renameGroup failed: ' + (err as Error).message);
          this.onEffect(BookshelfEffect.toast('重命名失败'));
          return;
        }
        await this.load();
        return;
      }
    }
  }

  /**
   * 分组排序（W2-v2 标签设置 Sheet，上游 GroupManageSheet 拖拽排序对应物）：
   * order 相邻互换。delta=-1 与前一个换，delta=+1 与后一个换；「全部」(0) 不参与。
   */
  async swapGroupOrder(groupId: number, delta: number): Promise<void> {
    const groups: BookGroup[] = this.groupEntities.slice();
    let idx: number = -1;
    for (let i: number = 0; i < groups.length; i++) {
      if (groups[i].groupId === groupId) {
        idx = i;
        break;
      }
    }
    const target: number = idx + delta;
    if (idx < 0 || target < 0 || target >= groups.length) {
      return;
    }
    const a: BookGroup = groups[idx];
    const b: BookGroup = groups[target];
    const tmp: number = a.order;
    a.order = b.order;
    b.order = tmp;
    try {
      await AppModule.bookGroups.updateAll([a, b]);
    } catch (err) {
      Logger.error('swapGroupOrder failed: ' + (err as Error).message);
      this.onEffect(BookshelfEffect.toast('排序失败'));
      return;
    }
    await this.load();
  }

  /**
   * 删除分组（W2-v2 标签设置 Sheet；上游 GroupManageSheet 删除对应物）：
   * 组内书全部回「全部」（groupId 置 0），再删组——与上游 delete 语义一致（不迁书到别的组）。
   */
  async deleteGroup(groupId: number): Promise<void> {
    if (groupId <= 0) {
      return;
    }
    const urls: string[] = [];
    for (const book of this.allBooks) {
      if (book.groupId === groupId) {
        urls.push(book.bookUrl);
      }
    }
    try {
      for (const url of urls) {
        await AppModule.bookGroups.moveBook(url, 0);
      }
      await AppModule.bookGroups.delete(groupId);
    } catch (err) {
      Logger.error('deleteGroup failed: ' + (err as Error).message);
      this.onEffect(BookshelfEffect.toast('删除标签失败'));
      return;
    }
    await this.load();
  }
}
