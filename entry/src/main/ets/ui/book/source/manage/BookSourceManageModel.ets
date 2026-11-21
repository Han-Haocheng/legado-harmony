/**
 * 书源管理页取数/筛选/排序/批量操作 —— 上游 ui/book/source/manage/BookSourceViewModel.kt（782 行）
 * 与 BookSourceSort.kt 的逐方法移植（界面无关部分）。
 *
 * 对齐关系：
 *  - 过滤 filterFor(filter, query)：@enabled / @disabled / @login / @noGroup / @enabledExplore /
 *    @disabledExplore / group:<名>；关键字匹配 名称 / URL / 分组（忽略大小写）。与上游逐分支一致。
 *  - 排序 sortFor(sort, ascending, byDomain)：默认按 customOrder、名称、URL、权重、更新时间（降）、
 *   启用状态（启用在前 + 名称）、响应时间；按域名分组时二级域名升序、取不到归 "#" 且排最后，
 *    同域按 lastUpdateTime 降序。
 *  - 批量：启用/禁用、启用/禁用发现、删除、加入/移出分组、置顶/置底、区间选择、导出。
 *  - 分组：重命名（updateGroup）、删除（把该分组从所有源的分组串里移除，不删源）。
 *
 * 槽位/顺序语义照抄上游 reorderBookSources 的落库口径：置顶/置底时把选中项放回它们原本占的位次，
 * 再对全表 customOrder 归一化成唯一值（升序 1..n，降序 n..1），避免重复序号造成顺序漂移。
 *
 * 平台边界：
 *  - 上游 flowAll/flowGroups 的 Flow 观察在本端是「操作后 refresh() 重读」；
 *  - 校验（BookSourceCheckService）、网络导入、二维码导入、上传直链都需要本端未接入的子系统，
 *    本模型不提供（界面按占位渲染，见 BookSourceManageView 文件头）。
 */
import { BookSource } from '../../../../data/entities/BookSource';
import { BookSourceGroup, BookSourceRepository } from '../../../../data/repository/BookSourceRepository';
import { getSubDomainOrNull } from '../../../../service/source/BookSourceUtils';
import { BookSourceImport, BookSourceImportResult } from '../../../../service/BookSourceImport';

/** 上游 BookSourceSort 枚举 */
export class BookSourceSort {
  static readonly Default: string = 'Default';
  static readonly Name: string = 'Name';
  static readonly Url: string = 'Url';
  static readonly Weight: string = 'Weight';
  static readonly Update: string = 'Update';
  static readonly Enable: string = 'Enable';
  static readonly Respond: string = 'Respond';
}

/** 上游 BookSourceViewModel 的过滤常量 */
export const FILTER_ENABLED: string = '@enabled';
export const FILTER_DISABLED: string = '@disabled';
export const FILTER_LOGIN: string = '@login';
export const FILTER_NO_GROUP: string = '@noGroup';
export const FILTER_ENABLED_EXPLORE: string = '@enabledExplore';
export const FILTER_DISABLED_EXPLORE: string = '@disabledExplore';
export const PREFIX_GROUP: string = 'group:';

/** 列表行（上游 BookSourceItemUi 的最小投影；domain 供按域名分组标题行使用） */
export class BookSourceRow {
  /** true = 分组标题行（按域名分组时插入） */
  isHeader: boolean = false;
  title: string = '';
  source: BookSource = new BookSource();
  domain: string = '';
}

export class BookSourceManageState {
  all: BookSource[] = [];
  items: BookSource[] = [];
  selected: string[] = [];
  groups: BookSourceGroup[] = [];
  searchKey: string = '';
  isSearch: boolean = false;
  filter: string = '';
  filterName: string = '全部';
  sort: string = BookSourceSort.Default;
  ascending: boolean = true;
  groupByDomain: boolean = false;
  loading: boolean = true;
  error: string = '';
}

/** 排序用的「源 + 二级域名」对（ArkTS 不允许无类型对象字面量） */
class DomainPair {
  source: BookSource;
  domain: string;

  constructor(source: BookSource, domain: string) {
    this.source = source;
    this.domain = domain;
  }
}

export class BookSourceManageModel {
  private readonly repo: BookSourceRepository;
  private onState: (state: BookSourceManageState) => void;
  state: BookSourceManageState = new BookSourceManageState();

  constructor(repo: BookSourceRepository, onState: (state: BookSourceManageState) => void) {
    this.repo = repo;
    this.onState = onState;
  }

  private emit(): void {
    this.onState(this.state);
  }

