/**
 * 规则导入/导出 ViewModel 基类（逻辑面 1:1）。上游：app/src/main/java/io/legado/app/base/BaseRuleViewModel.kt
 * （315 行），pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd。
 *
 * 对齐口径：类名、状态字段、方法名、事件/导入状态机、文案逐字对齐上游；
 * `BaseRuleEvent.ShowSnackbar` 密封接口 → 同名单类（message/actionLabel/url 三字段）+ showSnackbar 工厂。
 *
 * 平台边界（B 档替身，可证/失效范围见 docs/known-deviations.md「其余逻辑根批 M-5a」）：
 *  - upstream BaseViewModel(application)/viewModelScope/StateFlow/Channel → 去掉 Application 入参，
 *    状态改为字段 + getter，`uiState` 每次读取重算（等价于上游 StateFlow 组合后的当前值），
 *    `events` 走 `drainEvents()` 取队列（等价于上游 Channel.receiveAsFlow 的消费）；
 *  - okHttpClient/decompressed/text → `RuleViewModelPlatform.fetchHttpText(url, uaHeader)`；
 *  - `context.contentResolver.openOutputStream(uri)` → `openUriWriter(uri)`；
 *  - `Uri.readText(context)` → `readTextFromUri(uri)`；
 *  - suspend 方法 → Promise；`_isUploading`/`_importState` 等在 await 前后同步写入。
 *  - Kotlin 同名重载 ArkTS 不支持：`filterData(data, searchKey, groupFilter)` → `filterDataByGroup`；
 *    两步默认委托关系原样保留（groupFilter 空串时回落到 deprecated 的 `filterData(data, key)`）。
 */
import { ListUiState, SelectableItem } from '../ui/widget/components/ListScaffold';
import { UploadRepository } from '../data/repository/UploadRepository';
import { BaseImportUiState, ImportItemWrapper, ImportStatus } from '../ui/widget/components/importComponents/ImportState';
import { isAbsUrl, isUri } from '../utils/StringExtensions';

/** 上游 sealed interface BaseRuleEvent { data class ShowSnackbar(message, actionLabel=null, url=null) } */
export class BaseRuleEvent {
  readonly message: string;
  readonly actionLabel: string | null;
  readonly url: string | null;

  constructor(message: string, actionLabel: string | null = null, url: string | null = null) {
    this.message = message;
    this.actionLabel = actionLabel;
    this.url = url;
  }

  static showSnackbar(message: string, actionLabel: string | null = null,
    url: string | null = null): BaseRuleEvent {
    return new BaseRuleEvent(message, actionLabel, url);
  }
}

/** 上游 `outputStream.bufferedWriter()` 的等价物（write/flush/close；close 关闭底层流） */
export interface RuleBufferedWriter {
  write(text: string): void;
  flush(): void;
  close(): void;
}

/** 上游 `context.contentResolver.openOutputStream(uri)` 的等价物（外层 use 关闭流） */
export interface RuleOutputStream {
  bufferedWriter(): RuleBufferedWriter;
  close(): void;
}

/** 规则 ViewModel 的平台边界（HTTP / Uri 读写），宿主注入；未注入时 fail-closed 抛错 */
export interface RuleViewModelPlatform {
  openUriStream(uri: string): RuleOutputStream | null;
  readTextFromUri(uri: string): Promise<string>;
  /** uaHeader === null 表示不改 UA；'null' 表示上游 header(UA_NAME, "null") 分支 */
  fetchHttpText(url: string, uaHeader: string | null): Promise<string>;
}

/**
 * 上游 `abstract class BaseRuleViewModel<T : SelectableItem<ID>, Entity, ID, S : ListUiState<T>>`。
 * 类型参数顺序调整为 <ID, T, Entity, S>（ArkTS 约束只允许引用先声明的类型参数）；
 * `toUiItem` 上游是 `abstract fun Entity.toUiItem(): T`，ArkTS 无扩展成员函数 → 抽象方法 `toUiItem(entity)`。
 */
