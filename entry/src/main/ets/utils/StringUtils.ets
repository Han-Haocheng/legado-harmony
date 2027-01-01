/**
 * 上游 utils/StringUtils.kt（388 行）1:1 落地：`object StringUtils` 的静态工具集。
 *
 * 逐方法对应：dateConvert / formatFriendlyDate / toFirstCapital / halfToFull / fullToHalf /
 *   chineseNumToInt / stringToInt / isContainNumber / isNumeric /
 *   wordCountFormat(Int) / wordCountFormat(String?)（ArkTS 无重载 → wordCountFormatText）/
 *   trim / repeat / removeUTFCharacters / compress / unCompress。
 *
 * 平台边界（档 4 替身）：
 *  - android.text.TextUtils.isEmpty(s) → s === null || s.length === 0（isTextEmpty）；
 *  - android.util.Base64（NO_WRAP / DEFAULT）→ utils/EncoderUtils.ets 的 canonical 实现；
 *  - java.text.SimpleDateFormat / java.util.Calendar → 本文件内 SimpleDateFormat / CalendarInstance
 *    （只实现本文件调用点用到的 yyyy/MM/dd/HH/mm/ss 与 HOUR 12 小时制）；
 *  - java.time.LocalDate / ChronoUnit.DAYS → localEpochDay（本地日历日序）；
 *  - java.util.zip.GZIPOutputStream / GZIPInputStream → GZIP 头写入 + help/http/Zlib.ets 的 gunzip；
 *    上游 compress 在 finish/close 之前就取 ByteArrayOutputStream（只拿到 10 字节 gzip 头）——照抄，
 *    unCompress 对压缩结果必失败（见 case README）。
 *  - ByteArray/ByteArrayOutputStream → Uint8Array / ByteSink；Result<String> → StringResult。
 * UTF-8 编解码复用 utils/Charsets.ets 的 canonical。
 */
import { utf8Encode, forName } from './Charsets';
import { EncoderUtils, BASE64_DEFAULT, BASE64_NO_WRAP } from './EncoderUtils';
import { gunzip } from '../help/http/Zlib';

export const HOUR_OF_DAY: number = 24;
export const DAY_OF_YESTERDAY: number = 2;
export const TIME_UNIT: number = 60;

const SINGLE_CHINESE_DIGIT: RegExp = new RegExp('^[〇零一二三四五六七八九壹贰叁肆伍陆柒捌玖]$');
const NUMBER_REGEX: RegExp = new RegExp('[0-9]+');
const NUMERIC_REGEX: RegExp = new RegExp('^-?[0-9]+$');
const UNICODE_REGEX: RegExp = new RegExp('\\\\u([0-9a-fA-F]{4})', 'g');
// Kotlin Regex("\\s+") 的 \s 是 ASCII 空白集（Java 默认不开 UNICODE_CHARACTER_CLASS），显式展开。
const WHITESPACE_RUN: RegExp = new RegExp('[ \\t\\n\\u000B\\f\\r]+', 'g');
const GZIP_HEADER: Uint8Array = new Uint8Array([0x1f, 0x8b, 0x08, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xff]);

const CHN_MAP: Map<string, number> = buildChnMap();

function buildChnMap(): Map<string, number> {
  const map: Map<string, number> = new Map<string, number>();
  let cnStr: string = '零一二三四五六七八九十';
  for (let i: number = 0; i <= 10; i++) {
    map.set(cnStr.substring(i, i + 1), i);
  }
  cnStr = '〇壹贰叁肆伍陆柒捌玖拾';
  for (let i: number = 0; i <= 10; i++) {
    map.set(cnStr.substring(i, i + 1), i);
  }
  map.set('两', 2);
  map.set('百', 100);
  map.set('佰', 100);
  map.set('千', 1000);
  map.set('仟', 1000);
  map.set('万', 10000);
  map.set('亿', 100000000);
  return map;
}

/** Kotlin ChnMap[ch]!! —— 缺键抛 NPE，被 runCatching 吞成 -1。 */
function requireChnValue(ch: string): number {
  const value: number | undefined = CHN_MAP.get(ch);
  if (value === undefined) {
    throw new Error('NullPointerException: ChnMap[' + ch + ']');
  }
  return value;
}

