/**
 * MangaJsonElement —— `kotlinx.serialization.json` 的**最小树读写器**：读取替代 `Json.parseToJsonElement`，
 * 写回（mangaJsonElementToText）替代 `Json.encodeToString(JsonElement)` / encodeToString(T) 的文本半边。
 * 为什么需要：上游 manga 多处（`MangaAiResponseRecovery`、`MangaAiTypesetting` 等）按树读取模型返回的 JSON，
 * 依赖三件本仓没有、`JSON.parse` 也给不出的语义：
 *  ① **宽容降级**：解析失败返回 null（上游 `catch (_: IllegalArgumentException) { null }`），不是抛异常；
 *  ② **原始字面量内容**：`JsonPrimitive.content` 保留源文本（`1.0` 仍是 `'1.0'`，`1e3` 仍是 `'1e3'`）；
 *  ③ **字符串/非字符串区分**：`JsonPrimitive.isString`（`"true"` 是字符串且 `booleanOrNull == null`，布尔 true 才是 true）。
 *
 * 与上游行为对齐的范围（可证）：object/array/string/number/true/false/null 的**严格 JSON 语法**，`\uXXXX` 与标准转义，
 * 对象键序保留插入顺序，重复键取最后一个（JSON 语义），数字按原文保留。
 * **不支持**（上游 kotlinx 默认 Json 同样不接受，故仍等价）：尾随逗号、注释、单引号字符串、NaN/Infinity、非 UTF-8 代理对修复。
 * 这些一律返回 null（宽容降级），不抛异常。
 */

export enum MangaJsonKind { OBJECT, ARRAY, STRING, NUMBER, BOOLEAN, NULL }

export abstract class MangaJsonElement {
  readonly kind: MangaJsonKind;

  protected constructor(kind: MangaJsonKind) {
    this.kind = kind;
  }
}

/** 上游 JsonPrimitive：content 是原始字面量文本，isString 区分带引号与否。 */
export class MangaJsonPrimitive extends MangaJsonElement {
  readonly content: string;
  readonly isString: boolean;

  constructor(kind: MangaJsonKind, content: string, isString: boolean) {
    super(kind);
    this.content = content;
    this.isString = isString;
  }

  /** 上游 booleanOrNull：只有 JSON 的 true/false 才给值，字符串 "true" 返回 null。 */
  booleanOrNull(): boolean | null {
    if (this.kind !== MangaJsonKind.BOOLEAN) {
      return null;
    }
    return this.content === 'true';
  }

  intOrNull(): number | null {
    if (this.kind !== MangaJsonKind.NUMBER) {
      return null;
    }
    const value = Number(this.content);
    return Number.isFinite(value) && Math.floor(value) === value ? value : null;
  }

  static ofString(text: string): MangaJsonPrimitive {
    return new MangaJsonPrimitive(MangaJsonKind.STRING, text, true);
  }

  /** 数字按**原文**构造（1.0 不会变成 1），对应上游 JsonPrimitive(1.0) 读回的 content。 */
  static ofNumber(text: string): MangaJsonPrimitive {
    return new MangaJsonPrimitive(MangaJsonKind.NUMBER, text, false);
  }

  static ofBoolean(value: boolean): MangaJsonPrimitive {
    return new MangaJsonPrimitive(MangaJsonKind.BOOLEAN, value ? 'true' : 'false', false);
  }

  /** 上游 JsonNull（JsonPrimitive 的子类，content 是 "null"）。 */
  static ofNull(): MangaJsonPrimitive {
    return new MangaJsonPrimitive(MangaJsonKind.NULL, 'null', false);
  }
}

export class MangaJsonArray extends MangaJsonElement {
  readonly items: MangaJsonElement[];

  constructor(items: MangaJsonElement[]) {
    super(MangaJsonKind.ARRAY);
    this.items = items;
  }
}

export class MangaJsonObject extends MangaJsonElement {
  private readonly entries: Map<string, MangaJsonElement> = new Map<string, MangaJsonElement>();
  private readonly order: string[] = [];

  constructor() {
    super(MangaJsonKind.OBJECT);
  }

  put(key: string, value: MangaJsonElement): void {
    if (!this.entries.has(key)) {
      this.order.push(key);
    }
    this.entries.set(key, value);
  }

  /** 上游 `obj[key]`：不存在返回 null。 */
  get(key: string): MangaJsonElement | null {
    const found = this.entries.get(key);
    return found === undefined ? null : found;
  }

  keys(): string[] {
    return this.order.slice();
  }
}

/** 解析器：严格 JSON 语法，任何失败都返回 null（宽容降级）。 */
class MangaJsonParser {
  private readonly text: string;
  private index: number = 0;
  private failed: boolean = false;

  constructor(text: string) {
    this.text = text;
  }

  parse(): MangaJsonElement | null {
    this.skipWhitespace();
    const value = this.readValue();
    if (value === null) {
      return null;
    }
    this.skipWhitespace();
    if (this.failed || this.index !== this.text.length) {
      return null;
    }
    return value;
  }