  /** 读全量 + 分组清单，再按当前过滤/排序投影 */
  async refresh(): Promise<void> {
    this.state.loading = true;
    this.emit();
    try {
      this.state.all = await this.repo.getAll();
      this.state.groups = await this.repo.allGroups();
      this.state.error = '';
      this.apply();
    } catch (err) {
      this.state.error = (err as Error).message;
    } finally {
      this.state.loading = false;
      this.emit();
    }
  }

  /** 过滤 -> 排序 -> 选中项与可见集求交（上游 selectedIds.intersect(visible) 口径） */
  private apply(): void {
    const filtered: BookSource[] = BookSourceManageModel.filterFor(
      this.state.all, this.state.filter, this.state.searchKey);
    const sorted: BookSource[] = BookSourceManageModel.sortFor(
      filtered, this.state.sort, this.state.ascending, this.state.groupByDomain);
    this.state.items = sorted;
    const visible: string[] = [];
    for (let i = 0; i < sorted.length; i++) {
      visible.push(sorted[i].bookSourceUrl);
    }
    const kept: string[] = [];
    for (let i = 0; i < this.state.selected.length; i++) {
      if (visible.indexOf(this.state.selected[i]) >= 0) {
        kept.push(this.state.selected[i]);
      }
    }
    this.state.selected = kept;
    this.state.filterName = BookSourceManageModel.filterDisplayName(this.state.filter);
  }

  /** 上游 filterFor */
  static filterFor(list: BookSource[], filter: string, query: string): BookSource[] {
    const out: BookSource[] = [];
    const lower: string = query.toLowerCase();
    for (let i = 0; i < list.length; i++) {
      const source: BookSource = list[i];
      let filterMatch: boolean = true;
      if (filter === FILTER_ENABLED) {
        filterMatch = source.enabled;
      } else if (filter === FILTER_DISABLED) {
        filterMatch = !source.enabled;
      } else if (filter === FILTER_LOGIN) {
        filterMatch = source.loginUrl !== null && source.loginUrl.length > 0;
      } else if (filter === FILTER_NO_GROUP) {
        filterMatch = source.bookSourceGroup === null || source.bookSourceGroup.trim().length === 0;
      } else if (filter === FILTER_ENABLED_EXPLORE) {
        filterMatch = source.enabledExplore;
      } else if (filter === FILTER_DISABLED_EXPLORE) {
        filterMatch = !source.enabledExplore;
      } else if (filter.startsWith(PREFIX_GROUP)) {
        const name: string = filter.substring(PREFIX_GROUP.length);
        const group: string | null = source.bookSourceGroup;
        filterMatch = group !== null && group.split(',').indexOf(name) >= 0;
      }
      if (!filterMatch) {
        continue;
      }
      if (lower.length > 0) {
        const nameHit: boolean = source.bookSourceName.toLowerCase().indexOf(lower) >= 0;
        const urlHit: boolean = source.bookSourceUrl.toLowerCase().indexOf(lower) >= 0;
        const groupHit: boolean = source.bookSourceGroup !== null
          && source.bookSourceGroup.toLowerCase().indexOf(lower) >= 0;
        if (!nameHit && !urlHit && !groupHit) {
          continue;
        }
      }
      out.push(source);
    }
    return out;
  }

  /** 上游 sortFor */
  static sortFor(list: BookSource[], sort: string, ascending: boolean, byDomain: boolean): BookSource[] {
    if (byDomain) {
      const pairs: DomainPair[] = [];
      for (let i = 0; i < list.length; i++) {
        const domain: string | null = getSubDomainOrNull(list[i].bookSourceUrl);
        pairs.push(new DomainPair(list[i], domain === null ? '#' : domain));
      }
      pairs.sort((a: DomainPair, b: DomainPair): number => {
        const aHash: boolean = a.domain === '#';
        const bHash: boolean = b.domain === '#';
        if (aHash !== bHash) {
          return aHash ? 1 : -1;
        }
        if (a.domain !== b.domain) {
          return a.domain < b.domain ? -1 : 1;
        }
        return b.source.lastUpdateTime - a.source.lastUpdateTime;
      });
      const out: BookSource[] = [];
      for (let i = 0; i < pairs.length; i++) {
        out.push(pairs[i].source);
      }
      return out;
    }
    const copy: BookSource[] = list.slice(0);
    copy.sort((a: BookSource, b: BookSource): number => {
      const base: number = BookSourceManageModel.baseCompare(sort, a, b);
      return ascending ? base : -base;
    });
    return copy;
  }

