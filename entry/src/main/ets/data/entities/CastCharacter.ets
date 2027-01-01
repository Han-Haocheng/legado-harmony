/**
 * CastCharacter — 上游 data/entities/CastCharacter.kt 的数据类逐项复刻（字段名、顺序、默认值）。
 * Room 表 cast_characters；建表语句见 data/AppDatabaseSchema.ets（列名与上游 schema 完全一致，camelCase）。
 * 上游该类的方法体尚未搬入（见 docs/dev/harmony-data-layer-port.md 的「实体方法」遗留项）。
 */
import { HighlightRule } from './HighlightRule';

/** 上游 GSON 反射解析：缺字段保留默认值，字段类型不符按坏 JSON 处理（抛错由调用方转 null）。 */
function fieldString(source: Record<string, Object>, key: string, fallback: string): string {
  const value: Object | undefined = source[key];
  if (value === undefined || value === null) {
    return fallback;
  }
  if (typeof value !== 'string') {
    throw new Error('bad string field: ' + key);
  }
  return value as string;
}

function fieldNullableString(source: Record<string, Object>, key: string, fallback: string | null): string | null {
  const value: Object | undefined = source[key];
  if (value === undefined) {
    return fallback;
  }
  if (value === null) {
    return null;
  }
  if (typeof value !== 'string') {
    throw new Error('bad string field: ' + key);
  }
  return value as string;
}

function fieldNumber(source: Record<string, Object>, key: string, fallback: number): number {
  const value: Object | undefined = source[key];
  if (value === undefined || value === null) {
    return fallback;
  }
  if (typeof value !== 'number') {
    throw new Error('bad number field: ' + key);
  }
  return value as number;
}

function fieldNullableNumber(source: Record<string, Object>, key: string, fallback: number | null): number | null {
  const value: Object | undefined = source[key];
  if (value === undefined) {
    return fallback;
  }
  if (value === null) {
    return null;
  }
  if (typeof value !== 'number') {
    throw new Error('bad number field: ' + key);
  }
  return value as number;
}

function fieldBoolean(source: Record<string, Object>, key: string, fallback: boolean): boolean {
  const value: Object | undefined = source[key];
  if (value === undefined || value === null) {
    return fallback;
  }
  if (typeof value !== 'boolean') {
    throw new Error('bad boolean field: ' + key);
  }
  return value as boolean;
}

/** 上游 GSON.fromJsonObject<HighlightRule>：逐字段显式拷贝（ArkTS release 禁 Object.assign）。 */
function parseHighlightRule(source: Record<string, Object>): HighlightRule {
  const rule = new HighlightRule();
  rule.id = fieldString(source, 'id', rule.id);
  rule.name = fieldString(source, 'name', rule.name);
  rule.pattern = fieldString(source, 'pattern', rule.pattern);
  rule.sampleText = fieldString(source, 'sampleText', rule.sampleText);
  rule.targetScope = fieldNumber(source, 'targetScope', rule.targetScope);
  rule.enabled = fieldBoolean(source, 'enabled', rule.enabled);
  rule.position = fieldNumber(source, 'position', rule.position);
  rule.textColor = fieldNullableNumber(source, 'textColor', rule.textColor);
  rule.bgColor = fieldNullableNumber(source, 'bgColor', rule.bgColor);
  rule.underlineMode = fieldNumber(source, 'underlineMode', rule.underlineMode);
  rule.underlineColor = fieldNullableNumber(source, 'underlineColor', rule.underlineColor);
  rule.underlineWidth = fieldNumber(source, 'underlineWidth', rule.underlineWidth);
  rule.underlineOffset = fieldNumber(source, 'underlineOffset', rule.underlineOffset);
  rule.underlineSvgPath = fieldNullableString(source, 'underlineSvgPath', rule.underlineSvgPath);
  rule.bgImage = fieldNullableString(source, 'bgImage', rule.bgImage);
  rule.bgImageFit = fieldNumber(source, 'bgImageFit', rule.bgImageFit);
  rule.bgImageScale = fieldNumber(source, 'bgImageScale', rule.bgImageScale);
  rule.configName = fieldNullableString(source, 'configName', rule.configName);
  rule.fontPath = fieldNullableString(source, 'fontPath', rule.fontPath);
  rule.fontWeight = fieldNumber(source, 'fontWeight', rule.fontWeight);
  rule.isItalic = fieldBoolean(source, 'isItalic', rule.isItalic);
  rule.fontSizeOffset = fieldNumber(source, 'fontSizeOffset', rule.fontSizeOffset);
  rule.npLeft = fieldNumber(source, 'npLeft', rule.npLeft);
  rule.npRight = fieldNumber(source, 'npRight', rule.npRight);
  rule.npTop = fieldNumber(source, 'npTop', rule.npTop);
  rule.npBottom = fieldNumber(source, 'npBottom', rule.npBottom);
  rule.manualNineSlice = fieldBoolean(source, 'manualNineSlice', rule.manualNineSlice);
  rule.letterSpacingBefore = fieldNumber(source, 'letterSpacingBefore', rule.letterSpacingBefore);
  rule.letterSpacingAfter = fieldNumber(source, 'letterSpacingAfter', rule.letterSpacingAfter);
  rule.lineSpacingTop = fieldNumber(source, 'lineSpacingTop', rule.lineSpacingTop);
  rule.lineSpacingBottom = fieldNumber(source, 'lineSpacingBottom', rule.lineSpacingBottom);
  rule.bgLengthOffsetLeft = fieldNumber(source, 'bgLengthOffsetLeft', rule.bgLengthOffsetLeft);
  rule.bgLengthOffsetRight = fieldNumber(source, 'bgLengthOffsetRight', rule.bgLengthOffsetRight);
  rule.borderColor = fieldNullableNumber(source, 'borderColor', rule.borderColor);
  rule.borderWidth = fieldNumber(source, 'borderWidth', rule.borderWidth);
  rule.borderRadius = fieldNumber(source, 'borderRadius', rule.borderRadius);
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
      const parsed: Object = JSON.parse(this.bubbleRuleJson) as Object;
      if (parsed === null || Array.isArray(parsed) || typeof parsed !== 'object') {
        return null;
      }
      // 上游 GSON.fromJsonObject：缺字段回默认值（显式逐字段拷贝，release 禁 Object.assign）
      return parseHighlightRule(parsed as Record<string, Object>);
    } catch (error) {
      return null;
    }
  }
}
