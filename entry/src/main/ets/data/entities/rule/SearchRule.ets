/**
 * 搜索结果处理规则（上游 data/entities/rule/SearchRule.kt，pin 2e2c63c3）。
 * 字段名 / 顺序 / 默认值逐项对齐；解析与序列化口径见 ./RuleJson.ets。
 */
import { BookListRule } from './BookListRule';
import { ruleFieldJson, ruleFieldText, ruleJsonElementObject } from './RuleJson';

/** SearchRule 的 JSON 形状。 */
export interface SearchRuleJson {
  checkKeyWord?: string | null;
  bookList?: string | null;
  name?: string | null;
  author?: string | null;
  intro?: string | null;
  kind?: string | null;
  lastChapter?: string | null;
  updateTime?: string | null;
  bookUrl?: string | null;
  coverUrl?: string | null;
  wordCount?: string | null;
}

/** 搜索结果处理规则（上游 SearchRule） */
export class SearchRule implements BookListRule {
  /** 校验关键字 */
  checkKeyWord: string | null = null;
  bookList: string | null = null;
  name: string | null = null;
  author: string | null = null;
  intro: string | null = null;
  kind: string | null = null;
  lastChapter: string | null = null;
  updateTime: string | null = null;
  bookUrl: string | null = null;
  coverUrl: string | null = null;
  wordCount: string | null = null;

  static fromJson(raw: SearchRuleJson): SearchRule {
    const rule = new SearchRule();
    rule.checkKeyWord = ruleFieldText(raw.checkKeyWord);
    rule.bookList = ruleFieldText(raw.bookList);
    rule.name = ruleFieldText(raw.name);
    rule.author = ruleFieldText(raw.author);
    rule.intro = ruleFieldText(raw.intro);
    rule.kind = ruleFieldText(raw.kind);
    rule.lastChapter = ruleFieldText(raw.lastChapter);
    rule.updateTime = ruleFieldText(raw.updateTime);
    rule.bookUrl = ruleFieldText(raw.bookUrl);
    rule.coverUrl = ruleFieldText(raw.coverUrl);
    rule.wordCount = ruleFieldText(raw.wordCount);
    return rule;
  }

  /**
   * 规则元素 → 模型；口径同上游 SearchRule.kt jsonDeserializer（GSON 注册的 JsonDeserializer）：
   *  JsonObject → 绑定；JsonPrimitive 字符串 → INITIAL_GSON.fromJson(asString, SearchRule)（内容再解析成 JSON）；
   *  其余（JsonNull / JsonArray / 数字 / 布尔）→ null。公共分派见 ./RuleJson.ets#ruleJsonElementObject。
   */
  static fromJsonElement(element: Object | null | undefined): SearchRule | null {
    const raw: Object | null = ruleJsonElementObject(element);
    if (raw === null) {
      return null;
    }
    return SearchRule.fromJson(raw as SearchRuleJson);
  }

  /** 规则 JSON 列 / 备份 JSON 文本 → 模型；null、空串、坏 JSON、数组 / 标量都按「没有该规则」处理。 */
  static parse(text: string | null): SearchRule | null {
    if (text === null || text.length === 0) {
      return null;
    }
    try {
      return SearchRule.fromJsonElement(JSON.parse(text) as Object);
    } catch (err) {
      return null;
    }
  }

  static toJsonObject(rule: SearchRule): SearchRuleJson {
    const json: SearchRuleJson = {
      checkKeyWord: ruleFieldJson(rule.checkKeyWord),
      bookList: ruleFieldJson(rule.bookList),
      name: ruleFieldJson(rule.name),
      author: ruleFieldJson(rule.author),
      intro: ruleFieldJson(rule.intro),
      kind: ruleFieldJson(rule.kind),
      lastChapter: ruleFieldJson(rule.lastChapter),
      updateTime: ruleFieldJson(rule.updateTime),
      bookUrl: ruleFieldJson(rule.bookUrl),
      coverUrl: ruleFieldJson(rule.coverUrl),
      wordCount: ruleFieldJson(rule.wordCount)
    };
    return json;
  }

  static toJson(rule: SearchRule): string {
    return JSON.stringify(SearchRule.toJsonObject(rule));
  }
}