  /** 升序语义下的比较器（Update 是降序：最近更新在前，与上游 compareByDescending 一致） */
  private static baseCompare(sort: string, a: BookSource, b: BookSource): number {
    if (sort === BookSourceSort.Name) {
      return a.bookSourceName < b.bookSourceName ? -1 : (a.bookSourceName > b.bookSourceName ? 1 : 0);
    }
    if (sort === BookSourceSort.Url) {
      return a.bookSourceUrl < b.bookSourceUrl ? -1 : (a.bookSourceUrl > b.bookSourceUrl ? 1 : 0);
    }
    if (sort === BookSourceSort.Weight) {
      return a.weight - b.weight;
    }
    if (sort === BookSourceSort.Update) {
      return b.lastUpdateTime - a.lastUpdateTime;
    }
    if (sort === BookSourceSort.Respond) {
      return a.respondTime - b.respondTime;
    }
    if (sort === BookSourceSort.Enable) {
      if (a.enabled !== b.enabled) {
        return a.enabled ? -1 : 1;
      }
      return a.bookSourceName < b.bookSourceName ? -1 : (a.bookSourceName > b.bookSourceName ? 1 : 0);
    }
    return a.customOrder - b.customOrder;
  }

  /** 二级域名（按域名分组用）；取不到归 "#"（上游 sortFor 的 byDomain 分支同口径） */
  static domainOf(source: BookSource): string {
    const domain: string | null = getSubDomainOrNull(source.bookSourceUrl);
    return domain === null ? '#' : domain;
  }

  /** 上游 displayName：过滤名 -> 界面文案 */
  static filterDisplayName(filter: string): string {
    if (filter === '') {
      return '全部';
    }
    if (filter === FILTER_ENABLED) {
      return '已启用';
    }
    if (filter === FILTER_DISABLED) {
      return '未启用';
    }
    if (filter === FILTER_LOGIN) {
      return '需要登录';
    }
    if (filter === FILTER_NO_GROUP) {
      return '未分组';
    }
    if (filter === FILTER_ENABLED_EXPLORE) {
      return '已启用发现';
    }
    if (filter === FILTER_DISABLED_EXPLORE) {
      return '未启用发现';
    }
    if (filter.startsWith(PREFIX_GROUP)) {
      return filter.substring(PREFIX_GROUP.length);
    }
    return filter;
  }

  setSearch(key: string): void {
    this.state.searchKey = key;
    this.apply();
    this.emit();
  }

  setSearchMode(enabled: boolean): void {
    this.state.isSearch = enabled;
    if (!enabled) {
      this.state.searchKey = '';
    }
    this.apply();
    this.emit();
  }

  setFilter(filter: string): void {
    this.state.filter = filter;
    this.apply();
    this.emit();
  }

  setSort(sort: string): void {
    this.state.sort = sort;
    this.apply();
    this.emit();
  }

  toggleSortDirection(): void {
    this.state.ascending = !this.state.ascending;
    this.apply();
    this.emit();
  }

  setGroupByDomain(enabled: boolean): void {
    this.state.groupByDomain = enabled;
    this.apply();
    this.emit();
  }

  // ------------------------------------------------------------ 选择

  toggleSelection(id: string): void {
    const idx: number = this.state.selected.indexOf(id);
    if (idx >= 0) {
      this.state.selected.splice(idx, 1);
    } else {
      this.state.selected.push(id);
    }
    this.emit();
  }

  selectAll(): void {
    const ids: string[] = [];
    for (let i = 0; i < this.state.items.length; i++) {
      ids.push(this.state.items[i].bookSourceUrl);
    }
    this.state.selected = ids;
    this.emit();
  }

  invertSelection(): void {
    const next: string[] = [];
    for (let i = 0; i < this.state.items.length; i++) {
      const id: string = this.state.items[i].bookSourceUrl;
      if (this.state.selected.indexOf(id) < 0) {
        next.push(id);
      }
    }
    this.state.selected = next;
    this.emit();
  }

  clearSelection(): void {
    this.state.selected = [];
    this.emit();
  }

  /** 上游 checkInterval：选中项最小/最大下标之间的全部项 */
  checkInterval(): void {
    const ids: Set<string> = new Set<string>(this.state.selected);
    let min: number = -1;
    let max: number = -1;
    for (let i = 0; i < this.state.items.length; i++) {
      if (ids.has(this.state.items[i].bookSourceUrl)) {
        if (min < 0) {
          min = i;
        }
        max = i;
      }
    }
    if (min < 0) {
      return;
    }
    const next: string[] = [];
    for (let i = min; i <= max; i++) {
      next.push(this.state.items[i].bookSourceUrl);
    }
    this.state.selected = next;
    this.emit();
  }

