/**
 * 段评规则（上游 data/entities/rule/ReviewRule.kt，pin 2e2c63c3）。
 * 字段名 / 顺序 / 默认值逐项对齐；解析与序列化口径见 ./RuleJson.ets。
 */
import { ruleFieldJson, ruleFieldText, ruleJsonElementObject } from './RuleJson';

/** ReviewRule 的 JSON 形状。 */
export interface ReviewRuleJson {
  reviewUrl?: string | null;
  avatarRule?: string | null;
  contentRule?: string | null;
  postTimeRule?: string | null;
  reviewQuoteUrl?: string | null;
  voteUpUrl?: string | null;
  voteDownUrl?: string | null;
  postReviewUrl?: string | null;
  postQuoteUrl?: string | null;
  deleteUrl?: string | null;
}

/** 段评规则（上游 ReviewRule） */
export class ReviewRule {
  /** 段评 URL */
  reviewUrl: string | null = null;
  /** 段评发布者头像 */
  avatarRule: string | null = null;
  /** 段评内容 */
  contentRule: string | null = null;
  /** 段评发布时间 */
  postTimeRule: string | null = null;
  /** 获取段评回复 URL */
  reviewQuoteUrl: string | null = null;
  /** 点赞 URL */
  voteUpUrl: string | null = null;
  /** 点踩 URL */
  voteDownUrl: string | null = null;
  /** 发送回复 URL */
  postReviewUrl: string | null = null;
  /** 发送回复段评 URL */
  postQuoteUrl: string | null = null;
  /** 删除段评 URL */
  deleteUrl: string | null = null;

  static fromJson(raw: ReviewRuleJson): ReviewRule {
    const rule = new ReviewRule();
    rule.reviewUrl = ruleFieldText(raw.reviewUrl);
    rule.avatarRule = ruleFieldText(raw.avatarRule);
    rule.contentRule = ruleFieldText(raw.contentRule);
    rule.postTimeRule = ruleFieldText(raw.postTimeRule);
    rule.reviewQuoteUrl = ruleFieldText(raw.reviewQuoteUrl);
    rule.voteUpUrl = ruleFieldText(raw.voteUpUrl);
    rule.voteDownUrl = ruleFieldText(raw.voteDownUrl);
    rule.postReviewUrl = ruleFieldText(raw.postReviewUrl);
    rule.postQuoteUrl = ruleFieldText(raw.postQuoteUrl);
    rule.deleteUrl = ruleFieldText(raw.deleteUrl);
    return rule;
  }

  /**
   * 规则元素 → 模型；口径同上游 ReviewRule.kt jsonDeserializer（GSON 注册的 JsonDeserializer）：
   *  JsonObject → 绑定；JsonPrimitive 字符串 → INITIAL_GSON.fromJson(asString, ReviewRule)（内容再解析成 JSON）；
   *  其余（JsonNull / JsonArray / 数字 / 布尔）→ null。公共分派见 ./RuleJson.ets#ruleJsonElementObject。
   */
  static fromJsonElement(element: Object | null | undefined): ReviewRule | null {
    const raw: Object | null = ruleJsonElementObject(element);
    if (raw === null) {
      return null;
    }
    return ReviewRule.fromJson(raw as ReviewRuleJson);
  }

  /** 规则 JSON 列 / 备份 JSON 文本 → 模型；null、空串、坏 JSON、数组 / 标量都按「没有该规则」处理。 */
  static parse(text: string | null): ReviewRule | null {
    if (text === null || text.length === 0) {
      return null;
    }
    try {
      return ReviewRule.fromJsonElement(JSON.parse(text) as Object);
    } catch (err) {
      return null;
    }
  }

  static toJsonObject(rule: ReviewRule): ReviewRuleJson {
    const json: ReviewRuleJson = {
      reviewUrl: ruleFieldJson(rule.reviewUrl),
      avatarRule: ruleFieldJson(rule.avatarRule),
      contentRule: ruleFieldJson(rule.contentRule),
      postTimeRule: ruleFieldJson(rule.postTimeRule),
      reviewQuoteUrl: ruleFieldJson(rule.reviewQuoteUrl),
      voteUpUrl: ruleFieldJson(rule.voteUpUrl),
      voteDownUrl: ruleFieldJson(rule.voteDownUrl),
      postReviewUrl: ruleFieldJson(rule.postReviewUrl),
      postQuoteUrl: ruleFieldJson(rule.postQuoteUrl),
      deleteUrl: ruleFieldJson(rule.deleteUrl)
    };
    return json;
  }

  static toJson(rule: ReviewRule): string {
    return JSON.stringify(ReviewRule.toJsonObject(rule));
  }
}
