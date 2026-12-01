/**
 * HomepageModels —— 上游 domain/model/HomepageModels.kt（75 行，5 个类型）逐项复刻。
 *
 * 形态差异（本仓既有做法）：
 *  - data class -> 带只读字段与默认值构造参数的类；Long -> number；String? -> string | null；
 *  - 上游 val displayTitle / val globalId（计算属性）-> 同名 getter；
 *  - enum class HomepageModuleType(val key: String, val title: String) 带 companion fromKey()：
 *    ArkTS enum 装不下两个 payload，改用「类 + 静态实例」（同 model/MatchMode.ets 的口径），
 *    HomepageModuleType.Banner 等常量保留，fromKey 变成静态方法。
 */
export class ModuleItem {
  readonly id: string;
  readonly sourceUrl: string;
  readonly moduleKey: string;
  readonly type: string;
  readonly title: string;
  readonly customTitle: string | null;
  readonly customSetTitle: string | null;
  readonly args: string | null;
  readonly layoutConfig: string | null;
  readonly url: string | null;
  readonly isEnabled: boolean;
  readonly customSetId: string | null;
  readonly isUserCreated: boolean;
  readonly sortOrder: number;
  readonly sourceJsonHash: string | null;
  readonly syncedAt: number;

  constructor(id: string = '', sourceUrl: string = '', moduleKey: string = '', type: string = '',
    title: string = '', customTitle: string | null = null, customSetTitle: string | null = null,
    args: string | null = null, layoutConfig: string | null = null, url: string | null = null,
    isEnabled: boolean = true, customSetId: string | null = null, isUserCreated: boolean = false,
    sortOrder: number = 0, sourceJsonHash: string | null = null, syncedAt: number = 0) {
    this.id = id;
    this.sourceUrl = sourceUrl;
    this.moduleKey = moduleKey;
    this.type = type;
    this.title = title;
    this.customTitle = customTitle;
    this.customSetTitle = customSetTitle;
    this.args = args;
    this.layoutConfig = layoutConfig;
    this.url = url;
    this.isEnabled = isEnabled;
    this.customSetId = customSetId;
    this.isUserCreated = isUserCreated;
    this.sortOrder = sortOrder;
    this.sourceJsonHash = sourceJsonHash;
    this.syncedAt = syncedAt;
  }

  /** 上游 val displayTitle: String get() = customTitle ?: title */
  get displayTitle(): string {
    return this.customTitle === null ? this.title : this.customTitle;
  }
}

export class CustomSetItem {
  readonly id: string;
  readonly name: string;
  readonly sortOrder: number;

  constructor(id: string = '', name: string = '', sortOrder: number = 0) {
    this.id = id;
    this.name = name;
    this.sortOrder = sortOrder;
  }
}

/** 模块定义（来自书源 JSON 解析或用户手动添加） */
export class ModuleDef {
  readonly key: string;
  readonly type: string;
  readonly title: string;
  readonly args: string | null;
  readonly layoutConfig: string | null;
  readonly url: string | null;
  readonly sourceUrl: string;

  constructor(key: string = '', type: string = '', title: string = '', args: string | null = null,
    layoutConfig: string | null = null, url: string | null = null, sourceUrl: string = '') {
    this.key = key;
    this.type = type;
    this.title = title;
    this.args = args;
    this.layoutConfig = layoutConfig;
    this.url = url;
    this.sourceUrl = sourceUrl;
  }

  /** 上游 val globalId: String get() = globalIdOf(sourceUrl, key) */
  get globalId(): string {
    return ModuleDef.globalIdOf(this.sourceUrl, this.key, null);
  }

  /** 上游 companion object { fun globalIdOf(sourceUrl, key, setId: String? = null): String } */
  static globalIdOf(sourceUrl: string, key: string, setId: string | null): string {
    const targetSetId: string = setId === null ? 'src_' + sourceUrl : setId;
    return targetSetId + '::' + sourceUrl + '::' + key;
  }
}

/** 首页模块类型枚举：上游 enum class HomepageModuleType(val key: String, val title: String) */
export class HomepageModuleType {
  readonly key: string;
  readonly title: string;

  private constructor(key: string, title: string) {
    this.key = key;
    this.title = title;
  }

  static readonly Banner: HomepageModuleType = new HomepageModuleType('banner', '横滑轮播');
  static readonly Ranking: HomepageModuleType = new HomepageModuleType('ranking', '排行榜');
  static readonly GridRanking: HomepageModuleType = new HomepageModuleType('gridRanking', '网格排行榜');
  static readonly Grid: HomepageModuleType = new HomepageModuleType('grid', '网格');
  static readonly Card: HomepageModuleType = new HomepageModuleType('card', '推荐卡片');
  static readonly InfiniteGrid: HomepageModuleType = new HomepageModuleType('infiniteGrid', '无限网格');
  static readonly ButtonGroup: HomepageModuleType = new HomepageModuleType('buttonGroup', '按钮组');
  static readonly Waterfall: HomepageModuleType = new HomepageModuleType('waterfall', '错位瀑布流');
  static readonly Unknown: HomepageModuleType = new HomepageModuleType('', '未知');

  /** 上游 entries（按声明顺序） */
  static entries(): HomepageModuleType[] {
    return [HomepageModuleType.Banner, HomepageModuleType.Ranking, HomepageModuleType.GridRanking,
      HomepageModuleType.Grid, HomepageModuleType.Card, HomepageModuleType.InfiniteGrid,
      HomepageModuleType.ButtonGroup, HomepageModuleType.Waterfall, HomepageModuleType.Unknown];
  }

  /** 上游 companion object { fun fromKey(key: String?): HomepageModuleType = entries.find { it.key == key } ?: Unknown } */
  static fromKey(key: string | null): HomepageModuleType {
    const all: HomepageModuleType[] = HomepageModuleType.entries();
    for (let i = 0; i < all.length; i++) {
      if (key !== null && all[i].key === key) {
        return all[i];
      }
    }
    return HomepageModuleType.Unknown;
  }
}