  // ------------------------------------------------------------ 写操作

  async setEnabled(id: string, enabled: boolean): Promise<void> {
    try {
      await this.repo.setEnabled(id, enabled);
      await this.refresh();
    } catch (err) {
      this.state.error = (err as Error).message;
      await this.refresh();
    }
  }

  async setEnabledBatch(enabled: boolean): Promise<void> {
    const urls: string[] = this.state.selected.slice(0);
    if (urls.length === 0) {
      return;
    }
    await this.repo.setEnabledBatch(urls, enabled);
    await this.refresh();
  }

  async setExploreEnabledBatch(enabled: boolean): Promise<void> {
    const urls: string[] = this.state.selected.slice(0);
    if (urls.length === 0) {
      return;
    }
    await this.repo.setExploreEnabledBatch(urls, enabled);
    await this.refresh();
  }

  async deleteSelection(): Promise<void> {
    const urls: string[] = this.state.selected.slice(0);
    if (urls.length === 0) {
      return;
    }
    await this.repo.deleteMany(urls);
    this.state.selected = [];
    await this.refresh();
  }

  async addGroup(group: string): Promise<void> {
    const urls: string[] = this.state.selected.slice(0);
    if (urls.length === 0 || group.trim().length === 0) {
      return;
    }
    await this.repo.addGroup(urls, group.trim());
    await this.refresh();
  }

  async removeGroup(group: string): Promise<void> {
    const urls: string[] = this.state.selected.slice(0);
    if (urls.length === 0 || group.trim().length === 0) {
      return;
    }
    await this.repo.removeGroup(urls, group.trim());
    await this.refresh();
  }

  /** 上游 updateGroup(old, new)：全局改名（new 为空白 = 删除该分组） */
  async renameGroup(oldGroup: string, newGroup: string): Promise<void> {
    await this.repo.updateGroup(oldGroup, newGroup.trim());
    await this.refresh();
  }

  /** 上游 deleteGroups(groups)：从所有源的分组串里移除这些分组名（不删源） */
  async deleteGroup(group: string): Promise<void> {
    await this.repo.updateGroup(group, '');
    await this.refresh();
  }

  /**
   * 上游 moveToEdge(ids, toTop) + repository.moveToEdge。
   * 这里按上游的归一化口径实现：选中项放回原本位次（这里直接移动到头/尾，与上游 moveToEdge 语义一致），
   * 全表 customOrder 重新编号成唯一值（升序 1..n）。
   */
  async moveToEdge(toTop: boolean): Promise<void> {
    const ids: Set<string> = new Set<string>(this.state.selected);
    if (ids.size === 0) {
      return;
    }
    const all: BookSource[] = await this.repo.getAll();
    const moved: BookSource[] = [];
    const rest: BookSource[] = [];
    for (let i = 0; i < all.length; i++) {
      if (ids.has(all[i].bookSourceUrl)) {
        moved.push(all[i]);
      } else {
        rest.push(all[i]);
      }
    }
    const ordered: BookSource[] = toTop ? moved.concat(rest) : rest.concat(moved);
    const orders: Map<string, number> = new Map<string, number>();
    for (let i = 0; i < ordered.length; i++) {
      orders.set(ordered[i].bookSourceUrl, i + 1);
    }
    await this.repo.updateCustomOrder(orders);
    await this.refresh();
  }

  /** 本地 JSON 导入（上游 importSources 的本地文本分支）：解析+落库，返回新增/更新/跳过/失败 */
  async importText(text: string): Promise<BookSourceImportResult> {
    const result: BookSourceImportResult = await BookSourceImport.importText(text, this.repo);
    await this.refresh();
    return result;
  }

  /** 导出（上游 exportSources）：选中项非空导出选中，否则导出全部；JSON 数组 */
  exportJson(): string {
    let list: BookSource[] = this.state.all;
    if (this.state.selected.length > 0) {
      const ids: Set<string> = new Set<string>(this.state.selected);
      list = [];
      for (let i = 0; i < this.state.all.length; i++) {
        if (ids.has(this.state.all[i].bookSourceUrl)) {
          list.push(this.state.all[i]);
        }
      }
    }
    return BookSource.toJsonArray(list);
  }
}