/**
 * 书籍详情页规则（上游 data/entities/rule/BookInfoRule.kt，pin 2e2c63c3）。
 * 字段名 / 顺序 / 默认值逐项对齐；解析与序列化口径见 ./RuleJson.ets。
 */
import { ruleFieldJson, ruleFieldText, ruleJsonElementObject } from './RuleJson';

/** BookInfoRule 的 JSON 形状。 */
export interface BookInfoRuleJson {
  init?: string | null;
  name?: string | null;
  author?: string | null;
  intro?: string | null;
  kind?: string | null;
  lastChapter?: string | null;
  updateTime?: string | null;
  coverUrl?: string | null;
  tocUrl?: string | null;
  wordCount?: string | null;
  canReName?: string | null;
  downloadUrls?: string | null;
  relatedBooks?: string | null;
}

/** 书籍详情页规则（上游 BookInfoRule） */
export class BookInfoRule {
  init: string | null = null;
  name: string | null = null;
  author: string | null = null;
  intro: string | null = null;
  kind: string | null = null;
  lastChapter: string | null = null;
  updateTime: string | null = null;
  coverUrl: string | null = null;
  tocUrl: string | null = null;
  wordCount: string | null = null;
  canReName: string | null = null;
  downloadUrls: string | null = null;
  relatedBooks: string | null = null;

  static fromJson(raw: BookInfoRuleJson): BookInfoRule {
    const rule = new BookInfoRule();
    rule.init = ruleFieldText(raw.init);
    rule.name = ruleFieldText(raw.name);
    rule.author = ruleFieldText(raw.author);
    rule.intro = ruleFieldText(raw.intro);
    rule.kind = ruleFieldText(raw.kind);
    rule.lastChapter = ruleFieldText(raw.lastChapter);
    rule.updateTime = ruleFieldText(raw.updateTime);
    rule.coverUrl = ruleFieldText(raw.coverUrl);
    rule.tocUrl = ruleFieldText(raw.tocUrl);
    rule.wordCount = ruleFieldText(raw.wordCount);
    rule.canReName = ruleFieldText(raw.canReName);
    rule.downloadUrls = ruleFieldText(raw.downloadUrls);
    rule.relatedBooks = ruleFieldText(raw.relatedBooks);
    return rule;
  }

  /**
   * 规则元素 → 模型；口径同上游 BookInfoRule.kt jsonDeserializer（GSON 注册的 JsonDeserializer）：
   *  JsonObject → 绑定；JsonPrimitive 字符串 → INITIAL_GSON.fromJson(asString, BookInfoRule)（内容再解析成 JSON）；
   *  其余（JsonNull / JsonArray / 数字 / 布尔）→ null。公共分派见 ./RuleJson.ets#ruleJsonElementObject。
   */
  static fromJsonElement(element: Object | null | undefined): BookInfoRule | null {
    const raw: Object | null = ruleJsonElementObject(element);
    if (raw === null) {
      return null;
    }
    return BookInfoRule.fromJson(raw as BookInfoRuleJson);
  }

  /** 规则 JSON 列 / 备份 JSON 文本 → 模型；null、空串、坏 JSON、数组 / 标量都按「没有该规则」处理。 */
  static parse(text: string | null): BookInfoRule | null {
    if (text === null || text.length === 0) {
      return null;
    }
    try {
      return BookInfoRule.fromJsonElement(JSON.parse(text) as Object);
    } catch (err) {
      return null;
    }
  }

  static toJsonObject(rule: BookInfoRule): BookInfoRuleJson {
    const json: BookInfoRuleJson = {
      init: ruleFieldJson(rule.init),
      name: ruleFieldJson(rule.name),
      author: ruleFieldJson(rule.author),
      intro: ruleFieldJson(rule.intro),
      kind: ruleFieldJson(rule.kind),
      lastChapter: ruleFieldJson(rule.lastChapter),
      updateTime: ruleFieldJson(rule.updateTime),
      coverUrl: ruleFieldJson(rule.coverUrl),
      tocUrl: ruleFieldJson(rule.tocUrl),
      wordCount: ruleFieldJson(rule.wordCount),
      canReName: ruleFieldJson(rule.canReName),
      downloadUrls: ruleFieldJson(rule.downloadUrls),
      relatedBooks: ruleFieldJson(rule.relatedBooks)
    };
    return json;
  }

  static toJson(rule: BookInfoRule): string {
    return JSON.stringify(BookInfoRule.toJsonObject(rule));
  }
}