function hexToNumber(body: string): number {
  let value: number = 0;
  for (let i: number = 0; i < body.length; i++) {
    value = value * 16 + hexDigit(body.charCodeAt(i));
  }
  return value;
}

function hexDigit(code: number): number {
  if (code >= 48 && code <= 57) {
    return code - 48;
  }
  if (code >= 97 && code <= 102) {
    return code - 87;
  }
  return code - 55;
}

/** java.lang.Integer.parseInt 的等价物：严格十进制/十六进制、32 位范围，越界/非法抛 NumberFormatException。 */
function parseIntStrict(text: string, radix: number): number {
  const digits: string = radix === 16 ? '[0-9a-fA-F]+' : '[0-9]+';
  const pattern: RegExp = new RegExp('^[+-]?' + digits + '$');
  const matched: RegExpExecArray | null = pattern.exec(text);
  if (matched === null || matched[0].length !== text.length) {
    throw new Error('NumberFormatException: ' + text);
  }
  const negative: boolean = text.substring(0, 1) === '-';
  const body: string = text.replace(new RegExp('^[+-]'), '');
  const magnitude: number = radix === 16 ? hexToNumber(body) : Number(body);
  const signed: number = negative ? -magnitude : magnitude;
  if (signed > 2147483647 || signed < -2147483648) {
    throw new Error('NumberFormatException: out of int range');
  }
  return signed | 0;
}

/** Kotlin Result<String> 的最小 1:1 对应（StringUtils.compress/unCompress 返回它）。 */
export class StringResult {
  private readonly okFlag: boolean;
  private readonly valueText: string;
  private readonly errorText: string;

  private constructor(okFlag: boolean, valueText: string, errorText: string) {
    this.okFlag = okFlag;
    this.valueText = valueText;
    this.errorText = errorText;
  }

  static success(valueText: string): StringResult {
    return new StringResult(true, valueText, '');
  }

  static failure(errorText: string): StringResult {
    return new StringResult(false, '', errorText);
  }

  isSuccess(): boolean {
    return this.okFlag;
  }

  isFailure(): boolean {
    return !this.okFlag;
  }

  getOrThrow(): string {
    if (!this.okFlag) {
      throw new Error(this.errorText);
    }
    return this.valueText;
  }

  getOrDefault(fallback: string): string {
    return this.okFlag ? this.valueText : fallback;
  }

  fold(onSuccess: (value: string) => string, onFailure: (error: string) => string): string {
    return this.okFlag ? onSuccess(this.valueText) : onFailure(this.errorText);
  }

  toString(): string {
    return this.okFlag ? 'Success(' + this.valueText + ')' : 'Failure(' + this.errorText + ')';
  }
}

/** java.io.ByteArrayOutputStream 的最小等价（只用到 write / toByteArray / close）。 */
class ByteSink {
  private chunks: Uint8Array[] = [];
  private closed: boolean = false;

  write(bytes: Uint8Array): void {
    this.chunks.push(bytes);
  }

  toByteArray(): Uint8Array {
    let total: number = 0;
    for (let i: number = 0; i < this.chunks.length; i++) {
      total += this.chunks[i].length;
    }
    const out: Uint8Array = new Uint8Array(total);
    let offset: number = 0;
    for (let i: number = 0; i < this.chunks.length; i++) {
      out.set(this.chunks[i], offset);
      offset += this.chunks[i].length;
    }
    return out;
  }

  close(): void {
    this.closed = true;
    this.chunks = [];
  }

  isClosed(): boolean {
    return this.closed;
  }
}

/** java.util.zip.GZIPOutputStream 的最小替身：构造即写 10 字节 gzip 头。 */
class GzipWriter {
  constructor(sink: ByteSink) {
    sink.write(GZIP_HEADER);
  }

  write(bytes: Uint8Array): void {
    // 上游 GZIPOutputStream.write 把数据交给 Deflater；compress 在 close 之前取字节，故此处无可观察输出。
  }

  close(): void {
    // 上游 close() 才写 trailer；compress 已先取走 ByteArrayOutputStream。
  }
}

