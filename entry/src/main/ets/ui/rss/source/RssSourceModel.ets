/**
 * RSS 源管理页取数逻辑 —— 上游 ui/rss/source/manage/RssSourceViewModel.kt（422 行）的核心方法对应。
 *
 * 范围：列表 / 关键字 / 分组与内置过滤（全部、已启用、未启用、需要登录、未分组、group:xxx）、
 * 启用开关、删除、保存（新增或更新）、JSON 导入/导出。上游的多选批量操作、拖拽排序、
 * 上传到 Web 服务、导入预览（逐条勾选）依赖 BaseRuleViewModel/UploadRepository，本端还没有对应宿主，
 * 明确不实现（页面也没有入口），不是静默缺失。
 *
 * 过滤/搜索/排序口径照抄上游 filterData()：
 *  - 分组过滤按 sourceGroup 是否包含（逗号分隔的成员）判定；「未分组」= 空或包含「未分组」；
 *  - 关键字匹配 name/url/group/comment（忽略大小写）；
 *  - 结果按 customOrder 升序。
 */
import { RssSource } from '../../../data/entities/RssSource';
import { RssSourceDao } from '../../../data/dao/RssSourceDao';
import { parseImportSources, rssSourcesToJson } from './RssSourceImport';

/** 上游 RssSourceViewModel.FILTER_* 常量 */
export const RSS_FILTER_ENABLED: string = '@enabled';
export const RSS_FILTER_DISABLED: string = '@disabled';
export const RSS_FILTER_LOGIN: string = '@login';
export const RSS_FILTER_NO_GROUP: string = '@noGroup';
export const RSS_PREFIX_GROUP: string = 'group:';

/** 上游 RssSourceUiState 的页面投影：列表 + 当前过滤 + 分组清单 */
export class RssSourceUiState {
  items: RssSource[] = [];
  allItems: RssSource[] = [];
  searchKey: string = '';
  filter: string = '';
  groups: string[] = [];
  loading: boolean = false;
  errorMessage: string | null = null;
}

/** 导入结果（上游 BaseImportUiState 的计数摘要） */
export class RssImportResult {
  inserted: number = 0;
  updated: number = 0;
  failed: number = 0;
}

export class RssSourceModel {
  private readonly dao: RssSourceDao;
  private onState: (state: RssSourceUiState) => void;
  state: RssSourceUiState = new RssSourceUiState();

  constructor(dao: RssSourceDao, onState: (state: RssSourceUiState) => void) {
    this.dao = dao;
    this.onState = onState;
  }

  private emit(): void {
    this.onState(this.state);
  }

  /** 首次/刷新：读全量 + 分组清单，再按当前过滤投影 */
  async refresh(): Promise<void> {
    this.state.loading = true;
    this.emit();
    try {
      this.state.allItems = await this.dao.flowAll();
      this.state.groups = await this.dao.flowGroupsUnProcessed();
      this.state.errorMessage = null;
      this.apply();
    } catch (err) {
      this.state.errorMessage = (err as Error).message;
    } finally {
      this.state.loading = false;
      this.emit();
    }
  }

  setFilter(filter: string): void {
    this.state.filter = filter;
    this.apply();
    this.emit();
  }

  setSearch(key: string): void {
    this.state.searchKey = key;
    this.apply();
    this.emit();
  }