  private fail(): null {
    this.failed = true;
    return null;
  }

  private skipWhitespace(): void {
    while (this.index < this.text.length) {
      const c = this.text.charAt(this.index);
      if (c === ' ' || c === '\t' || c === '\n' || c === '\r') {
        this.index++;
        continue;
      }
      return;
    }
  }

  private readValue(): MangaJsonElement | null {
    this.skipWhitespace();
    if (this.index >= this.text.length) {
      return this.fail();
    }
    const c = this.text.charAt(this.index);
    if (c === '{') {
      return this.readObject();
    }
    if (c === '[') {
      return this.readArray();
    }
    if (c === '"') {
      return this.readString();
    }
    if (c === 't') {
      return this.readLiteral('true', MangaJsonKind.BOOLEAN);
    }
    if (c === 'f') {
      return this.readLiteral('false', MangaJsonKind.BOOLEAN);
    }
    if (c === 'n') {
      return this.readLiteral('null', MangaJsonKind.NULL);
    }
    if (c === '-' || (c >= '0' && c <= '9')) {
      return this.readNumber();
    }
    return this.fail();
  }

  private readLiteral(word: string, kind: MangaJsonKind): MangaJsonElement | null {
    if (this.text.substring(this.index, this.index + word.length) !== word) {
      return this.fail();
    }
    this.index += word.length;
    return new MangaJsonPrimitive(kind, word, false);
  }

  private readObject(): MangaJsonElement | null {
    const result = new MangaJsonObject();
    this.index++;
    this.skipWhitespace();
    if (this.index < this.text.length && this.text.charAt(this.index) === '}') {
      this.index++;
      return result;
    }
    while (true) {
      this.skipWhitespace();
      if (this.index >= this.text.length || this.text.charAt(this.index) !== '"') {
        return this.fail();
      }
      const keyElement = this.readString();
      if (keyElement === null) {
        return null;
      }
      const key = (keyElement as MangaJsonPrimitive).content;
      this.skipWhitespace();
      if (this.index >= this.text.length || this.text.charAt(this.index) !== ':') {
        return this.fail();
      }
      this.index++;
      const value = this.readValue();
      if (value === null) {
        return null;
      }
      result.put(key, value);
      this.skipWhitespace();
      if (this.index >= this.text.length) {
        return this.fail();
      }
      const next = this.text.charAt(this.index);
      if (next === ',') {
        this.index++;
        continue;
      }
      if (next === '}') {
        this.index++;
        return result;
      }
      return this.fail();
    }
  }

  private readArray(): MangaJsonElement | null {
    const items: MangaJsonElement[] = [];
    this.index++;
    this.skipWhitespace();
    if (this.index < this.text.length && this.text.charAt(this.index) === ']') {
      this.index++;
      return new MangaJsonArray(items);
    }
    while (true) {
      const value = this.readValue();
      if (value === null) {
        return null;
      }
      items.push(value);
      this.skipWhitespace();
      if (this.index >= this.text.length) {
        return this.fail();
      }
      const next = this.text.charAt(this.index);
      if (next === ',') {
        this.index++;
        continue;
      }
      if (next === ']') {
        this.index++;
        return new MangaJsonArray(items);
      }
      return this.fail();
    }
  }

  private readString(): MangaJsonPrimitive | null {
    this.index++;
    let out = '';
    while (this.index < this.text.length) {
      const c = this.text.charAt(this.index);
      this.index++;
      if (c === '"') {
        return MangaJsonPrimitive.ofString(out);
      }
      if (c === '\\') {
        if (this.index >= this.text.length) {
          return this.fail();
        }
        const esc = this.text.charAt(this.index);
        this.index++;
        if (esc === '"' || esc === '\\' || esc === '/') {
          out += esc;
        } else if (esc === 'b') {
          out += '\b';
        } else if (esc === 'f') {
          out += '\f';
        } else if (esc === 'n') {
          out += '\n';
        } else if (esc === 'r') {
          out += '\r';
        } else if (esc === 't') {
          out += '\t';
        } else if (esc === 'u') {
          if (this.index + 4 > this.text.length) {
            return this.fail();
          }
          const hex = this.text.substring(this.index, this.index + 4);
          let code = 0;
          for (let i = 0; i < 4; i++) {
            const h = hex.charAt(i).toLowerCase();
            let digit = -1;
            if (h >= '0' && h <= '9') {
              digit = h.charCodeAt(0) - 48;
            } else if (h >= 'a' && h <= 'f') {
              digit = h.charCodeAt(0) - 87;
            } else {
              return this.fail();
            }
            code = code * 16 + digit;
          }
          out += String.fromCharCode(code);
          this.index += 4;
        } else {
          return this.fail();
        }
        continue;
      }
      const code = c.charCodeAt(0);
      if (code < 0x20) {
        return this.fail();
      }
      out += c;
    }
    return this.fail();
  }

