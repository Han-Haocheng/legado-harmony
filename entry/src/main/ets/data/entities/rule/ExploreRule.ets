/**
 * 发现结果规则（上游 data/entities/rule/ExploreRule.kt，pin 2e2c63c3）。
 * 字段名 / 顺序 / 默认值逐项对齐；解析与序列化口径见 ./RuleJson.ets。
 */
import { BookListRule } from './BookListRule';
import { ruleFieldJson, ruleFieldText, ruleJsonElementObject } from './RuleJson';

/** ExploreRule 的 JSON 形状。 */
export interface ExploreRuleJson {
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
  pageParam?: string | null;
}

/** 发现结果规则（上游 ExploreRule） */
export class ExploreRule implements BookListRule {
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
  /** 发现页翻页参数名，留空按 page 处理；用于标签/分类跳转的地址自动追加页码。 */
  pageParam: string | null = null;

  static fromJson(raw: ExploreRuleJson): ExploreRule {
    const rule = new ExploreRule();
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
    rule.pageParam = ruleFieldText(raw.pageParam);
    return rule;
  }

  /**
   * 规则元素 → 模型；口径同上游 ExploreRule.kt jsonDeserializer（GSON 注册的 JsonDeserializer）：
   *  JsonObject → 绑定；JsonPrimitive 字符串 → INITIAL_GSON.fromJson(asString, ExploreRule)（内容再解析成 JSON）；
   *  其余（JsonNull / JsonArray / 数字 / 布尔）→ null。公共分派见 ./RuleJson.ets#ruleJsonElementObject。
   */
  static fromJsonElement(element: Object | null | undefined): ExploreRule | null {
    const raw: Object | null = ruleJsonElementObject(element);
    if (raw === null) {
      return null;
    }
    return ExploreRule.fromJson(raw as ExploreRuleJson);
  }

  /** 规则 JSON 列 / 备份 JSON 文本 → 模型；null、空串、坏 JSON、数组 / 标量都按「没有该规则」处理。 */
  static parse(text: string | null): ExploreRule | null {
    if (text === null || text.length === 0) {
      return null;
    }
    try {
      return ExploreRule.fromJsonElement(JSON.parse(text) as Object);
    } catch (err) {
      return null;
    }
  }

  static toJsonObject(rule: ExploreRule): ExploreRuleJson {
    const json: ExploreRuleJson = {
      bookList: ruleFieldJson(rule.bookList),
      name: ruleFieldJson(rule.name),
      author: ruleFieldJson(rule.author),
      intro: ruleFieldJson(rule.intro),
      kind: ruleFieldJson(rule.kind),
      lastChapter: ruleFieldJson(rule.lastChapter),
      updateTime: ruleFieldJson(rule.updateTime),
      bookUrl: ruleFieldJson(rule.bookUrl),
      coverUrl: ruleFieldJson(rule.coverUrl),
      wordCount: ruleFieldJson(rule.wordCount),
      pageParam: ruleFieldJson(rule.pageParam)
    };
    return json;
  }

  static toJson(rule: ExploreRule): string {
    return JSON.stringify(ExploreRule.toJsonObject(rule));
  }
}
