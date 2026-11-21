/**
 * RSS 收藏页取数/选择逻辑 —— 上游 ui/rss/favorites/RssFavoritesViewModel.kt（163 行）逐意图对应。
 *
 * 上游用 combine(currentGroup, searchKey, isSearch, selectedIds, itemsFlow, groupsFlow) 算 UiState；
 * 本端改成「每次操作后 refresh() 重新读一次 DAO + 内存过滤」，过滤条件与上游逐条一致：
 *  - 搜索：仅在 isSearch && query 非空时按 title 包含（忽略大小写）过滤；
 *  - 分组：空串 = 全部，否则 flowByGroup(group)；
 *  - selectedIds 用 origin|link 作为 id（上游 RssFavoritesViewModel.itemId 同口径）。
 * 分组增删改：与上游相同，把 star.group 当逗号分隔的集合处理。
 */
import { RssStar } from '../../../data/entities/RssStar';
import { RssStarDao } from '../../../data/dao/RssStarDao';

/** 上游 RssFavoritesUiState */
export class RssFavoritesUiState {
  items: RssStar[] = [];
  selectedIds: Set<string> = new Set<string>();
  searchKey: string = '';
  isSearch: boolean = false;
  isLoading: boolean = false;
  currentGroup: string = '';
  groups: string[] = [];
}

export class RssFavoritesIntent {
  static readonly TOGGLE_SEARCH: string = 'toggleSearch';
  static readonly SEARCH: string = 'search';
  static readonly CHANGE_GROUP: string = 'changeGroup';
  static readonly TOGGLE_SELECTION: string = 'toggleSelection';
  static readonly SELECT_ALL: string = 'selectAll';
  static readonly INVERT_SELECTION: string = 'invertSelection';
  static readonly CLEAR_SELECTION: string = 'clearSelection';
  static readonly DELETE_SELECTED: string = 'deleteSelected';
  static readonly ADD_TO_GROUP: string = 'addToGroup';
  static readonly REMOVE_FROM_GROUP: string = 'removeFromGroup';
  static readonly DELETE_GROUP: string = 'deleteGroup';
  static readonly DELETE_ALL: string = 'deleteAll';
  static readonly DELETE_STAR: string = 'deleteStar';
}

export class RssFavoritesModel {
  private readonly store: RssStarDao | null;
  private onState: (state: RssFavoritesUiState) => void;
  private rawItems: RssStar[] = [];

  state: RssFavoritesUiState = new RssFavoritesUiState();

  constructor(store: RssStarDao | null, onState: (state: RssFavoritesUiState) => void) {
    this.store = store;
    this.onState = onState;
  }

  private emit(): void {
    this.onState(this.state);
  }

  /** 上游 itemId(star) = "${star.origin}|${star.link}" */
  static itemId(star: RssStar): string {
    return star.origin + '|' + star.link;
  }

  /** 重新读取：分组变化时换查询，搜索只在内存里过滤（与上游 combine 的推导顺序一致） */
  async refresh(): Promise<void> {
    const store: RssStarDao | null = this.store;
    if (store === null) {
      this.rawItems = [];
      this.state.items = [];
      this.state.isLoading = false;
      this.emit();
      return;
    }
    this.state.isLoading = true;
    this.emit();
    try {
      const items: RssStar[] = this.state.currentGroup.length === 0
        ? await store.all() : await store.flowByGroup(this.state.currentGroup);
      this.rawItems = items;
      this.state.groups = await store.flowGroups();
      this.applyFilter();
    } catch (err) {
      this.rawItems = [];
      this.state.items = [];
    } finally {
      this.state.isLoading = false;
      this.emit();
    }
  }

  /** 上游 combine 的 filtered：searching && query 非空才按标题包含过滤 */
  private applyFilter(): void {
    const query: string = this.state.searchKey;
    if (this.state.isSearch && query.length > 0) {
      const filtered: RssStar[] = [];
      for (let i = 0; i < this.rawItems.length; i++) {
        if (this.rawItems[i].title.toLowerCase().indexOf(query.toLowerCase()) >= 0) {
          filtered.push(this.rawItems[i]);
        }
      }
      this.state.items = filtered;
    } else {
      this.state.items = this.rawItems;
    }
  }

  /** 上游 ToggleSearch：关闭搜索时清空关键字 */
  toggleSearch(enabled: boolean): void {
    this.state.isSearch = enabled;
    if (!enabled) {
      this.state.searchKey = '';
    }
    this.applyFilter();
    this.emit();
  }