function utf8Decode(bytes: Uint8Array): string {
  return forName('UTF-8').decode(bytes);
}

/** java.text.SimpleDateFormat 的最小等价：支持 yyyy / MM / dd / HH / mm / ss 与 lenient 解析。 */
class SimpleDateFormat {
  private readonly pattern: string;

  constructor(pattern: string) {
    this.pattern = pattern;
  }

  parse(source: string): Date | null {
    const spec: string[] = tokenizePattern(this.pattern);
    let regexText: string = '';
    const order: string[] = [];
    for (let i: number = 0; i < spec.length; i++) {
      const token: string = spec[i];
      if (token === 'yyyy') {
        regexText += '([0-9]{1,4})';
        order.push(token);
      } else if (token === 'MM' || token === 'dd' || token === 'HH' || token === 'mm' || token === 'ss') {
        regexText += '([0-9]{1,2})';
        order.push(token);
      } else {
        regexText += escapeRegex(token);
      }
    }
    const match: RegExpExecArray | null = new RegExp(regexText).exec(source);
    if (match === null) {
      return null;
    }
    let year: number = 1970;
    let month: number = 1;
    let day: number = 1;
    let hour: number = 0;
    let minute: number = 0;
    let second: number = 0;
    for (let i: number = 0; i < order.length; i++) {
      const value: number = Number(match[i + 1]);
      if (order[i] === 'yyyy') {
        year = value;
      } else if (order[i] === 'MM') {
        month = value;
      } else if (order[i] === 'dd') {
        day = value;
      } else if (order[i] === 'HH') {
        hour = value;
      } else if (order[i] === 'mm') {
        minute = value;
      } else {
        second = value;
      }
    }
    const parsed: Date = new Date(year, month - 1, day, hour, minute, second);
    if (year >= 0 && year < 100) {
      parsed.setFullYear(year);
    }
    if (isNaN(parsed.getTime())) {
      return null;
    }
    return parsed;
  }

  format(date: Date): string {
    const spec: string[] = tokenizePattern(this.pattern);
    let out: string = '';
    for (let i: number = 0; i < spec.length; i++) {
      const token: string = spec[i];
      if (token === 'yyyy') {
        out += padLeft(date.getFullYear().toString(), 4);
      } else if (token === 'MM') {
        out += padLeft((date.getMonth() + 1).toString(), 2);
      } else if (token === 'dd') {
        out += padLeft(date.getDate().toString(), 2);
      } else if (token === 'HH') {
        out += padLeft(date.getHours().toString(), 2);
      } else if (token === 'mm') {
        out += padLeft(date.getMinutes().toString(), 2);
      } else if (token === 'ss') {
        out += padLeft(date.getSeconds().toString(), 2);
      } else {
        out += token;
      }
    }
    return out;
  }
}

function tokenizePattern(pattern: string): string[] {
  const tokens: string[] = [];
  let i: number = 0;
  while (i < pattern.length) {
    const ch: string = pattern.substring(i, i + 1);
    if ('yMdHms'.indexOf(ch) < 0) {
      tokens.push(ch);
      i++;
      continue;
    }
    let run: number = 1;
    while (i + run < pattern.length && pattern.substring(i + run, i + run + 1) === ch) {
      run++;
    }
    tokens.push(joinRepeat(ch, run));
    i += run;
  }
  return tokens;
}

function joinRepeat(ch: string, run: number): string {
  let out: string = '';
  for (let i: number = 0; i < run; i++) {
    out += ch;
  }
  return out;
}

function escapeRegex(text: string): string {
  let out: string = '';
  for (let i: number = 0; i < text.length; i++) {
    const ch: string = text.charAt(i);
    if ('\\^$.|?*+()[]{}'.indexOf(ch) >= 0) {
      out += '\\' + ch;
    } else {
      out += ch;
    }
  }
  return out;
}

function padLeft(text: string, width: number): string {
  let out: string = text;
  while (out.length < width) {
    out = '0' + out;
  }
  return out;
}

/** java.util.Calendar（只用到 get(Calendar.HOUR) 与 timeInMillis）。 */
class CalendarInstance {
  private millis: number = Date.now();

  getTimeInMillis(): number {
    return this.millis;
  }

