/**
 * CustomUrl —— 上游 model/analyzeRule/CustomUrl.kt（48 行）的 1:1 迁移。
 *
 * URL 形态：`<url>,{"attr":"..."}`（AnalyzeUrl.paramPattern = \s*,\s*(?=\{)）。
 * 构造时用正则定位逗号+大括号前的分隔，mUrl 取逗号前部分，属性 JSON 解析进 attribute；
 * 解析失败（GSON.fromJsonObject(...).getOrNull() == null）时 attribute 保持原样，mUrl 仍剥离属性段。
 *
 * 平台边界：GSON.fromJsonObject → JSON.parse（非对象/坏 JSON 返回 null）；GSON.toJson → 本文件
 * 按 GSON 默认 pretty 格式（2 空格缩进、": "、键插入序）序列化，满足 toString 的文本形态落盘。
 */
const PARAM_PATTERN: RegExp = /\s*,\s*(?=\{)/;

function isPlainObject(value: Object | null | undefined): boolean {
  if (value === null || value === undefined) {
    return false;
  }
  if (Array.isArray(value)) {
    return false;
  }
  return typeof value === 'object';
}

function jsonValueText(value: Object | null | undefined, indent: number): string {
  if (value === null || value === undefined) {
    return 'null';
  }
  if (typeof value === 'string') {
    return JSON.stringify(value as string);
  }
  if (typeof value === 'number' || typeof value === 'boolean') {
    return String(value);
  }
  if (Array.isArray(value)) {
    const items: Array<Object | null> = value as Array<Object | null>;
    if (items.length === 0) {
      return '[]';
    }
    const pad: string = ' '.repeat(indent + 2);
    const parts: string[] = [];
    for (let i = 0; i < items.length; i++) {
      parts.push(pad + jsonValueText(items[i], indent + 2));
    }
    return '[\n' + parts.join(',\n') + '\n' + ' '.repeat(indent) + ']';
  }
  if (typeof value === 'object') {
    const object: Record<string, Object | null> = value as Record<string, Object | null>;
    const keys: string[] = Object.keys(object);
    if (keys.length === 0) {
      return '{}';
    }
    const pad: string = ' '.repeat(indent + 2);
    const parts: string[] = [];
    for (let i = 0; i < keys.length; i++) {
      const key: string = keys[i];
      parts.push(pad + JSON.stringify(key) + ': ' + jsonValueText(object[key], indent + 2));
    }
    return '{\n' + parts.join(',\n') + '\n' + ' '.repeat(indent) + '}';
  }
  return String(value);
}

/** 上游 GSON.toJson(Map<String, Any>)：GSON 配置 setPrettyPrinting + disableHtmlEscaping，键按 Map 插入序。 */
function gsonToJson(attribute: Map<string, Object | null>): string {
  const parts: string[] = [];
  attribute.forEach((value: Object | null, key: string) => {
    parts.push('  ' + JSON.stringify(key) + ': ' + jsonValueText(value, 2));
  });
  if (parts.length === 0) {
    return '{}';
  }
  return '{\n' + parts.join(',\n') + '\n}';
}

export class CustomUrl {
  private mUrl: string = '';
  private attribute: Map<string, Object | null> = new Map<string, Object | null>();

  constructor(url: string) {
    const urlMatch: RegExpExecArray | null = PARAM_PATTERN.exec(url);
    if (urlMatch !== null) {
      const attr: string = url.substring(urlMatch.index + urlMatch[0].length);
      const parsed: Map<string, Object | null> | null = CustomUrl.parseAttribute(attr);
      if (parsed !== null) {
        parsed.forEach((value: Object | null, key: string) => {
          this.attribute.set(key, value);
        });
      }
      this.mUrl = url.substring(0, urlMatch.index);
    } else {
      this.mUrl = url;
    }
  }

  /** 上游 GSON.fromJsonObject<Map<String, Any>>(attr).getOrNull()：失败/非对象返回 null。 */
  private static parseAttribute(attr: string): Map<string, Object | null> | null {
    let parsed: Object | null = null;
    try {
      parsed = JSON.parse(attr) as Object;
    } catch (err) {
      return null;
    }
    if (!isPlainObject(parsed)) {
      return null;
    }
    const out: Map<string, Object | null> = new Map<string, Object | null>();
    const record: Record<string, Object | null> = parsed as Record<string, Object | null>;
    const keys: string[] = Object.keys(record);
    for (let i = 0; i < keys.length; i++) {
      out.set(keys[i], record[keys[i]]);
    }
    return out;
  }

  putAttribute(key: string, value: Object | null): CustomUrl {
    if (value === null) {
      this.attribute.delete(key);
    } else {
      this.attribute.set(key, value);
    }
    return this;
  }

  getUrl(): string {
    return this.mUrl;
  }

  getAttr(): Map<string, Object | null> {
    return this.attribute;
  }

  toString(): string {
    if (this.attribute.size === 0) {
      return this.mUrl;
    }
    return this.mUrl + ',' + gsonToJson(this.attribute);
  }
}