  search(query: string): void {
    this.state.searchKey = query;
    this.applyFilter();
    this.emit();
  }

  /** 上游 ChangeGroup：换分组清空选择 */
  async changeGroup(group: string): Promise<void> {
    this.state.currentGroup = group;
    this.state.selectedIds = new Set<string>();
    await this.refresh();
  }

  toggleSelection(star: RssStar): void {
    const id: string = RssFavoritesModel.itemId(star);
    const next: Set<string> = new Set<string>(this.state.selectedIds);
    if (next.has(id)) {
      next.delete(id);
    } else {
      next.add(id);
    }
    this.state.selectedIds = next;
    this.emit();
  }

  selectAll(): void {
    const next: Set<string> = new Set<string>();
    for (let i = 0; i < this.state.items.length; i++) {
      next.add(RssFavoritesModel.itemId(this.state.items[i]));
    }
    this.state.selectedIds = next;
    this.emit();
  }

  invertSelection(): void {
    const next: Set<string> = new Set<string>();
    for (let i = 0; i < this.state.items.length; i++) {
      const id: string = RssFavoritesModel.itemId(this.state.items[i]);
      if (!this.state.selectedIds.has(id)) {
        next.add(id);
      }
    }
    this.state.selectedIds = next;
    this.emit();
  }

  clearSelection(): void {
    this.state.selectedIds = new Set<string>();
    this.emit();
  }

  private async mutateSelected(mutator: (star: RssStar) => Promise<void>): Promise<void> {
    const store: RssStarDao | null = this.store;
    if (store === null) {
      return;
    }
    const selected: Set<string> = this.state.selectedIds;
    for (let i = 0; i < this.state.items.length; i++) {
      const star: RssStar = this.state.items[i];
      if (selected.has(RssFavoritesModel.itemId(star))) {
        await mutator(star);
      }
    }
    this.state.selectedIds = new Set<string>();
    await this.refresh();
  }

  /** 上游 DeleteSelected */
  async deleteSelected(): Promise<void> {
    await this.mutateSelected(async (star: RssStar): Promise<void> => {
      const store: RssStarDao | null = this.store;
      if (store !== null) {
        await store.delete(star.origin, star.link);
      }
    });
  }

  /** 上游 AddSelectedToGroup：与已有分组按逗号合并去重 */
  async addSelectedToGroup(group: string): Promise<void> {
    await this.mutateSelected(async (star: RssStar): Promise<void> => {
      const store: RssStarDao | null = this.store;
      if (store === null) {
        return;
      }
      const parts: string[] = star.group.split(',');
      const set: Set<string> = new Set<string>();
      for (let i = 0; i < parts.length; i++) {
        if (parts[i].trim().length > 0) {
          set.add(parts[i].trim());
        }
      }
      set.add(group);
      star.group = Array.from(set).join(',');
      await store.update(star);
    });
  }

  /** 上游 RemoveSelectedFromGroup */
  async removeSelectedFromGroup(group: string): Promise<void> {
    await this.mutateSelected(async (star: RssStar): Promise<void> => {
      const store: RssStarDao | null = this.store;
      if (store === null) {
        return;
      }
      const parts: string[] = star.group.split(',');
      const kept: string[] = [];
      for (let i = 0; i < parts.length; i++) {
        const item: string = parts[i].trim();
        if (item.length > 0 && item !== group) {
          kept.push(item);
        }
      }
      star.group = kept.join(',');
      await store.update(star);
    });
  }

  /** 上游 UpdateGroup(star, group)：单条改分组 */
  async updateGroup(star: RssStar, group: string): Promise<void> {
    const store: RssStarDao | null = this.store;
    if (store === null) {
      return;
    }
    star.group = group;
    await store.update(star);
    await this.refresh();
  }

  /** 上游 DeleteGroup(group)：删掉该分组下的所有收藏 */
  async deleteGroup(group: string): Promise<void> {
    const store: RssStarDao | null = this.store;
    if (store === null) {
      return;
    }
    await store.deleteByGroup(group);
    await this.refresh();
  }

  async deleteAll(): Promise<void> {
    const store: RssStarDao | null = this.store;
    if (store === null) {
      return;
    }
    await store.deleteAll();
    this.state.selectedIds = new Set<string>();
    await this.refresh();
  }

  /** 上游 DeleteStar(star) */
  async deleteStar(star: RssStar): Promise<void> {
    const store: RssStarDao | null = this.store;
    if (store === null) {
      return;
    }
    await store.delete(star.origin, star.link);
    await this.refresh();
  }
}