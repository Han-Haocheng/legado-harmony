/**
 * 上游 utils/StringExtensions.kt（208 行）1:1 落地：字符串扩展函数集。
 *
 * 逐函数对应（ArkTS 无扩展函数/重载，统一改为具名导出；重载拆名见下）：
 *   safeTrim / isContentScheme / toEditable / parseToUri / isUri / isAbsUrl / isDataUrl /
 *   isJson / isJsonObject / isJsonArray / isXml / isTrue / isHex /
 *   splitNotBlank(vararg String, limit) / splitNotBlank(regex, limit) → splitNotBlankRegex /
 *   cnCompare / memorySize / isChinese / toStringArray / escapeRegex / encodeURI /
 *   normalizeFileName / escapeForJs / parseIpsFromString / quoteReplacementJs。
 *
 * 平台边界（档 4 替身，可证/失效范围见 docs/known-deviations.md 与 cases/utils-u4-* README）：
 *  - android.icu.text.Collator(ULocale.SIMPLIFIED_CHINESE) → Intl.Collator('zh-Hans-CN')（同
 *    data/repository/BookshelfRepositoryImpl 既有 C 类偏差；等价证据 cases/cn-compare-golden）；
 *  - android.text.Editable → 最小 Editable 类（仅 toString()；失效：Spannable/可变编辑面）；
 *  - android.net.Uri + androidx.core.net.toUri + java.io.File → parseToUri 返回字符串
 *    （isUri 原样返回，否则 'file://' + 路径；失效：Android URI 编码/相对路径绝对化）；
 *  - java.net.InetAddress.getByName → 只接受 IPv4 字面量（失效：DNS 域名解析、IPv6、
 *    Java 对数字的多种简写；hostname 在替身里按解析失败过滤）；
 *  - Kotlin String.trim/isBlank → utils/kt/KtText.ets 的 ktTrim/ktIsBlank（全仓 canonical）。
 */
import { ktTrim, ktIsBlank } from './kt/KtText';
import { utf8Encode } from './Charsets';

const CHINESE_CHAR_REGEX: RegExp = new RegExp('[\\u4e00-\\u9fa5]');
const DATA_URI_REGEX: RegExp = new RegExp('^data:.*?;base64,(.*)$');
const FALSE_LIKE_REGEX: RegExp = new RegExp('^(?:false|no|not|0|0.0)$', 'i');
const ENCODE_HEX_UPPER: string = '0123456789ABCDEF';
const ENCODE_QUERY_SAFE: string = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_.-~!$&'()*+,;=:@/?";
const REGEX_SPECIAL_CHARS: string = '{}()[].+*?^$\\|';
const FILE_NAME_RESERVED: string = '\\/:*?"<>|';

/** 上游 String?.safeTrim() */
export function safeTrim(value: string | null): string | null {
  if (value === null || ktIsBlank(value)) {
    return null;
  }
  return ktTrim(value);
}

/** 上游 String?.isContentScheme()：content:// 前缀，区分大小写 */
export function isContentScheme(value: string | null): boolean {
  return value !== null && value.startsWith('content://');
}

/** android.text.Editable 的最小替身：只承载 toString()（见文件头替身边界） */
export class Editable {
  private readonly text: string;

  constructor(text: string) {
    this.text = text;
  }

  toString(): string {
    return this.text;
  }
}

/** 上游 String.toEditable() = Editable.Factory.getInstance().newEditable(this) */
export function toEditable(value: string): Editable {
  return new Editable(value);
}

/** 上游 String.parseToUri()：isUri 原样；否则 Uri.fromFile(File(this))（字符串替身） */
export function parseToUri(value: string): string {
  if (isUri(value)) {
    return value;
  }
  const fileScheme: string = 'file://';
  return fileScheme + value;
}

/** Kotlin String.startsWith(prefix, ignoreCase = true)（ASCII 前缀按码元大小写折叠） */
function startsWithIgnoreCase(value: string, prefix: string): boolean {
  if (value.length < prefix.length) {
    return false;
  }
  for (let i: number = 0; i < prefix.length; i++) {
    const a: number = value.charCodeAt(i);
    const b: number = prefix.charCodeAt(i);
    const ua: number = a >= 97 && a <= 122 ? a - 32 : a;
    const ub: number = b >= 97 && b <= 122 ? b - 32 : b;
    if (ua !== ub) {
      return false;
    }
  }
  return true;
}

