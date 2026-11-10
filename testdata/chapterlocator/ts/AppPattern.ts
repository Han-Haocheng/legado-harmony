/**
 * AppPattern 的批次 1 最小切片（上游 AppPattern.kt 第 35-36 行）。
 *
 * 方言映射（Java 正则 -> JS 正则，语义必须一致）：
 *   - Java \s = [ \t\n\x0B\f\r]，JS \s 还包含 U+00A0/U+3000/U+2028 等 —— 显式展开成同一字符类。
 *   - Java \S = 非 Java-\s（包含 U+00A0！），JS \S 会把 U+00A0 排除 —— 显式写成取反字符类。
 *   - Java . 不匹配行终止符 \n \r \u0085 \u2028 \u2029 —— 显式写成取反字符类。
 *   - Kotlin 的 replace(Regex, "") 是全局替换，JS 需要 g 标志。
 */
const JAVA_WS: string = '[ \\t\\n\\u000B\\f\\r]';
const JAVA_NON_WS: string = '[^ \\t\\n\\u000B\\f\\r]';
const JAVA_ANY_NO_LINE_TERM: string = '[^\\n\\r\\u0085\\u2028\\u2029]';

/** 上游：val nameRegex = Regex("\\s+作\\s*者.*|\\s+\\S+\\s+著") */
export const nameRegex: RegExp = new RegExp(
  JAVA_WS + '+作' + JAVA_WS + '*者' + JAVA_ANY_NO_LINE_TERM + '*|' +
    JAVA_WS + '+' + JAVA_NON_WS + '+' + JAVA_WS + '+著',
  'g'
);

/** 上游：val authorRegex = Regex("^\\s*作\\s*者[:：\\s]+|\\s+著") */
export const authorRegex: RegExp = new RegExp(
  '^' + JAVA_WS + '*作' + JAVA_WS + '*者[:：' + JAVA_WS.substring(1, JAVA_WS.length - 1) + ']+|' +
    JAVA_WS + '+著',
  'g'
);
