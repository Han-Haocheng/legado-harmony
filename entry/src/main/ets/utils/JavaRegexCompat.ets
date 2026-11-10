/**
 * Java 正则 -> JS 正则的方言兼容编译。
 *
 * 【上游无对应物】本文件是鸿蒙端自造的适配层（原名 utils/RegexCompat.ets，批 2 改名 JavaRegexCompat）：
 * 上游跑在 JVM 上，java.util.regex 原生支持内联标志，不需要这一层；ArkTS 只有 JS RegExp，
 * 因此 Java 方言（内联标志 / 字符类语义）必须在这里桥接。归类见审计附录 A 第 75 行「适配」。
 *
 * Java 允许在 pattern 里写内联标志 `(?i)` / `(?m)` / `(?s)`（可组合），JS 不支持，
 * 直接 new RegExp 会抛错，规则就静默失效了。
 *
 * 三级策略（对上游真实 50 条替换规则实测：直接 36、提升开头标志 +8、去内联标志 +6 = 50/50）：
 *   1. 原样编译；
 *   2. 开头的 `(?flags)` 提升为 RegExp 标志位；
 *   3. 去掉任意位置的 `(?flags)`，把所有标志合并到 RegExp 标志位。
 * 全失败返回 null，调用方按「规则不生效、保留原文」处理。
 */
export function compileRuleRegex(pattern: string): RegExp | null {
  try {
    return new RegExp(pattern, 'g');
  } catch (err) {
    // 继续尝试方言兼容
  }
  const lead: RegExpMatchArray | null = pattern.match(/^\(\?([imsux]+)\)/);
  if (lead !== null) {
    const flags: string = lead[1].replace(/[ux]/g, '');
    try {
      return new RegExp(pattern.substring(lead[0].length), 'g' + flags);
    } catch (err) {
      // 继续
    }
  }
  let collected: string = '';
  const body: string = pattern.replace(/\(\?([imsux]+)\)/g, (match: string, flags: string): string => {
    collected += flags.replace(/[ux]/g, '');
    return '';
  });
  if (body !== pattern) {
    const seen: Set<string> = new Set<string>();
    let uniq: string = '';
    for (const ch of collected) {
      if (!seen.has(ch)) {
        seen.add(ch);
        uniq += ch;
      }
    }
    try {
      return new RegExp(body, 'g' + uniq);
    } catch (err) {
      return null;
    }
  }
  return null;
}
