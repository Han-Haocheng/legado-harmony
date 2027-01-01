/**
 * 目录页规则（上游 data/entities/rule/TocRule.kt，pin 2e2c63c3）。
 * 字段名 / 顺序 / 默认值逐项对齐；解析与序列化口径见 ./RuleJson.ets。
 */
import { ruleFieldJson, ruleFieldText, ruleJsonElementObject } from './RuleJson';

/** TocRule 的 JSON 形状。 */
export interface TocRuleJson {
  preUpdateJs?: string | null;
  chapterList?: string | null;
  chapterName?: string | null;
  chapterUrl?: string | null;
  formatJs?: string | null;
  isVolume?: string | null;
  isVip?: string | null;
  isPay?: string | null;
  updateTime?: string | null;
  nextTocUrl?: string | null;
}

/** 目录页规则（上游 TocRule） */
export class TocRule {
  preUpdateJs: string | null = null;
  chapterList: string | null = null;
  chapterName: string | null = null;
  chapterUrl: string | null = null;
  formatJs: string | null = null;
  isVolume: string | null = null;
  isVip: string | null = null;
  isPay: string | null = null;
  updateTime: string | null = null;
  nextTocUrl: string | null = null;

  static fromJson(raw: TocRuleJson): TocRule {
    const rule = new TocRule();
    rule.preUpdateJs = ruleFieldText(raw.preUpdateJs);
    rule.chapterList = ruleFieldText(raw.chapterList);
    rule.chapterName = ruleFieldText(raw.chapterName);
    rule.chapterUrl = ruleFieldText(raw.chapterUrl);
    rule.formatJs = ruleFieldText(raw.formatJs);
    rule.isVolume = ruleFieldText(raw.isVolume);
    rule.isVip = ruleFieldText(raw.isVip);
    rule.isPay = ruleFieldText(raw.isPay);
    rule.updateTime = ruleFieldText(raw.updateTime);
    rule.nextTocUrl = ruleFieldText(raw.nextTocUrl);
    return rule;
  }

  /**
   * 规则元素 → 模型；口径同上游 TocRule.kt jsonDeserializer（GSON 注册的 JsonDeserializer）：
   *  JsonObject → 绑定；JsonPrimitive 字符串 → INITIAL_GSON.fromJson(asString, TocRule)（内容再解析成 JSON）；
   *  其余（JsonNull / JsonArray / 数字 / 布尔）→ null。公共分派见 ./RuleJson.ets#ruleJsonElementObject。
   */
  static fromJsonElement(element: Object | null | undefined): TocRule | null {
    const raw: Object | null = ruleJsonElementObject(element);
    if (raw === null) {
      return null;
    }
    return TocRule.fromJson(raw as TocRuleJson);
  }

  /** 规则 JSON 列 / 备份 JSON 文本 → 模型；null、空串、坏 JSON、数组 / 标量都按「没有该规则」处理。 */
  static parse(text: string | null): TocRule | null {
    if (text === null || text.length === 0) {
      return null;
    }
    try {
      return TocRule.fromJsonElement(JSON.parse(text) as Object);
    } catch (err) {
      return null;
    }
  }

  static toJsonObject(rule: TocRule): TocRuleJson {
    const json: TocRuleJson = {
      preUpdateJs: ruleFieldJson(rule.preUpdateJs),
      chapterList: ruleFieldJson(rule.chapterList),
      chapterName: ruleFieldJson(rule.chapterName),
      chapterUrl: ruleFieldJson(rule.chapterUrl),
      formatJs: ruleFieldJson(rule.formatJs),
      isVolume: ruleFieldJson(rule.isVolume),
      isVip: ruleFieldJson(rule.isVip),
      isPay: ruleFieldJson(rule.isPay),
      updateTime: ruleFieldJson(rule.updateTime),
      nextTocUrl: ruleFieldJson(rule.nextTocUrl)
    };
    return json;
  }

  static toJson(rule: TocRule): string {
    return JSON.stringify(TocRule.toJsonObject(rule));
  }
}
