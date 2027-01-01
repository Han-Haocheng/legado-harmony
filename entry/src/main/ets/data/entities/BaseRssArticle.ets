/**
 * BaseRssArticle —— 上游 data/entities/BaseRssArticle.kt（28 行）的逐行复刻。
 *
 * 平台边界：上游是 interface BaseRssArticle : RuleDataInterface，靠 Kotlin 接口默认实现把
 * putVariable/getBigVariable 挂到两个数据类上；ArkTS 没有接口默认实现、也没有多实现，
 * 因此这里落成「继承 model/analyzeRule/RuleData 的 RuleData 类 + 这三个字段」的基类：
 *  - RuleData 是 AnalyzeRule.setRuleData 接受的类型，RssArticle/RssStar 直接是 RuleData，
 *    复用同一套变量语义，不另造一套；
 *  - variableMap 的懒解析（上游 variableMap by lazy { GSON... }）落在 ensureVariableMap()，
 *    第一次读写变量时解析一次；putVariable 之后按上游口径把 JSON 写回 variable 列。
 */
import { RuleData } from '../../model/analyzeRule/RuleData';
import { RuleBigDataHelp } from '../../help/RuleBigDataHelp';

export class BaseRssArticle extends RuleData {
  origin: string = '';
  link: string = '';
  /** 上游 BaseRssArticle.variable（可空）：变量表的 JSON 字符串，落 rssArticles/rssStars 的 variable 列 */
  variable: string | null = null;
  /** 上游 variableMap 的 lazy 只解析一次；这里用标记位复刻同一时机 */
  private variableMapLoaded: boolean = false;

  /** 上游 variableMap by lazy：把 variable 列的 JSON 解成 Map；解析失败 / 为 null 时退回空表 */
  ensureVariableMap(): void {
    if (this.variableMapLoaded) {
      return;
    }
    this.variableMapLoaded = true;
    const json: string | null = this.variable;
    if (json === null || json.trim().length === 0) {
      return;
    }
    let parsed: Record<string, Object> | null = null;
    try {
      parsed = JSON.parse(json) as Record<string, Object>;
    } catch (err) {
      parsed = null;
    }
    if (parsed === null || parsed === undefined) {
      return;
    }
    const map: Map<string, string> = new Map<string, string>();
    const keys: string[] = Object.keys(parsed);
    for (let i = 0; i < keys.length; i++) {
      const value: Object = parsed[keys[i]];
      if (value !== null && value !== undefined) {
        map.set(keys[i], String(value));
      }
    }
    this.variableMap = map;
  }

  /** 上游 BaseRssArticle.putVariable：super 返回 true 时把 variableMap 重新序列化写回 variable */
  putVariable(key: string, value: string | null): boolean {
    this.ensureVariableMap();
    if (super.putVariable(key, value)) {
      this.variable = BaseRssArticle.toJson(this.variableMap);
    }
    return true;
  }

  /** 上游 BaseRssArticle.putBigVariable → RuleBigDataHelp.putRssVariable */
  putBigVariable(key: string, value: string | null): void {
    RuleBigDataHelp.putRssVariable(this.origin, this.link, key, value);
  }

  /** 上游 BaseRssArticle.getBigVariable → RuleBigDataHelp.getRssVariable */
  getBigVariable(key: string): string | null {
    return RuleBigDataHelp.getRssVariable(this.origin, this.link, key);
  }

  /** 上游 RuleData.getVariable(): String? 的等价物（GSON.toJson(variableMap)，空表返回 null） */
  getVariableJsonString(): string | null {
    this.ensureVariableMap();
    if (this.variableMap.size === 0) {
      return null;
    }
    return BaseRssArticle.toJson(this.variableMap);
  }

  /**
   * variable 列赋值：上游 Gson 反序列化新建对象时 variable 直接由构造参数写入，懒解析自然从零开始；
   * 本端是可变对象，覆盖 variable 必须重置懒标记，否则沿用旧表。
   */
  setVariableJson(json: string | null): void {
    this.variable = json;
    this.variableMapLoaded = false;
  }

  /** GSON.toJson(Map) 的等价：保持插入顺序（Map 迭代顺序即插入顺序） */
  private static toJson(map: Map<string, string>): string {
    const obj: Record<string, string> = {};
    map.forEach((value: string, key: string) => {
      obj[key] = value;
    });
    return JSON.stringify(obj);
  }
}