/** 上游 String?.isUri()：file://（忽略大小写）或 content scheme */
export function isUri(value: string | null): boolean {
  if (value === null) {
    return false;
  }
  return startsWithIgnoreCase(value, 'file://') || isContentScheme(value);
}

/** 上游 String?.isAbsUrl()：http:// 或 https://（忽略大小写） */
export function isAbsUrl(value: string | null): boolean {
  if (value === null) {
    return false;
  }
  return startsWithIgnoreCase(value, 'http://') || startsWithIgnoreCase(value, 'https://');
}

/** 上游 String?.isDataUrl()：AppPattern.dataUriRegex.matches(it)（整串） */
export function isDataUrl(value: string | null): boolean {
  if (value === null) {
    return false;
  }
  return DATA_URI_REGEX.test(value);
}

/** 上游 String?.isJson()：trim 后 {..} 或 [..] */
export function isJson(value: string | null): boolean {
  if (value === null) {
    return false;
  }
  const str: string = ktTrim(value);
  return (str.startsWith('{') && str.endsWith('}')) || (str.startsWith('[') && str.endsWith(']'));
}

/** 上游 String?.isJsonObject()：trim 后 { 开头 } 结尾 */
export function isJsonObject(value: string | null): boolean {
  if (value === null) {
    return false;
  }
  const str: string = ktTrim(value);
  return str.startsWith('{') && str.endsWith('}');
}

/** 上游 String?.isJsonArray()：trim 后 [ 开头 ] 结尾 */
export function isJsonArray(value: string | null): boolean {
  if (value === null) {
    return false;
  }
  const str: string = ktTrim(value);
  return str.startsWith('[') && str.endsWith(']');
}

/** 上游 String?.isXml()：trim 后 < 开头 > 结尾 */
export function isXml(value: string | null): boolean {
  if (value === null) {
    return false;
  }
  const str: string = ktTrim(value);
  return str.startsWith('<') && str.endsWith('>');
}

/** 上游 String?.isTrue(nullIsTrue = false) */
export function isTrue(value: string | null, nullIsTrue: boolean = false): boolean {
  if (value === null || ktIsBlank(value) || value === 'null') {
    return nullIsTrue;
  }
  return !FALSE_LIKE_REGEX.test(ktTrim(value));
}

/** 上游 String.isHex()：空串为 true（Kotlin all {} 语义） */
export function isHex(value: string): boolean {
  for (let i: number = 0; i < value.length; i++) {
    const c: number = value.charCodeAt(i);
    if (!((c >= 48 && c <= 57) || (c >= 65 && c <= 70) || (c >= 97 && c <= 102))) {
      return false;
    }
  }
  return true;
}

/** Kotlin split 的字面量切分：limit=0 不限；limit>0 最多 limit 段（剩余进末段）；保留尾部空串 */
function splitByLiteral(value: string, delimiters: string[], limit: number): string[] {
  if (limit < 0) {
    throw new Error('IllegalArgumentException: Limit must be non-negative, but was ' + String(limit));
  }
  if (limit === 1) {
    return [value];
  }
  // Kotlin: 单分隔符为空串时按 char 切分（结果含首尾空串）
  if (delimiters.length === 1 && delimiters[0].length === 0) {
    const chars: string[] = [''];
    for (let i: number = 0; i < value.length; i++) {
      chars.push(value.charAt(i));
    }
    chars.push('');
    return chars;
  }
  const parts: string[] = [];
  let start: number = 0;
  while (true) {
    if (limit > 0 && parts.length === limit - 1) {
      parts.push(value.substring(start));
      break;
    }
    let best: number = -1;
    let bestLen: number = 0;
    for (let i: number = 0; i < delimiters.length; i++) {
      const d: string = delimiters[i];
      if (d.length === 0) {
        continue;
      }
      const idx: number = value.indexOf(d, start);
      if (idx >= 0 && (best < 0 || idx < best)) {
        best = idx;
        bestLen = d.length;
      }
    }
    if (best < 0) {
      parts.push(value.substring(start));
      break;
    }
    parts.push(value.substring(start, best));
    start = best + bestLen;
  }
  return parts;
}

