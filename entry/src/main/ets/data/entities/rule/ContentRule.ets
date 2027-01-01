/**
 * 正文处理规则（上游 data/entities/rule/ContentRule.kt，pin 2e2c63c3）。
 * 字段名 / 顺序 / 默认值逐项对齐；解析与序列化口径见 ./RuleJson.ets。
 */
import { ruleFieldJson, ruleFieldText, ruleJsonElementObject } from './RuleJson';

/** ContentRule 的 JSON 形状。 */
export interface ContentRuleJson {
  content?: string | null;
  subContent?: string | null;
  title?: string | null;
  nextContentUrl?: string | null;
  webJs?: string | null;
  sourceRegex?: string | null;
  replaceRegex?: string | null;
  imageStyle?: string | null;
  imageDecode?: string | null;
  payAction?: string | null;
  callBackJs?: string | null;
}

/** 正文处理规则（上游 ContentRule） */
export class ContentRule {
  content: string | null = null;
  /** 副文规则，拼接在正文后面或者获取歌词等 */
  subContent: string | null = null;
  /** 有些网站只能在正文中获取标题 */
  title: string | null = null;
  nextContentUrl: string | null = null;
  webJs: string | null = null;
  sourceRegex: string | null = null;
  /** 替换规则 */
  replaceRegex: string | null = null;
  /** 默认大小居中，FULL 最大宽度 */
  imageStyle: string | null = null;
  /** 图片 bytes 二次解密 js，返回解密后的 bytes */
  imageDecode: string | null = null;
  /** 购买操作，js 或者包含 {{js}} 的 url */
  payAction: string | null = null;
  /** 监听到事件后执行的回调 js */
  callBackJs: string | null = null;

  static fromJson(raw: ContentRuleJson): ContentRule {
    const rule = new ContentRule();
    rule.content = ruleFieldText(raw.content);
    rule.subContent = ruleFieldText(raw.subContent);
    rule.title = ruleFieldText(raw.title);
    rule.nextContentUrl = ruleFieldText(raw.nextContentUrl);
    rule.webJs = ruleFieldText(raw.webJs);
    rule.sourceRegex = ruleFieldText(raw.sourceRegex);
    rule.replaceRegex = ruleFieldText(raw.replaceRegex);
    rule.imageStyle = ruleFieldText(raw.imageStyle);
    rule.imageDecode = ruleFieldText(raw.imageDecode);
    rule.payAction = ruleFieldText(raw.payAction);
    rule.callBackJs = ruleFieldText(raw.callBackJs);
    return rule;
  }

  /**
   * 规则元素 → 模型；口径同上游 ContentRule.kt jsonDeserializer（GSON 注册的 JsonDeserializer）：
   *  JsonObject → 绑定；JsonPrimitive 字符串 → INITIAL_GSON.fromJson(asString, ContentRule)（内容再解析成 JSON）；
   *  其余（JsonNull / JsonArray / 数字 / 布尔）→ null。公共分派见 ./RuleJson.ets#ruleJsonElementObject。
   */
  static fromJsonElement(element: Object | null | undefined): ContentRule | null {
    const raw: Object | null = ruleJsonElementObject(element);
    if (raw === null) {
      return null;
    }
    return ContentRule.fromJson(raw as ContentRuleJson);
  }

  /** 规则 JSON 列 / 备份 JSON 文本 → 模型；null、空串、坏 JSON、数组 / 标量都按「没有该规则」处理。 */
  static parse(text: string | null): ContentRule | null {
    if (text === null || text.length === 0) {
      return null;
    }
    try {
      return ContentRule.fromJsonElement(JSON.parse(text) as Object);
    } catch (err) {
      return null;
    }
  }

  static toJsonObject(rule: ContentRule): ContentRuleJson {
    const json: ContentRuleJson = {
      content: ruleFieldJson(rule.content),
      subContent: ruleFieldJson(rule.subContent),
      title: ruleFieldJson(rule.title),
      nextContentUrl: ruleFieldJson(rule.nextContentUrl),
      webJs: ruleFieldJson(rule.webJs),
      sourceRegex: ruleFieldJson(rule.sourceRegex),
      replaceRegex: ruleFieldJson(rule.replaceRegex),
      imageStyle: ruleFieldJson(rule.imageStyle),
      imageDecode: ruleFieldJson(rule.imageDecode),
      payAction: ruleFieldJson(rule.payAction),
      callBackJs: ruleFieldJson(rule.callBackJs)
    };
    return json;
  }

  static toJson(rule: ContentRule): string {
    return JSON.stringify(ContentRule.toJsonObject(rule));
  }
}