  setTime(date: Date): void {
    this.millis = date.getTime();
  }

  /** Calendar.HOUR：12 小时制（0..11）。 */
  getHour12(): number {
    return new Date(this.millis).getHours() % 12;
  }
}

function isTextEmpty(text: string | null): boolean {
  return text === null || text.length === 0;
}

/** java.time.LocalDate 的日序（按本地日历字段取日序，抵消时区差异）。 */
function localEpochDay(date: Date): number {
  return Math.floor(Date.UTC(date.getFullYear(), date.getMonth(), date.getDate()) / 86400000);
}

/** DecimalFormat("#.#")：最多 1 位小数、HALF_EVEN、无分组、locale 无关。 */
function formatOneDecimal(value: number): string {
  const scaledFour: number = value * 4;
  if (Number.isInteger(scaledFour) && Math.abs(scaledFour % 2) === 1) {
    // 恰为十进制的 .25 / .75 边界：DecimalFormat 默认 HALF_EVEN（.25 舍、.75 入）。
    const floorScaled: number = Math.floor(value * 10);
    const evenScaled: number = floorScaled % 2 === 0 ? floorScaled : floorScaled + 1;
    return renderOneDecimal(evenScaled);
  }
  const text: string = value.toFixed(1);
  return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
}

function renderOneDecimal(scaled: number): string {
  const intPart: number = Math.trunc(scaled / 10);
  const frac: number = scaled - intPart * 10;
  if (frac === 0) {
    return intPart.toString();
  }
  return intPart.toString() + '.' + frac.toString();
}

export class StringUtils {
  /** 将日期转换成昨天、今天、明天（StringUtils.kt:60）。 */
  static dateConvert(source: string, pattern: string): string {
    const format: SimpleDateFormat = new SimpleDateFormat(pattern);
    const calendar: CalendarInstance = new CalendarInstance();
    try {
      const date: Date | null = format.parse(source);
      if (date === null) {
        return '';
      }
      const curTime: number = calendar.getTimeInMillis();
      calendar.setTime(date);
      const difSec: number = Math.abs(Math.trunc((curTime - date.getTime()) / 1000));
      const difMin: number = Math.trunc(difSec / 60);
      const difHour: number = Math.trunc(difMin / 60);
      const difDate: number = Math.trunc(difHour / 60);
      const oldHour: number = calendar.getHour12();
      if (oldHour === 0) {
        if (difDate === 0) {
          return '今天';
        }
        if (difDate < DAY_OF_YESTERDAY) {
          return '昨天';
        }
        return new SimpleDateFormat('yyyy-MM-dd').format(date);
      }
      if (difSec < TIME_UNIT) {
        return difSec.toString() + '秒前';
      }
      if (difMin < TIME_UNIT) {
        return difMin.toString() + '分钟前';
      }
      if (difHour < HOUR_OF_DAY) {
        return difHour.toString() + '小时前';
      }
      if (difDate < DAY_OF_YESTERDAY) {
        return '昨天';
      }
      return new SimpleDateFormat('yyyy-MM-dd').format(date);
    } catch (error) {
      // 上游 onFailure { it.printOnDebug() }
    }
    return '';
  }

  /** 将日期字符串转换为今天/昨天/N 天前或标准日期格式（StringUtils.kt:109）。 */
  static formatFriendlyDate(dateString: string, pattern: string = 'yyyy-MM-dd'): string {
    try {
      const format: SimpleDateFormat = new SimpleDateFormat(pattern);
      const date: Date | null = format.parse(dateString);
      if (date === null) {
        return dateString;
      }
      const inputEpochDay: number = localEpochDay(date);
      const todayEpochDay: number = localEpochDay(new Date());
      const daysBetween: number = todayEpochDay - inputEpochDay;
      if (daysBetween === 0) {
        return '今天';
      }
      if (daysBetween === 1) {
        return '昨天';
      }
      if (daysBetween >= 2 && daysBetween <= 5) {
        return daysBetween.toString() + '天前';
      }
      return dateString;
    } catch (error) {
      return dateString;
    }
  }