/** 上游 String.splitNotBlank(vararg delimiter: String, limit: Int = 0) */
export function splitNotBlank(value: string, delimiter: string | string[], limit: number = 0): string[] {
  const delimiters: string[] = typeof delimiter === 'string' ? [delimiter] : delimiter;
  const parts: string[] = splitByLiteral(value, delimiters, limit);
  const out: string[] = [];
  for (let i: number = 0; i < parts.length; i++) {
    const trimmed: string = ktTrim(parts[i]);
    if (!ktIsBlank(trimmed)) {
      out.push(trimmed);
    }
  }
  return out;
}

/** 上游 String.splitNotBlank(regex: Regex, limit: Int = 0)（ArkTS 无重载 → 拆名） */
export function splitNotBlankRegex(value: string, regex: RegExp, limit: number = 0): string[] {
  if (limit < 0) {
    throw new Error('IllegalArgumentException: Limit must be non-negative, but was ' + String(limit));
  }
  const parts: string[] = [];
  if (limit === 1) {
    parts.push(value);
  } else {
    const flags: string = regex.flags.indexOf('g') >= 0 ? regex.flags : regex.flags + 'g';
    const re: RegExp = new RegExp(regex.source, flags);
    let lastEnd: number = 0;
    let match: RegExpExecArray | null = re.exec(value);
    while (match !== null) {
      if (limit > 0 && parts.length === limit - 1) {
        break;
      }
      parts.push(value.substring(lastEnd, match.index));
      if (match[0].length === 0) {
        re.lastIndex++;
      }
      lastEnd = match.index + match[0].length;
      if (limit > 0 && parts.length === limit - 1) {
        break;
      }
      match = re.exec(value);
    }
    parts.push(value.substring(lastEnd));
  }
  const out: string[] = [];
  for (let i: number = 0; i < parts.length; i++) {
    const trimmed: string = ktTrim(parts[i]);
    if (!ktIsBlank(trimmed)) {
      out.push(trimmed);
    }
  }
  return out;
}

const ZH_COLLATOR: Intl.Collator | null = new Intl.Collator('zh-Hans-CN');

/** 上游 String.cnCompare(other: String)：ICU zh Collator 比较（C 类偏差登记，见文件头） */
export function cnCompare(left: string, right: string): number {
  const collator: Intl.Collator | null = ZH_COLLATOR;
  if (collator !== null) {
    return collator.compare(left, right);
  }
  return left < right ? -1 : (left > right ? 1 : 0);
}

/** 上游 String?.memorySize()：null → 0；否则 40 + 2 * length（UTF-16 code unit） */
export function memorySize(value: string | null): number {
  if (value === null) {
    return 0;
  }
  return 40 + 2 * value.length;
}

/** 上游 String.isChinese()：含 [\u4e00-\u9fa5] */
export function isChinese(value: string): boolean {
  return CHINESE_CHAR_REGEX.test(value);
}

function codePointCountOf(text: string): number {
  let count: number = 0;
  let i: number = 0;
  while (i < text.length) {
    const c: number = text.charCodeAt(i);
    if (c >= 0xd800 && c <= 0xdbff && i + 1 < text.length) {
      const d: number = text.charCodeAt(i + 1);
      if (d >= 0xdc00 && d <= 0xdfff) {
        count++;
        i += 2;
        continue;
      }
    }
    count++;
    i++;
  }
  return count;
}

function offsetByCodePointsOf(text: string, index: number, offset: number): number {
  let i: number = index;
  if (offset <= 0) {
    return i;
  }
  for (let n: number = 0; n < offset; n++) {
    if (i >= text.length) {
      throw new Error('IndexOutOfBoundsException');
    }
    const c: number = text.charCodeAt(i);
    if (c >= 0xd800 && c <= 0xdbff && i + 1 < text.length) {
      const d: number = text.charCodeAt(i + 1);
      if (d >= 0xdc00 && d <= 0xdfff) {
        i += 2;
        continue;
      }
    }
    i++;
  }
  return i;
}

/** 上游 CharSequence.toStringArray()：按 code point 拆分（含 emoji）；异常回退 split("") */
export function toStringArray(value: string): string[] {
  let codePointIndex: number = 0;
  try {
    const count: number = codePointCountOf(value);
    const out: string[] = [];
    for (let i: number = 0; i < count; i++) {
      const start: number = codePointIndex;
      codePointIndex = offsetByCodePointsOf(value, start, 1);
      out.push(value.substring(start, codePointIndex));
    }
    return out;
  } catch (err) {
    const fallback: string[] = [''];
    for (let i: number = 0; i < value.length; i++) {
      fallback.push(value.charAt(i));
    }
    fallback.push('');
    return fallback;
  }
}