  /** 上游 filterData(data, searchKey, groupFilter) 的逐条等价实现 */
  private apply(): void {
    let filtered: RssSource[] = this.state.allItems;
    const groupFilter: string = this.state.filter;
    if (groupFilter.length > 0) {
      const kept: RssSource[] = [];
      for (let i = 0; i < filtered.length; i++) {
        const source: RssSource = filtered[i];
        if (groupFilter === RSS_FILTER_ENABLED) {
          if (source.enabled) kept.push(source);
        } else if (groupFilter === RSS_FILTER_DISABLED) {
          if (!source.enabled) kept.push(source);
        } else if (groupFilter === RSS_FILTER_LOGIN) {
          if (source.loginUrl !== null && source.loginUrl.length > 0) kept.push(source);
        } else if (groupFilter === RSS_FILTER_NO_GROUP) {
          const group: string | null = source.sourceGroup;
          if (group === null || group.length === 0 || group.indexOf('未分组') >= 0) kept.push(source);
        } else if (groupFilter.startsWith(RSS_PREFIX_GROUP)) {
          const name: string = groupFilter.substring(RSS_PREFIX_GROUP.length);
          const group: string | null = source.sourceGroup;
          if (group !== null && group.split(',').indexOf(name) >= 0) kept.push(source);
        } else {
          kept.push(source);
        }
      }
      filtered = kept;
    }
    const key: string = this.state.searchKey;
    if (key.length > 0) {
      const lower: string = key.toLowerCase();
      const kept: RssSource[] = [];
      for (let i = 0; i < filtered.length; i++) {
        const source: RssSource = filtered[i];
        if (source.sourceName.toLowerCase().indexOf(lower) >= 0
          || source.sourceUrl.toLowerCase().indexOf(lower) >= 0
          || (source.sourceGroup !== null && source.sourceGroup.toLowerCase().indexOf(lower) >= 0)
          || (source.sourceComment !== null && source.sourceComment.toLowerCase().indexOf(lower) >= 0)) {
          kept.push(source);
        }
      }
      filtered = kept;
    }
    filtered.sort((a: RssSource, b: RssSource): number => a.customOrder - b.customOrder);
    this.state.items = filtered;
  }

  /** 启用/停用（上游 RssRepository.setEnabled → dao.enable） */
  async toggleEnabled(source: RssSource, enabled: boolean): Promise<void> {
    try {
      await this.dao.enable(source.sourceUrl, enabled);
      source.enabled = enabled;
      this.apply();
      this.emit();
    } catch (err) {
      this.state.errorMessage = (err as Error).message;
      this.emit();
    }
  }

  /** 删除（上游 repository.deleteSources → deleteByUrl） */
  async delete(source: RssSource): Promise<void> {
    try {
      await this.dao.deleteByUrl(source.sourceUrl);
      await this.refresh();
    } catch (err) {
      this.state.errorMessage = (err as Error).message;
      this.emit();
    }
  }

  /** 保存：主键已存在则 update，否则 insert（上游 findOldRule + updateSources） */
  async save(source: RssSource): Promise<boolean> {
    try {
      const old: RssSource | null = await this.dao.getByKey(source.sourceUrl);
      if (old === null) {
        await this.dao.insert(source);
      } else {
        await this.dao.update(source);
      }
      await this.refresh();
      return true;
    } catch (err) {
      this.state.errorMessage = (err as Error).message;
      this.emit();
      return false;
    }
  }

  /** 导入 JSON：逐条 upsert；坏行计入 failed，不中断整批 */
  async importFromText(text: string): Promise<RssImportResult> {
    const result = new RssImportResult();
    let parsed: RssSource[] = [];
    try {
      parsed = parseImportSources(text);
    } catch (err) {
      this.state.errorMessage = (err as Error).message;
      this.emit();
      throw err as Error;
    }
    for (let i = 0; i < parsed.length; i++) {
      const source: RssSource = parsed[i];
      if (source.sourceUrl.length === 0) {
        result.failed += 1;
        continue;
      }
      try {
        const old: RssSource | null = await this.dao.getByKey(source.sourceUrl);
        if (old === null) {
          await this.dao.insert(source);
          result.inserted += 1;
        } else {
          await this.dao.update(source);
          result.updated += 1;
        }
      } catch (err) {
        result.failed += 1;
      }
    }
    await this.refresh();
    return result;
  }

  /** 导出当前全部源（上游 generateJson = GSON.toJson(entities)） */
  exportJson(): string {
    return rssSourcesToJson(this.state.allItems);
  }
}