  /** 首字母大写（StringUtils.kt:132）。 */
  static toFirstCapital(str: string): string {
    if (str.length === 0) {
      throw new RangeError('StringIndexOutOfBoundsException: begin 0, end 1, length 0');
    }
    return str.substring(0, 1).toUpperCase() + str.substring(1);
  }

  /** 将文本中的半角字符转换成全角字符（StringUtils.kt:139）。 */
  static halfToFull(input: string): string {
    let out: string = '';
    for (let i: number = 0; i < input.length; i++) {
      const code: number = input.charCodeAt(i);
      if (code === 32) {
        out += String.fromCharCode(12288);
        continue;
      }
      if (code >= 33 && code <= 126) {
        out += String.fromCharCode(code + 65248);
        continue;
      }
      out += input.charAt(i);
    }
    return out;
  }

  /** 字符串全角转换为半角（StringUtils.kt:162）。 */
  static fullToHalf(input: string): string {
    let out: string = '';
    for (let i: number = 0; i < input.length; i++) {
      const code: number = input.charCodeAt(i);
      if (code === 12288) {
        out += String.fromCharCode(32);
        continue;
      }
      if (code >= 65281 && code <= 65374) {
        out += String.fromCharCode(code - 65248);
        continue;
      }
      out += input.charAt(i);
    }
    return out;
  }

  /** 中文大写数字转数字（StringUtils.kt:181）。 */
  static chineseNumToInt(chNum: string): number {
    let result: number = 0;
    let tmp: number = 0;
    let billion: number = 0;
    const cn: string[] = [];
    for (let k: number = 0; k < chNum.length; k++) {
      cn.push(chNum.substring(k, k + 1));
    }
    if (cn.length > 1 && SINGLE_CHINESE_DIGIT.test(chNum)) {
      let digits: string = '';
      for (let i: number = 0; i < cn.length; i++) {
        digits += String.fromCharCode(48 + requireChnValue(cn[i]));
      }
      return parseIntStrict(digits, 10);
    }
    try {
      for (let i: number = 0; i < cn.length; i++) {
        const tmpNum: number = requireChnValue(cn[i]);
        if (tmpNum === 100000000) {
          result = (result + tmp) | 0;
          result = Math.imul(result, tmpNum) | 0;
          billion = (Math.imul(billion, 100000000) + result) | 0;
          result = 0;
          tmp = 0;
        } else if (tmpNum === 10000) {
          result = (result + tmp) | 0;
          result = Math.imul(result, tmpNum) | 0;
          tmp = 0;
        } else if (tmpNum >= 10) {
          if (tmp === 0) {
            tmp = 1;
          }
          result = (result + Math.imul(tmpNum, tmp)) | 0;
          tmp = 0;
        } else {
          if (i >= 2 && i === cn.length - 1 && requireChnValue(cn[i - 1]) > 10) {
            tmp = Math.trunc(Math.imul(tmpNum, requireChnValue(cn[i - 1])) / 10) | 0;
          } else {
            tmp = (Math.imul(tmp, 10) + tmpNum) | 0;
          }
        }
      }
      result = (result + tmp + billion) | 0;
      return result;
    } catch (error) {
      return -1;
    }
  }

  /** 字符串转数字（StringUtils.kt:237）。 */
  static stringToInt(str: string | null): number {
    if (str !== null) {
      const num: string = StringUtils.fullToHalf(str).replace(WHITESPACE_RUN, '');
      try {
        return parseIntStrict(num, 10);
      } catch (error) {
        return StringUtils.chineseNumToInt(num);
      }
    }
    return -1;
  }

  /** 是否包含数字（StringUtils.kt:252）。 */
  static isContainNumber(company: string): boolean {
    return NUMBER_REGEX.test(company);
  }

  /** 是否数字（StringUtils.kt:259）：Kotlin Regex.matches 全串匹配，JS $ 不吃尾部换行，显式比长度。 */
  static isNumeric(str: string): boolean {
    const matched: RegExpExecArray | null = NUMERIC_REGEX.exec(str);
    return matched !== null && matched[0].length === str.length;
  }

