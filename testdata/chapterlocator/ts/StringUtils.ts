/**
 * StringUtils 批次 1 最小切片（上游 StringUtils.kt：chnMap / fullToHalf / chineseNumToInt / stringToInt）。
 *
 * 这里集中处理「Kotlin/JVM 与 JS 的真实差异」，每条都按 JVM 行为实现：
 *   1. \s 的正则方言：Java \s = [ \t\n\x0B\f\r]；JS \s 含 U+00A0/U+3000 等 —— 显式展开。
 *   2. Integer.parseInt 是严格解析（只允许可选符号 + 十进制数字，越界抛异常），
 *      JS 的 parseInt/Number 会接受 ""、"12abc"、1e3 等 —— 用正则 + 范围检查复刻。
 *   3. Int 算术溢出回绕（32 位），用 Math.imul / x|0 复刻；Int 除法向零截断。
 *   4. ChnMap[ch]!! 的 NullPointerException：charset 外的字符必须抛出并让外层 runCatching 吃到 -1，
 *      不能静默返回 undefined/NaN。
 */

/** Kotlin NullPointerException 的等价物（对应 !!）。 */
export class NullPointerException extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'NullPointerException';
  }
}

/** Kotlin NumberFormatException（Integer.parseInt 抛这个）。 */
export class NumberFormatException extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'NumberFormatException';
  }
}

/** Int 乘法（32 位回绕）。 */
function mulI(a: number, b: number): number {
  return Math.imul(a, b);
}

/** Int 加法（32 位回绕）。 */
function addI(a: number, b: number): number {
  return (a + b) | 0;
}

/** Int 除法（向零截断）。 */
function intDiv(a: number, b: number): number {
  return (a / b) | 0;
}

/** Kotlin Int 差值（32 位回绕）。 */
function diffI(a: number, b: number): number {
  return (a - b) | 0;
}

/** 上游 34-55：chnMap（每次访问新建）——这里是进程内一次的常量，等价。 */
function buildChnMap(): Map<number, number> {
  const map: Map<number, number> = new Map<number, number>();
  let cnStr = '零一二三四五六七八九十';
  for (let i = 0; i <= 10; i++) {
    map.set(cnStr.charCodeAt(i), i);
  }
  cnStr = '〇壹贰叁肆伍陆柒捌玖拾';
  for (let i = 0; i <= 10; i++) {
    map.set(cnStr.charCodeAt(i), i);
  }
  map.set('两'.charCodeAt(0), 2);
  map.set('百'.charCodeAt(0), 100);
  map.set('佰'.charCodeAt(0), 100);
  map.set('千'.charCodeAt(0), 1000);
  map.set('仟'.charCodeAt(0), 1000);
  map.set('万'.charCodeAt(0), 10000);
  map.set('亿'.charCodeAt(0), 100000000);
  return map;
}

const CHN_MAP: Map<number, number> = buildChnMap();

/** Kotlin ChnMap[ch]!! —— 缺键抛 NullPointerException。 */
function mustGet(ch: number): number {
  const value = CHN_MAP.get(ch);
  if (value === undefined) {
    throw new NullPointerException('no chn num for code ' + ch);
  }
  return value;
}

/** java.lang.Integer.parseInt 的等价物：严格十进制、32 位范围，越界/非法抛 NumberFormatException。 */
export function javaParseInt(text: string): number {
  if (!/^[+-]?[0-9]+$/.test(text)) {
    throw new NumberFormatException('For input string: "' + text + '"');
  }
  const value = Number(text);
  if (value > 2147483647 || value < -2147483648) {
    throw new NumberFormatException('For input string: "' + text + '"');
  }
  return value | 0;
}

/** 上游 StringUtils.fullToHalf：全角（U+FF01..U+FF5E 与 U+3000）转半角。 */
export function fullToHalf(input: string): string {
  let out = '';
  for (let i = 0; i < input.length; i++) {
    const code = input.charCodeAt(i);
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

/** 上游 StringUtils.chineseNumToInt：中文数字转 Int。 */
export function chineseNumToInt(chNum: string): number {
  let result = 0;
  let tmp = 0;
  let billion = 0;

  // "一零二五" 形式
  if (chNum.length > 1 && /^[〇零一二三四五六七八九壹贰叁肆伍陆柒捌玖]$/.test(chNum)) {
    let digits = '';
    for (let i = 0; i < chNum.length; i++) {
      digits += String.fromCharCode(48 + mustGet(chNum.charCodeAt(i)));
    }
    return javaParseInt(digits);
  }

  // "一千零二十五", "一千二" 形式
  try {
    for (let i = 0; i < chNum.length; i++) {
      const tmpNum = mustGet(chNum.charCodeAt(i));
      if (tmpNum === 100000000) {
        result = addI(result, tmp);
        result = mulI(result, tmpNum);
        billion = addI(mulI(billion, 100000000), result);
        result = 0;
        tmp = 0;
      } else if (tmpNum === 10000) {
        result = addI(result, tmp);
        result = mulI(result, tmpNum);
        tmp = 0;
      } else if (tmpNum >= 10) {
        if (tmp === 0) {
          tmp = 1;
        }
        result = addI(result, mulI(tmpNum, tmp));
        tmp = 0;
      } else {
        tmp = (i >= 2 && i === chNum.length - 1 && mustGet(chNum.charCodeAt(i - 1)) > 10)
          ? intDiv(mulI(tmpNum, mustGet(chNum.charCodeAt(i - 1))), 10)
          : addI(mulI(tmp, 10), tmpNum);
      }
    }
    result = addI(result, addI(tmp, billion));
    return result;
  } catch (err) {
    // Kotlin: runCatching { ... }.getOrDefault(-1)
    return -1;
  }
}

/** 上游 StringUtils.stringToInt：先按十进制解析，失败再按中文数字解析。 */
export function stringToInt(str: string | null): number {
  if (str !== null) {
    const num = fullToHalf(str).replace(/[ \t\n\u000B\f\r]+/g, '');
    try {
      return javaParseInt(num);
    } catch (err) {
      return chineseNumToInt(num);
    }
  }
  return -1;
}

/** 供 ChapterLocator 复用的 Int 运算。 */
export const intMath = {
  mul: mulI,
  add: addI,
  div: intDiv,
  diff: diffI,
};