export abstract class BaseRuleViewModel<ID, T extends SelectableItem<ID>, Entity, S extends ListUiState<T>> {
  protected _searchKey: string = '';
  protected _groupFilter: string = '';
  protected _selectedIds: Set<ID> = new Set<ID>();
  protected _isSearchMode: boolean = false;
  protected _isUploading: boolean = false;
  protected _localItems: T[] | null = null;
  protected _importState: BaseImportUiState<Entity> = BaseImportUiState.idle<Entity>();
  private eventsQueue: BaseRuleEvent[] = [];
  protected readonly initialState: S;
  private readonly uploadRepository: UploadRepository | null;
  protected readonly platform: RuleViewModelPlatform | null;
  /** 状态变化通知（宿主 +1 计数驱动重渲染；上游 StateFlow 订阅的等价物） */
  onChanged: () => void = (): void => {};

  constructor(initialState: S, uploadRepository: UploadRepository | null = null,
    platform: RuleViewModelPlatform | null = null) {
    this.initialState = initialState;
    this.uploadRepository = uploadRepository;
    this.platform = platform;
  }

  /** 上游 `val importState = _importState.asStateFlow()` */
  get importState(): BaseImportUiState<Entity> {
    return this._importState;
  }

  /** 上游 `abstract val rawDataFlow: Flow<List<Entity>>` → 当前数据快照（数据变化后宿主调 refreshData） */
  abstract rawDataFlow(): Entity[];

  /** 上游 `open val uiState: StateFlow<S>`（组合后的当前值） */
  get uiState(): S {
    return this.composeUiState(this.resolvedItems(), this._selectedIds, this._isSearchMode,
      this._isUploading, this._importState);
  }

  /** 上游 `@Deprecated open fun filterData(data, key)` */
  filterData(data: Entity[], key: string): Entity[] {
    return data;
  }

  /** 上游 `open fun filterData(data, searchKey, groupFilter)`（groupFilter 空串回落到旧重载） */
  filterDataByGroup(data: Entity[], searchKey: string, groupFilter: string): Entity[] {
    return this.filterData(data, groupFilter.length > 0 ? groupFilter : searchKey);
  }

  abstract composeUiState(items: T[], selectedIds: Set<ID>, isSearch: boolean, isUploading: boolean,
    importState: BaseImportUiState<Entity>): S;

  /** 上游 `abstract fun Entity.toUiItem(): T` */
  protected abstract toUiItem(entity: Entity): T;

  /** 上游 `abstract suspend fun generateJson(entities): String` */
  protected abstract generateJson(entities: Entity[]): Promise<string>;

  /** 上游 `abstract fun parseImportRules(text): List<Entity>` */
  protected abstract parseImportRules(text: string): Entity[];

  /** 上游 `abstract fun hasChanged(newRule, oldRule): Boolean` */
  protected abstract hasChanged(newRule: Entity, oldRule: Entity): boolean;

  /** 上游 `abstract suspend fun findOldRule(newRule): Entity?` */
  protected abstract findOldRule(newRule: Entity): Promise<Entity | null>;

  /** 上游 `abstract fun saveImportedRules()` */
  abstract saveImportedRules(): void;

  /** 上游 `abstract fun ruleItemToEntity(item: T): Entity` */
  abstract ruleItemToEntity(item: T): Entity;

  private resolvedItems(): T[] {
    const local: T[] | null = this._localItems;
    if (local !== null && this._searchKey.length === 0 && this._groupFilter.length === 0) {
      return local;
    }
    const filtered: Entity[] = this.filterDataByGroup(this.rawDataFlow(), this._searchKey,
      this._groupFilter);
    const items: T[] = [];
    for (const entity of filtered) {
      items.push(this.toUiItem(entity));
    }
    return items;
  }

