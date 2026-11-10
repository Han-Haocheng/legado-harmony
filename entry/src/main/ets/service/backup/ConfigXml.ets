import { ConfigKind, ConfigValue } from './model/ConfigValue';
import { PreferKeys } from '../../constant/PreferKeys';

/**
 * 转写上游两段纯逻辑：
 *   1. `Backup.kt` 265-313：三个旧键补写（[backfillLegacyExportKeys]）+ config.xml 文本（[build]）；
 *   2. `Restore.kt` 607-636 `readXmlToMap` 的类型映射与异常中止语义（[entryKind] / [decodeEntries]）。
 *
 * 边界：XML 解析（XmlPullParser/nextText/getAttributeValue）与 AES 加密（注入）见 README §3。
 */
export class XmlEntryInput {
  readonly tagName: string;
  readonly name: string | null;
  readonly text: string;
  readonly value: string | null;

  constructor(tagName: string, name: string | null, text: string, value: string | null) {
    this.tagName = tagName;
    this.name = name;
    this.text = text;
    this.value = value;
  }
}

export class ConfigDecodeResult {
  readonly entries: ConfigEntryLike[];
  /** true = 中途抛过异常（上游 catch 后返回部分结果） */
  readonly aborted: boolean;

  constructor(entries: ConfigEntryLike[], aborted: boolean) {
    this.entries = entries;
    this.aborted = aborted;
  }
}

/** 解码结果项（与 model/ConfigValue.ts 的 ConfigEntry 同形，单独声明避免循环引用） */
export class ConfigEntryLike {
  readonly key: string;
  readonly value: ConfigValue;

  constructor(key: string, value: ConfigValue) {
    this.key = key;
    this.value = value;
  }
}

export class ConfigXml {
  /**
   * 上游 backup() 265-285：三个旧键在新键缺失时补写。
   * saveTabPosition 只认 Long，showBrightnessView / brightnessVwPos 认 String 或 Boolean。
   */
  static backfillLegacyExportKeys(configMap: Map<string, ConfigValue>): void {
    if (!configMap.has(PreferKeys.bookshelfSelectedGroupId)) {
      const legacy = configMap.get(PreferKeys.saveTabPosition);
      if (legacy !== undefined && legacy.kind === ConfigKind.Long) {
        configMap.set(PreferKeys.bookshelfSelectedGroupId, legacy);
      }
    }
    if (!configMap.has(PreferKeys.readBrightnessMode)) {
      const legacy = configMap.get(PreferKeys.showBrightnessView);
      if (legacy !== undefined && legacy.kind === ConfigKind.String) {
        configMap.set(PreferKeys.readBrightnessMode, ConfigValue.ofString(legacy.text));
      } else if (legacy !== undefined && legacy.kind === ConfigKind.Boolean) {
        configMap.set(PreferKeys.readBrightnessMode, ConfigValue.ofString(legacy.flag ? '1' : '0'));
      }
    }
    if (!configMap.has(PreferKeys.readBrightnessControlPosition)) {
      const legacy = configMap.get(PreferKeys.brightnessVwPos);
      if (legacy !== undefined && legacy.kind === ConfigKind.String) {
        configMap.set(
          PreferKeys.readBrightnessControlPosition, ConfigValue.ofString(legacy.text));
      } else if (legacy !== undefined && legacy.kind === ConfigKind.Boolean) {
        configMap.set(
          PreferKeys.readBrightnessControlPosition, ConfigValue.ofString(legacy.flag ? '1' : '0'));
      }
    }
  }

  /**
   * 上游 backup() 286-313：拼 config.xml。
   * 跳过三个旧键与 `keyIsNotIgnore(key, true)` 命中的键；XML 只转义 & 与 <（顺序不能交换）。
   */
  static build(
    configMap: Map<string, ConfigValue>,
    keyIsNotIgnore: (key: string) => boolean,
    encryptWebDavPassword: (raw: string) => string | null,
  ): string {
    let xml: string = '';
    xml += "<?xml version='1.0' encoding='utf-8' standalone='yes' ?>\n";
    xml += '<map>\n';
    for (const entry of configMap.entries()) {
      const key = entry[0];
      const value = entry[1];
      const isLegacyKey = key === PreferKeys.saveTabPosition
        || key === PreferKeys.showBrightnessView
        || key === PreferKeys.brightnessVwPos;
      if (isLegacyKey || !keyIsNotIgnore(key)) {
        continue;
      }
      if (key === PreferKeys.webDavPassword) {
        const plain = value.plain();
        const encrypted = encryptWebDavPassword(plain);
        xml += '    <string name="' + key + '">' + escapeXml(encrypted === null ? plain : encrypted) + '</string>\n';
        continue;
      }
      if (value.kind === ConfigKind.String) {
        xml += '    <string name="' + key + '">' + escapeXml(value.text) + '</string>\n';
      } else if (value.kind === ConfigKind.Int) {
        xml += '    <int name="' + key + '" value="' + value.plain() + '" />\n';
      } else if (value.kind === ConfigKind.Long) {
        xml += '    <long name="' + key + '" value="' + value.plain() + '" />\n';
      } else if (value.kind === ConfigKind.Float) {
        xml += '    <float name="' + key + '" value="' + value.plain() + '" />\n';
      } else if (value.kind === ConfigKind.Boolean) {
        xml += '    <boolean name="' + key + '" value="' + value.plain() + '" />\n';
      }
    }
    xml += '</map>';
    return xml;
  }