/** 上游 String.escapeRegex()：AppPattern.regexCharRegex 命中字符前加反斜杠 */
export function escapeRegex(value: string): string {
  let out: string = '';
  for (let i: number = 0; i < value.length; i++) {
    const ch: string = value.charAt(i);
    if (REGEX_SPECIAL_CHARS.indexOf(ch) >= 0) {
      out += '\\';
    }
    out += ch;
  }
  return out;
}

/** 上游 String.encodeURI()：安全字符直出；其余按 UTF-8 字节 %XX 大写（孤立代理项 → %3F） */
export function encodeURI(value: string): string {
  let out: string = '';
  for (let i: number = 0; i < value.length; i++) {
    const ch: string = value.charAt(i);
    const code: number = value.charCodeAt(i);
    if (code < 128 && ENCODE_QUERY_SAFE.indexOf(ch) >= 0) {
      out += ch;
    } else {
      const bytes: Uint8Array = utf8Encode(ch);
      for (let j: number = 0; j < bytes.length; j++) {
        const v: number = bytes[j] & 0xff;
        out += '%' + ENCODE_HEX_UPPER.charAt(v >>> 4) + ENCODE_HEX_UPPER.charAt(v & 0x0f);
      }
    }
  }
  return out;
}

/** 上游 String.normalizeFileName()：AppPattern.fileNameRegex2 [\\/:*?"<>|] → '_' */
export function normalizeFileName(value: string): string {
  let out: string = '';
  for (let i: number = 0; i < value.length; i++) {
    const ch: string = value.charAt(i);
    out += FILE_NAME_RESERVED.indexOf(ch) >= 0 ? '_' : ch;
  }
  return out;
}

/** 上游 String.escapeForJs()：反斜杠/引号/换行/制表/U+2028/U+2029 转义（顺序与上游一致） */
export function escapeForJs(value: string): string {
  let out: string = '';
  for (let i: number = 0; i < value.length; i++) {
    const ch: string = value.charAt(i);
    const code: number = value.charCodeAt(i);
    if (ch === '\\') {
      out += '\\\\';
    } else if (ch === '"') {
      out += '\\"';
    } else if (ch === "'") {
      out += "\\'";
    } else if (code === 0x0a) {
      out += '\\n';
    } else if (code === 0x0d) {
      out += '\\r';
    } else if (code === 0x09) {
      out += '\\t';
    } else if (code === 0x2028) {
      out += '\\u2028';
    } else if (code === 0x2029) {
      out += '\\u2029';
    } else {
      out += ch;
    }
  }
  return out;
}

/** IPv4 字面量校验（0-255 四段十进制）；非字面量一律视为解析失败（InetAddress 替身边界） */
function parseIpv4Literal(token: string): string | null {
  const parts: string[] = token.split('.');
  if (parts.length !== 4) {
    return null;
  }
  const out: string[] = [];
  for (let i: number = 0; i < 4; i++) {
    const part: string = parts[i];
    if (!/^[0-9]{1,3}$/.test(part)) {
      return null;
    }
    const value: number = Number(part);
    if (value > 255) {
      return null;
    }
    out.push(String(value));
  }
  return out.join('.');
}

/** 上游 String.parseIpsFromString()：逗号切、trim、去空、逐个解析，全失败返回 null（替身边界见文件头） */
export function parseIpsFromString(value: string): string[] | null {
  const tokens: string[] = value.split(',');
  const out: string[] = [];
  for (let i: number = 0; i < tokens.length; i++) {
    const token: string = ktTrim(tokens[i]);
    if (token.length === 0) {
      continue;
    }
    const parsed: string | null = parseIpv4Literal(token);
    if (parsed !== null) {
      out.push(parsed);
    }
  }
  return out.length > 0 ? out : null;
}

/** 上游 String.quoteReplacementJs()：含反斜杠时逐个翻倍，否则原样 */
export function quoteReplacementJs(value: string): string {
  if (value.indexOf('\\') < 0) {
    return value;
  }
  let out: string = '';
  for (let i: number = 0; i < value.length; i++) {
    const ch: string = value.charAt(i);
    out += ch === '\\' ? '\\\\' : ch;
  }
  return out;
}