  private notifyChanged(): void {
    this.onChanged();
  }

  /** 取走累计事件（上游 `events: Flow<BaseRuleEvent>` 的消费端） */
  drainEvents(): BaseRuleEvent[] {
    const out: BaseRuleEvent[] = this.eventsQueue.slice();
    this.eventsQueue.length = 0;
    return out;
  }

  private enqueueEvent(event: BaseRuleEvent): void {
    this.eventsQueue.push(event);
  }

  moveItemInList(from: number, to: number): void {
    const currentList: T[] = this.uiState.items.slice();
    if (from < 0 || from >= currentList.length || to < 0 || to >= currentList.length) {
      return;
    }
    const moved: T[] = currentList.splice(from, 1);
    currentList.splice(to, 0, moved[0]);
    this._localItems = currentList;
    this.notifyChanged();
  }

  setSearchKey(key: string | null): void {
    this._localItems = null;
    this._searchKey = key === null ? '' : key;
    this.notifyChanged();
  }

  setGroupFilter(filter: string | null): void {
    this._localItems = null;
    this._groupFilter = filter === null ? '' : filter;
    this.notifyChanged();
  }

  setSearchMode(active: boolean): void {
    this._isSearchMode = active;
    if (!active) {
      this.setSearchKey('');
    }
    this.notifyChanged();
  }

  toggleSelection(id: ID): void {
    if (this._selectedIds.has(id)) {
      this._selectedIds.delete(id);
    } else {
      this._selectedIds.add(id);
    }
    this.notifyChanged();
  }

  setSelection(ids: Set<ID>): void {
    const next: Set<ID> = new Set<ID>();
    ids.forEach((id: ID): void => {
      next.add(id);
    });
    this._selectedIds = next;
    this.notifyChanged();
  }

  /** 上游 `fun exportToUri(uri: Uri, rules, selectedIds)`（launch(IO) → Promise） */
  async exportToUri(uri: string, rules: T[], selectedIds: Set<ID>): Promise<void> {
    try {
      const rulesToExport: Entity[] = [];
      for (const rule of rules) {
        if (selectedIds.has(rule.id)) {
          rulesToExport.push(this.ruleItemToEntity(rule));
        }
      }
      if (rulesToExport.length === 0) {
        this.enqueueEvent(BaseRuleEvent.showSnackbar('没有选中的规则可导出'));
        this.notifyChanged();
        return;
      }
      const json: string = await this.generateJson(rulesToExport);
      const stream: RuleOutputStream | null = this.platform === null
        ? null : this.platform.openUriStream(uri);
      if (stream !== null) {
        const writer: RuleBufferedWriter = stream.bufferedWriter();
        writer.write(json);
        writer.flush();
        writer.close();
        stream.close();
      }
      this.enqueueEvent(BaseRuleEvent.showSnackbar('导出成功'));
    } catch (e) {
      this.enqueueEvent(BaseRuleEvent.showSnackbar('导出失败: ' + (e as Error).message));
    }
    this.notifyChanged();
  }

  /** 上游 `fun uploadSelectedRules(selectedIds, rules)` */
  async uploadSelectedRules(selectedIds: Set<ID>, rules: T[]): Promise<void> {
    const repo: UploadRepository | null = this.uploadRepository;
    if (repo === null) {
      return;
    }
    if (selectedIds.size === 0) {
      return;
    }
    this._isUploading = true;
    this.notifyChanged();
    try {
      const rulesToExport: Entity[] = [];
      for (const rule of rules) {
        if (selectedIds.has(rule.id)) {
          rulesToExport.push(this.ruleItemToEntity(rule));
        }
      }
      const json: string = await this.generateJson(rulesToExport);
      const url: string = await repo.upload('export_rules.json', json, 'application/json');
      this.enqueueEvent(BaseRuleEvent.showSnackbar('上传成功: ' + url, '复制链接', url));
    } catch (e) {
      this.enqueueEvent(BaseRuleEvent.showSnackbar('上传失败: ' + (e as Error).message));
    } finally {
      this._isUploading = false;
    }
    this.notifyChanged();
  }