  /** wordCountFormat(words: Int)（StringUtils.kt:264）。 */
  static wordCountFormat(words: number): string {
    let wordsS: string = '';
    if (words > 0) {
      if (words > 10000) {
        // words * 1.0f / 10000f.toDouble()：先落 Float（Math.fround），再除 Double。
        wordsS = formatOneDecimal(Math.fround(words) / 10000.0) + '万字';
      } else {
        wordsS = (words | 0).toString() + '字';
      }
    }
    return wordsS;
  }

  /** wordCountFormat(wc: String?)（StringUtils.kt:282）：ArkTS 无重载，改名 wordCountFormatText。 */
  static wordCountFormatText(wc: string | null): string {
    if (wc === null) {
      return '';
    }
    let wordsS: string = '';
    if (StringUtils.isNumeric(wc)) {
      const words: number = parseIntStrict(wc, 10);
      if (words > 0) {
        if (words > 10000) {
          wordsS = formatOneDecimal(Math.fround(words) / 10000.0) + '万字';
        } else {
          wordsS = words.toString() + '字';
        }
      }
    } else {
      wordsS = wc;
    }
    return wordsS;
  }

  /** 移除字符串首尾空字符（StringUtils.kt:298）：ASCII <= 0x20 与全角空格。 */
  static trim(s: string | null): string {
    if (isTextEmpty(s)) {
      return '';
    }
    const text: string = s as string;
    let start: number = 0;
    const len: number = text.length;
    let end: number = len - 1;
    while (start < end && (text.charCodeAt(start) <= 0x20 || text.substring(start, start + 1) === '　')) {
      ++start;
    }
    while (start < end && (text.charCodeAt(end) <= 0x20 || text.substring(end, end + 1) === '　')) {
      --end;
    }
    ++end;
    return (start > 0 || end < len) ? text.substring(start, end) : text;
  }

  /** 重复字符串（StringUtils.kt:316）。 */
  static repeat(str: string, n: number): string {
    let out: string = '';
    for (let i: number = 0; i < n; i++) {
      out += str;
    }
    return out;
  }

  /** 移除 UTF 头（StringUtils.kt:327）：把 \\uXXXX 还原成字符。 */
  static removeUTFCharacters(data: string | null): string | null {
    if (data === null) {
      return null;
    }
    let out: string = '';
    let last: number = 0;
    UNICODE_REGEX.lastIndex = 0;
    let match: RegExpExecArray | null = UNICODE_REGEX.exec(data);
    while (match !== null) {
      out += data.substring(last, match.index);
      out += String.fromCharCode(parseIntStrict(match[1], 16));
      last = match.index + match[0].length;
      match = UNICODE_REGEX.exec(data);
    }
    out += data.substring(last);
    return out;
  }

  /** 压缩字符串（StringUtils.kt:337）。上游在 finish/close 之前取输出流：只能拿到 10 字节 gzip 头（照抄）。 */
  static compress(str: string): StringResult {
    if (str.length === 0) {
      return StringResult.success(str);
    }
    const out: ByteSink = new ByteSink();
    let gzip: GzipWriter | null = null;
    try {
      gzip = new GzipWriter(out);
      gzip.write(utf8Encode(str));
      return StringResult.success(EncoderUtils.base64Encode(out.toByteArray(), BASE64_NO_WRAP));
    } catch (error) {
      return StringResult.failure('IOException: ' + String(error));
    } finally {
      if (gzip !== null) {
        try {
          gzip.close();
        } catch (closeError) {
        }
      }
      try {
        out.close();
      } catch (closeError) {
      }
    }
  }

  /** 解压字符串（StringUtils.kt:363）：Base64(NO_WRAP) 解码 → GZIPInputStream 解压 → UTF-8。 */
  static unCompress(str: string): StringResult {
    const outputStream: ByteSink = new ByteSink();
    try {
      const compressed: Uint8Array = EncoderUtils.base64DecodeToByteArray(str, BASE64_NO_WRAP);
      const inflated: Uint8Array = gunzip(compressed);
      outputStream.write(inflated);
      return StringResult.success(utf8Decode(outputStream.toByteArray()));
    } catch (error) {
      return StringResult.failure('IOException: ' + String(error));
    } finally {
      try {
        outputStream.close();
      } catch (closeError) {
      }
    }
  }
}
