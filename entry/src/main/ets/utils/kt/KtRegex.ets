/**
 * Kotlin Regex 的最小等价工具。
 *
 * 1. Kotlin Regex.findAll() = 依次返回不重叠匹配（每次从上次结束处继续）；
 *    JS 必须先拿全局副本（带 g 标志）才能连续 exec，且零宽匹配要手动推进 lastIndex，
 *    否则永久停在原地。这里统一封装，避免每处各写一遍出错。
 * 2. Kotlin Regex.escape(literal) 用 \Q...\E 引号化；JS 没有 \Q，用元字符逐个转义等价实现。
 * 3. Kotlin String.split(Regex)（limit = 0）== Java 语义：不把捕获组塞进结果，
 *    且丢弃尾部空串；JS 的 String.prototype.split 两条都不满足，故手写 splitByRegex。
 */

/** Kotlin Regex.escape 的等价实现：只转义 JS 正则元字符。 */
export function escapeRegexLiteral(literal: string): string {
  let out: string = "";
  for (let i = 0; i < literal.length; i++) {
    const c: string = literal.charAt(i);
    if ("\\^$.|?*+()[]{}".indexOf(c) >= 0) out += "\\" + c;
    else out += c;
  }
  return out;
}

/** 全局副本（每次调用都是新实例，避免共享 lastIndex）。 */
function globalCopy(pattern: RegExp): RegExp {
  const flags: string = pattern.flags.indexOf("g") >= 0 ? pattern.flags : pattern.flags + "g";
  return new RegExp(pattern.source, flags);
}

/** Kotlin Regex.findAll()。 */
export function findAllMatches(pattern: RegExp, text: string): RegExpExecArray[] {
  const re: RegExp = globalCopy(pattern);
  const out: RegExpExecArray[] = [];
  let match: RegExpExecArray | null = re.exec(text);
  while (match !== null) {
    out.push(match);
    if (match[0].length === 0) re.lastIndex++;
    match = re.exec(text);
  }
  return out;
}

/** Kotlin Regex.find()（第一个匹配）。 */
export function firstMatch(pattern: RegExp, text: string): RegExpExecArray | null {
  const re: RegExp = globalCopy(pattern);
  const match: RegExpExecArray | null = re.exec(text);
  return match;
}

/** Kotlin Regex.containsMatchIn()。 */
export function hasMatch(pattern: RegExp, text: string): boolean {
  return firstMatch(pattern, text) !== null;
}

/** Kotlin String.replace(Regex, transform)：transform 收到匹配串返回替换串。 */
export function replaceAllBy(
  pattern: RegExp,
  text: string,
  transform: (match: string) => string,
): string {
  const re: RegExp = globalCopy(pattern);
  let out: string = "";
  let cursor: number = 0;
  let match: RegExpExecArray | null = re.exec(text);
  while (match !== null) {
    out += text.substring(cursor, match.index) + transform(match[0]);
    cursor = match.index + match[0].length;
    if (match[0].length === 0) re.lastIndex++;
    match = re.exec(text);
  }
  out += text.substring(cursor);
  return out;
}

/**
 * Kotlin String.split(Regex)（limit = 0）：丢弃尾部空串、不插入捕获组、零宽匹配可推进。
 */
export function splitByRegex(text: string, pattern: RegExp): string[] {
  const re: RegExp = globalCopy(pattern);
  const result: string[] = [];
  let cursor: number = 0;
  let match: RegExpExecArray | null = re.exec(text);
  while (match !== null) {
    result.push(text.substring(cursor, match.index));
    cursor = match.index + match[0].length;
    if (match[0].length === 0) re.lastIndex++;
    match = re.exec(text);
  }
  result.push(text.substring(cursor));
  while (result.length > 0 && result[result.length - 1] === "") result.pop();
  return result;
}