  /** 上游 `fun importSource(text: String)`（_importState Loading → Success / Error） */
  async importSource(text: string): Promise<void> {
    this._importState = BaseImportUiState.loading<Entity>();
    this.notifyChanged();
    try {
      const jsonText: string = await this.resolveSource(text.trim());
      const rules: Entity[] = this.parseImportRules(jsonText);
      const wrappers: ImportItemWrapper<Entity>[] = [];
      for (const newRule of rules) {
        const oldRule: Entity | null = await this.findOldRule(newRule);
        let status: ImportStatus;
        if (oldRule === null) {
          status = ImportStatus.New;
        } else if (this.hasChanged(newRule, oldRule)) {
          status = ImportStatus.Update;
        } else {
          status = ImportStatus.Existing;
        }
        wrappers.push(new ImportItemWrapper<Entity>(newRule, oldRule,
          status !== ImportStatus.Existing, status));
      }
      this._importState = BaseImportUiState.success<Entity>(text, wrappers);
    } catch (e) {
      const err: Error = e as Error;
      const msg: string = err.message ? err.message : 'Unknown Error';
      this._importState = BaseImportUiState.error<Entity>(msg);
    }
    this.notifyChanged();
  }

  /** 上游 `protected suspend fun resolveSource(text): String` */
  protected async resolveSource(text: string): Promise<string> {
    if (isAbsUrl(text)) {
      const platform: RuleViewModelPlatform | null = this.platform;
      if (platform === null) {
        throw new Error('RuleViewModelPlatform 未注入，无法解析 URL 规则源');
      }
      const suffix: string = '#requestWithoutUA';
      if (text.endsWith(suffix)) {
        return await platform.fetchHttpText(text.substring(0, text.length - suffix.length), 'null');
      }
      return await platform.fetchHttpText(text, null);
    }
    if (isUri(text)) {
      const platform: RuleViewModelPlatform | null = this.platform;
      if (platform === null) {
        throw new Error('RuleViewModelPlatform 未注入，无法读取 URI 规则源');
      }
      return await platform.readTextFromUri(text);
    }
    return text;
  }

  cancelImport(): void {
    this._importState = BaseImportUiState.idle<Entity>();
    this.notifyChanged();
  }

  toggleImportSelection(index: number): void {
    const current: BaseImportUiState<Entity> = this._importState;
    if (current.kind !== BaseImportUiState.SUCCESS) {
      return;
    }
    const newItems: ImportItemWrapper<Entity>[] = current.items.slice();
    const item: ImportItemWrapper<Entity> = newItems[index];
    newItems[index] = item.copyWithSelected(!item.isSelected);
    this._importState = current.copyWithItems(newItems, current.version);
    this.notifyChanged();
  }

  toggleImportAll(isSelected: boolean): void {
    const current: BaseImportUiState<Entity> = this._importState;
    if (current.kind !== BaseImportUiState.SUCCESS) {
      return;
    }
    const newItems: ImportItemWrapper<Entity>[] = [];
    for (const item of current.items) {
      newItems.push(item.copyWithSelected(isSelected));
    }
    this._importState = current.copyWithItems(newItems, current.version);
    this.notifyChanged();
  }

  updateImportItem(index: number, data: Entity): void {
    const current: BaseImportUiState<Entity> = this._importState;
    if (current.kind !== BaseImportUiState.SUCCESS) {
      return;
    }
    if (index < 0 || index >= current.items.length) {
      return;
    }
    const newItems: ImportItemWrapper<Entity>[] = current.items.slice();
    newItems[index] = newItems[index].copyWithData(data);
    this._importState = current.copyWithItems(newItems, current.version + 1);
    this.notifyChanged();
  }
}
