/**
 * 设置搜索的索引模型 + 匹配算法。
 * Kotlin 源: feature/settings/search/SettingsSearchContract.kt（SettingsSearchEntry / UiState）、
 *            SettingsSearchViewModel.kt 里的 searchSettings()（匹配与打分）、
 *            SettingsSearchCatalog.kt（SettingsSearchPage / SettingsSearchItem 的对应物）。
 *
 * 与上游的一处结构差异（Lead 定的）：上游 SettingsSearchCatalog 是**手写的** 194 条 item 表，
 * 各屏自己再写一遍 SearchableSetting(id)，两边靠 id 对齐、容易漂移。鸿蒙端把清单放到每屏文件里
 * （`XXX_SETTING_SPECS`），搜索页从这里聚合；只有尚未移植的页才保留一份从上游 catalog 抄来的
 * PENDING_BUCKETS（该页移植时随代码一起搬走）。新增设置项 → 只改该屏文件里的 spec 数组。
 */

/** 一个可搜索的设置项。id 与上游 SearchableSetting("...") / ReadSetting.id 逐字一致 */
export class SettingSpec {
  id: string = '';
  /** 标题的兜底文本（titleRes 为空时用；两者都没有就搜不到） */
  title: string = '';
  /** 上游 titleRes：有资源就用资源，靠系统解析（不用自管缓存） */
  titleRes: Resource | null = null;
  /** 所属分组标题（上游 groupTitleRes 的简体文案），空串表示该组无标题 */
  group: string = '';
  /** 上游 groupTitleRes */
  groupRes: Resource | null = null;
  /** 条目说明（上游 descriptionRes 的简体文案） */
  description: string = '';
  /** 额外可搜词（上游 keywordsRes / 页面级关键词） */
  keywords: string = '';

  constructor(id: string, title: string, group: string, description: string, keywords: string = '',
    titleRes: Resource | null = null, groupRes: Resource | null = null) {
    this.id = id;
    this.title = title;
    this.group = group;
    this.description = description;
    this.keywords = keywords;
    this.titleRes = titleRes;
    this.groupRes = groupRes;
  }

  /**
   * 解析成文本（搜索匹配与结果展示都吃这个）。
   * 资源走调用方的 UIContext，不在这里缓存——资源解析交给系统，避免语言切换失效。
   * 只有「确实需要匹配字符串」时才解析，其余展示路径直接用 ResourceStr。
   */
  resolvedTitle(ui: UIContext): string {
    if (this.titleRes !== null) {
      return resolveSettingResource(ui, this.titleRes);
    }
    return this.title;
  }

  resolvedGroup(ui: UIContext): string {
    if (this.groupRes !== null) {
      return resolveSettingResource(ui, this.groupRes);
    }
    return this.group;
  }
}

/** 把 Resource 解析成文本；取不到返回空串（不抛） */
export function resolveSettingResource(ui: UIContext, resource: Resource): string {
  try {
    const context: Context | undefined = ui.getHostContext();
    if (context === undefined || context === null) {
      return '';
    }
    return context.resourceManager.getStringSync(resource.id);
  } catch (err) {
    return '';
  }
}

/** 一个设置页（搜索结果的 path 前缀 + 跳转目标 + 是否已移植） */
export class SettingPageInfo {
  /** 目标路由：已移植页用 ConfigRoutes.*，未移植页统一 ConfigRoutes.PENDING */
  route: string = '';
  title: string = '';
  /** 上游实现文件，未移植页在占位页里展示 */
  upstreamFile: string = '';
  implemented: boolean = false;

  constructor(route: string, title: string, upstreamFile: string, implemented: boolean) {
    this.route = route;
    this.title = title;
    this.upstreamFile = upstreamFile;
    this.implemented = implemented;
  }
}

/** 一页的项清单（未移植页整页一个 bucket；已移植页也用它拼接） */
export class SettingPageBucket {
  page: SettingPageInfo;
  specs: SettingSpec[];

  constructor(page: SettingPageInfo, specs: SettingSpec[]) {
    this.page = page;
    this.specs = specs;
  }
}

/** 搜索结果条目（上游 SettingsSearchEntry 的对应物） */
export class SettingSearchEntry {
  id: string = '';
  title: string = '';
  /** 上游 path：已移植且分组的项是「页面 › 分组」，否则只显示页面标题 */
  path: string = '';
  description: string = '';
  keywords: string = '';
  route: string = '';

  constructor(id: string, title: string, path: string, description: string, keywords: string, route: string) {
    this.id = id;
    this.title = title;
    this.path = path;
    this.description = description;
    this.keywords = keywords;
    this.route = route;
  }
}

/** 打分中间值（上游 mapNotNull { entry to score }） */
class ScoredEntry {
  entry: SettingSearchEntry;
  score: number;

  constructor(entry: SettingSearchEntry, score: number) {
    this.entry = entry;
    this.score = score;
  }
}

/**
 * 匹配算法：逐字照抄上游 searchSettings()。
 * 查询按空白切成去重 token，**每个 token 都必须命中**（标题 100 / 关键词 60 / 说明 30 / 路径 10），
 * 另加标题整串相等 1000、标题前缀 400 的加分；同分保持目录原顺序（sortedByDescending 是稳定排序）。
 */
export class SettingsSearchMatcher {
  static search(entries: SettingSearchEntry[], query: string): SettingSearchEntry[] {
    const normalized: string = query.trim().toLowerCase();
    if (normalized.length === 0) {
      return [];
    }
    const tokens: string[] = [];
    for (const token of normalized.split(/s+/)) {
      if (token.length > 0 && tokens.indexOf(token) < 0) {
        tokens.push(token);
      }
    }
    const scored: ScoredEntry[] = [];
    for (const entry of entries) {
      const title: string = entry.title.toLowerCase();
      const keywords: string = entry.keywords.toLowerCase();
      const description: string = entry.description.toLowerCase();
      const path: string = entry.path.toLowerCase();
      let score: number = 0;
      if (title === normalized) {
        score = 1000;
      } else if (title.startsWith(normalized)) {
        score = 400;
      }
      let matched: boolean = true;
      for (const token of tokens) {
        if (title.indexOf(token) >= 0) {
          score += 100;
        } else if (keywords.indexOf(token) >= 0) {
          score += 60;
        } else if (description.indexOf(token) >= 0) {
          score += 30;
        } else if (path.indexOf(token) >= 0) {
          score += 10;
        } else {
          matched = false;
          break;
        }
      }
      if (matched) {
        scored.push(new ScoredEntry(entry, score));
      }
    }
    scored.sort((left: ScoredEntry, right: ScoredEntry): number => right.score - left.score);
    const result: SettingSearchEntry[] = [];
    for (const item of scored) {
      result.push(item.entry);
    }
    return result;
  }
}
