/**
 * CastCharacter — 上游 data/entities/CastCharacter.kt 的数据类逐项复刻（字段名、顺序、默认值）。
 * Room 表 cast_characters；建表语句见 data/AppDatabaseSchema.ets（列名与上游 schema 完全一致，camelCase）。
 * 上游该类的方法体尚未搬入（见 docs/dev/harmony-data-layer-port.md 的「实体方法」遗留项）。
 */
import { HighlightRule } from './HighlightRule';

type JsonObject = Record<string, Object>;

function ruleText(raw: JsonObject, key: string, fallback: string): string {
  const value: Object | undefined = raw[key];
  return value === undefined || value === null ? fallback : String(value);
}

function ruleNullableText(raw: JsonObject, key: string): string | null {
  const value: Object | undefined = raw[key];
  return value === undefined || value === null ? null : String(value);
}

function ruleNumber(raw: JsonObject, key: string, fallback: number): number {
  const value: Object | undefined = raw[key];
  if (value === undefined || value === null) {
    return fallback;
  }
  const parsed: number = Number(value);
  return Number.isFinite(parsed) ? parsed : fallback;
}

function ruleNullableNumber(raw: JsonObject, key: string): number | null {
  const value: Object | undefined = raw[key];
  if (value === undefined || value === null) {
    return null;
  }
  const parsed: number = Number(value);
  return Number.isFinite(parsed) ? parsed : null;
}

function ruleBoolean(raw: JsonObject, key: string, fallback: boolean): boolean {
  const value: Object | undefined = raw[key];
  if (value === undefined || value === null) {
    return fallback;
  }
  if (typeof value === 'boolean') {
    return value as boolean;
  }
  return String(value) === 'true';
}

/**
 * 上游 GSON.fromJsonObject<HighlightRule>(json)：缺字段回实体默认值，null 与缺省等价。
 * ArkTS 无反射且 Object.assign 被限，按实体字段逐个读（口径同 data/repository/RssSourceJson.ets）。
 */
function highlightRuleFromJson(raw: JsonObject): HighlightRule {
  const rule = new HighlightRule();
  rule.id = ruleText(raw, 'id', rule.id);
  rule.name = ruleText(raw, 'name', rule.name);
  rule.pattern = ruleText(raw, 'pattern', rule.pattern);
  rule.sampleText = ruleText(raw, 'sampleText', rule.sampleText);
  rule.targetScope = ruleNumber(raw, 'targetScope', rule.targetScope);
  rule.enabled = ruleBoolean(raw, 'enabled', rule.enabled);
  rule.position = ruleNumber(raw, 'position', rule.position);
  rule.textColor = ruleNullableNumber(raw, 'textColor');
  rule.bgColor = ruleNullableNumber(raw, 'bgColor');
  rule.underlineMode = ruleNumber(raw, 'underlineMode', rule.underlineMode);
  rule.underlineColor = ruleNullableNumber(raw, 'underlineColor');
  rule.underlineWidth = ruleNumber(raw, 'underlineWidth', rule.underlineWidth);
  rule.underlineOffset = ruleNumber(raw, 'underlineOffset', rule.underlineOffset);
  rule.underlineSvgPath = ruleNullableText(raw, 'underlineSvgPath');
  rule.bgImage = ruleNullableText(raw, 'bgImage');
  rule.bgImageFit = ruleNumber(raw, 'bgImageFit', rule.bgImageFit);
  rule.bgImageScale = ruleNumber(raw, 'bgImageScale', rule.bgImageScale);
  rule.configName = ruleNullableText(raw, 'configName');
  rule.fontPath = ruleNullableText(raw, 'fontPath');
  rule.fontWeight = ruleNumber(raw, 'fontWeight', rule.fontWeight);
  rule.isItalic = ruleBoolean(raw, 'isItalic', rule.isItalic);
  rule.fontSizeOffset = ruleNumber(raw, 'fontSizeOffset', rule.fontSizeOffset);
  rule.npLeft = ruleNumber(raw, 'npLeft', rule.npLeft);
  rule.npRight = ruleNumber(raw, 'npRight', rule.npRight);
  rule.npTop = ruleNumber(raw, 'npTop', rule.npTop);
  rule.npBottom = ruleNumber(raw, 'npBottom', rule.npBottom);
  rule.manualNineSlice = ruleBoolean(raw, 'manualNineSlice', rule.manualNineSlice);
  rule.letterSpacingBefore = ruleNumber(raw, 'letterSpacingBefore', rule.letterSpacingBefore);
  rule.letterSpacingAfter = ruleNumber(raw, 'letterSpacingAfter', rule.letterSpacingAfter);
  rule.lineSpacingTop = ruleNumber(raw, 'lineSpacingTop', rule.lineSpacingTop);
  rule.lineSpacingBottom = ruleNumber(raw, 'lineSpacingBottom', rule.lineSpacingBottom);
  rule.bgLengthOffsetLeft = ruleNumber(raw, 'bgLengthOffsetLeft', rule.bgLengthOffsetLeft);
  rule.bgLengthOffsetRight = ruleNumber(raw, 'bgLengthOffsetRight', rule.bgLengthOffsetRight);
  rule.borderColor = ruleNullableNumber(raw, 'borderColor');
  rule.borderWidth = ruleNumber(raw, 'borderWidth', rule.borderWidth);
  rule.borderRadius = ruleNumber(raw, 'borderRadius', rule.borderRadius);
  return rule;
}

export class CastCharacter {
  id: string = '';
  bookUrl: string = '';
  name: string = '';
  poolLabel: string = '';
  voiceId: string = '';
  voiceEffect: string = '';
  sortOrder: number = 0;
  bubbleRuleJson: string = '';
  createdAt: number = Date.now();
  updatedAt: number = Date.now();

  /** [bubbleRuleJson] 解出来的那条规则；没设气泡、JSON 读坏了都返回 null（上游 CastCharacter.kt:60-63）。 */
  bubbleRule(): HighlightRule | null {
    if (this.bubbleRuleJson.trim() === '') {
      return null;
    }
    try {
      // 上游 GSON.fromJsonObject：缺字段回默认值（逐字段读，口径同 RssSourceJson）
      const raw = JSON.parse(this.bubbleRuleJson) as JsonObject;
      if (raw === null || typeof raw !== 'object' || Array.isArray(raw)) {
        return null;
      }
      return highlightRuleFromJson(raw);
    } catch (error) {
      return null;
    }
  }

  /** 上游 data class copy() 的投影：全字段浅拷贝（其他 Store 改字段前先克隆）。 */
  copy(): CastCharacter {
    const out = new CastCharacter();
    out.id = this.id;
    out.bookUrl = this.bookUrl;
    out.name = this.name;
    out.poolLabel = this.poolLabel;
    out.voiceId = this.voiceId;
    out.voiceEffect = this.voiceEffect;
    out.sortOrder = this.sortOrder;
    out.bubbleRuleJson = this.bubbleRuleJson;
    out.createdAt = this.createdAt;
    out.updatedAt = this.updatedAt;
    return out;
  }
}