  /** 上游 readXmlToMap 的 `when (tagName)`：五种标签各对应一种 Kotlin 类型 */
  static entryKind(tagName: string): string | null {
    if (tagName === 'string' || tagName === 'int' || tagName === 'long'
      || tagName === 'float' || tagName === 'boolean') {
      return tagName;
    }
    return null;
  }

  /**
   * 上游 readXmlToMap 的类型转换。Kotlin 的 toInt()/toLong()/toFloat() 解析失败会抛
   * NumberFormatException，被外层 catch 吞掉 —— 已解析的条目保留，剩下的丢弃。
   * 这里用抛错表示同一件事，由 [decodeEntries] 记账并中止。
   */
  static decodeValue(kind: string, text: string, value: string | null): ConfigValue {
    if (kind === 'string') {
      return ConfigValue.ofString(text);
    }
    if (kind === 'int') {
      return ConfigValue.ofInt(toInt(value === null ? '' : value));
    }
    if (kind === 'long') {
      return ConfigValue.ofLong(toLong(value === null ? '' : value));
    }
    if (kind === 'float') {
      return ConfigValue.ofFloat(toFloat(value === null ? '' : value));
    }
    return ConfigValue.ofBoolean(toBoolean(value === null ? '' : value));
  }
}

/** 上游 readXmlToMap 的纯切片：按文档顺序逐条转换，异常即中止并保留已解析部分 */
export function decodeConfigEntries(entries: XmlEntryInput[]): ConfigDecodeResult {
  const result: ConfigEntryLike[] = [];
  let aborted = false;
  for (const entry of entries) {
    if (entry.name === null) {
      continue;
    }
    const kind = ConfigXml.entryKind(entry.tagName);
    if (kind === null) {
      continue;
    }
    try {
      result.push(new ConfigEntryLike(entry.name, ConfigXml.decodeValue(kind, entry.text, entry.value)));
    } catch (e) {
      aborted = true;
      break;
    }
  }
  return new ConfigDecodeResult(result, aborted);
}

function escapeXml(text: string): string {
  return text.split('&').join('&amp;').split('<').join('&lt;');
}

// ---------- Kotlin 标准库语义（ArkTS 没有 String.toInt/toFloat/toBoolean） ----------

const INT_MIN: number = -2147483648;
const INT_MAX: number = 2147483647;

function isDigits(text: string): boolean {
  if (text.length === 0) {
    return false;
  }
  let start = 0;
  const first = text.charAt(0);
  if (first === '+' || first === '-') {
    start = 1;
  }
  if (start >= text.length) {
    return false;
  }
  for (let i = start; i < text.length; i++) {
    const code = text.charCodeAt(i);
    if (code < 0x30 || code > 0x39) {
      return false;
    }
  }
  return true;
}

function toInt(text: string): number {
  if (!isDigits(text)) {
    throw new Error('NumberFormatException: ' + text);
  }
  const value = Number(text);
  if (value < INT_MIN || value > INT_MAX) {
    throw new Error('NumberFormatException: ' + text);
  }
  return value;
}

function toLong(text: string): number {
  if (!isDigits(text)) {
    throw new Error('NumberFormatException: ' + text);
  }
  const value = Number(text);
  if (!Number.isSafeInteger(value)) {
    throw new Error('NumberFormatException: ' + text);
  }
  return value;
}

function toFloat(text: string): number {
  const trimmed = text.trim();
  if (trimmed.length === 0) {
    throw new Error('NumberFormatException: ' + text);
  }
  const value = Number(trimmed);
  if (Number.isNaN(value) && trimmed !== 'NaN') {
    throw new Error('NumberFormatException: ' + text);
  }
  return Math.fround(value);
}

/** Kotlin `String.toBoolean()`：忽略大小写等于 "true" 才是 true，其余一律 false */
function toBoolean(text: string): boolean {
  return text.toLowerCase() === 'true';
}