  private readNumber(): MangaJsonElement | null {
    const start = this.index;
    if (this.text.charAt(this.index) === '-') {
      this.index++;
    }
    if (this.index >= this.text.length) {
      return this.fail();
    }
    const first = this.text.charAt(this.index);
    if (first === '0') {
      this.index++;
    } else if (first >= '1' && first <= '9') {
      while (this.index < this.text.length) {
        const d = this.text.charAt(this.index);
        if (d >= '0' && d <= '9') {
          this.index++;
        } else {
          break;
        }
      }
    } else {
      return this.fail();
    }
    if (this.index < this.text.length && this.text.charAt(this.index) === '.') {
      this.index++;
      const before = this.index;
      while (this.index < this.text.length) {
        const d = this.text.charAt(this.index);
        if (d >= '0' && d <= '9') {
          this.index++;
        } else {
          break;
        }
      }
      if (this.index === before) {
        return this.fail();
      }
    }
    if (this.index < this.text.length) {
      const e = this.text.charAt(this.index);
      if (e === 'e' || e === 'E') {
        this.index++;
        if (this.index < this.text.length) {
          const sign = this.text.charAt(this.index);
          if (sign === '+' || sign === '-') {
            this.index++;
          }
        }
        const before = this.index;
        while (this.index < this.text.length) {
          const d = this.text.charAt(this.index);
          if (d >= '0' && d <= '9') {
            this.index++;
          } else {
            break;
          }
        }
        if (this.index === before) {
          return this.fail();
        }
      }
    }
    const raw = this.text.substring(start, this.index);
    return new MangaJsonPrimitive(MangaJsonKind.NUMBER, raw, false);
  }
}

/** 上游 `Json.parseToJsonElement(text)` + 宽容降级：失败返回 null，不抛。 */
export function mangaParseJsonElement(text: string): MangaJsonElement | null {
  return new MangaJsonParser(text).parse();
}

// ============================ 写回（encodeToString 的树 → 文本半边） ============================

/**
 * kotlinx.serialization Json 的字符串转义：`"` / `\` 加反斜杠；0x08/0x09/0x0A/0x0C/0x0D 用短转义；
 * 其余 < 0x20 写 `\u00xx`（小写十六进制）；`/` 不转义；非 ASCII（中文/emoji/组合字符/代理对）原样输出。
 * 与上游一致的范围：Json { encodeDefaults = true } 下逐字节可比（对拍脚本 .tmp-work/json-codec）。
 */
export function mangaJsonQuote(text: string): string {
  const out: string[] = ['"'];
  for (let i = 0; i < text.length; i++) {
    const c = text.charAt(i);
    const code = text.charCodeAt(i);
    if (c === '"') {
      out.push('\\"');
    } else if (c === '\\') {
      out.push('\\\\');
    } else if (code === 0x08) {
      out.push('\\b');
    } else if (code === 0x09) {
      out.push('\\t');
    } else if (code === 0x0a) {
      out.push('\\n');
    } else if (code === 0x0c) {
      out.push('\\f');
    } else if (code === 0x0d) {
      out.push('\\r');
    } else if (code < 0x20) {
      out.push('\\u' + mangaJsonHex4(code));
    } else {
      out.push(c);
    }
  }
  out.push('"');
  return out.join('');
}

/** 4 位小写十六进制（短转义形态），与 kotlinx 的 printHex 同形。 */
function mangaJsonHex4(code: number): string {
  const digits = '0123456789abcdef';
  let text = '';
  let rest = code;
  for (let i = 0; i < 4; i++) {
    text = digits.charAt(rest % 16) + text;
    rest = Math.floor(rest / 16);
  }
  return text;
}

function mangaJsonWriteInto(element: MangaJsonElement, out: string[]): void {
  if (element.kind === MangaJsonKind.OBJECT) {
    const object = element as MangaJsonObject;
    const keys = object.keys();
    out.push('{');
    for (let i = 0; i < keys.length; i++) {
      if (i > 0) {
        out.push(',');
      }
      out.push(mangaJsonQuote(keys[i]));
      out.push(':');
      const child = object.get(keys[i]);
      mangaJsonWriteInto(child === null ? MangaJsonPrimitive.ofNull() : child, out);
    }
    out.push('}');
    return;
  }
  if (element.kind === MangaJsonKind.ARRAY) {
    const array = element as MangaJsonArray;
    out.push('[');
    for (let i = 0; i < array.items.length; i++) {
      if (i > 0) {
        out.push(',');
      }
      mangaJsonWriteInto(array.items[i], out);
    }
    out.push(']');
    return;
  }
  const primitive = element as MangaJsonPrimitive;
  out.push(primitive.kind === MangaJsonKind.STRING ? mangaJsonQuote(primitive.content) : primitive.content);
}

/**
 * 上游 Json.encodeToString(JsonElement) 面的等价物：紧凑（无空白/无缩进）、**键序＝插入序**、
 * 数字保留构造时的原文（1.0 / 1e3 不归一化）、null 写 null、字符串按 mangaJsonQuote 转义。
 */
export function mangaJsonElementToText(element: MangaJsonElement): string {
  const out: string[] = [];
  mangaJsonWriteInto(element, out);
  return out.join('');
}

