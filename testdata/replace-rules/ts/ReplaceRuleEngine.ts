// Kotlin 源: .refs/replace-exp/src/Main.kt（applyRules）+ kotlin.text.Regex.replace 的 JVM 语义
//
// 为什么不能直接用 String.prototype.replace：
//   1. JS 的 replace 只有带 g 标志才全局，Kotlin 的 Regex.replace 恒为全局替换。
//   2. 替换串的 $ 语义不同：Java/Kotlin 只认 $n / ${name}，用 \$ 表示字面量美元符，
//      $& / $` / $' 不是特殊序列；JS 恰好反过来（$& / $` / $' 特殊，\$ 不转义）。
// 因此这里按 Java Matcher.replaceAll -> appendReplacement -> appendExpandedReplacement 的算法逐行实现。
//
// ArkTS 版（.ets）与本文件的唯一差别是 import 路径不带 .ts 后缀。

import { ReplaceRule } from "./ReplaceRule.ts";

/**
 * Kotlin `Regex.replace(input, replacement)` 的等义实现（= Java Matcher.replaceAll 的字符串替换语义）。
 *
 * 替换串规则（与 Java 一致）：
 *   - `\` 转义下一个字符（`\$` -> 字面量 `$`，`\\` -> `\`）；结尾孤立 `\` 抛错。
 *   - `$n` 引用第 n 个捕获组（n = 0 是整个匹配）；多位数字按“最大合法组号”贪心，多出的数字原样输出。
 *   - 组号越界抛错（Java: IndexOutOfBoundsException "No group n"）。
 *   - 其它 `$` 序列抛错（Java: IllegalArgumentException "Illegal group reference"）。
 * 抛出的异常由 applyReplaceRules 兜住并保留原文本，与 Kotlin 的 try/catch 行为一致。
 */

/**
 * Java 正则 -> JS 正则的方言兼容编译。
 *
 * Java 允许在 pattern 里写内联标志 `(?i)` / `(?m)` / `(?s)`（可组合），JS 不支持。
 * 三级策略（对上游真实 50 条规则实测：直接 36 条、提升开头标志 +8、去内联标志 +6 = 100%）：
 *   1. 原样编译；
 *   2. 开头的 `(?flags)` 提升为 RegExp 标志位；
 *   3. 去掉 pattern 中任意位置的 `(?flags)`，把所有标志合并到 RegExp 标志位。
 * 全都失败返回 null（调用方按"规则不生效、保留原文"处理）。
 */
export function compileRuleRegex(pattern: string): RegExp | null {
  try {
    return new RegExp(pattern, "g");
  } catch (e) {
    // 继续尝试方言兼容
  }
  const lead = /^\(\?([imsux]+)\)/.exec(pattern);
  if (lead !== null) {
    const flags = lead[1].replace(/[ux]/g, "");
    try {
      return new RegExp(pattern.slice(lead[0].length), "g" + flags);
    } catch (e) {
      // 继续
    }
  }
  let collected = "";
  const body = pattern.replace(/\(\?([imsux]+)\)/g, (_m: string, f: string) => {
    collected += f.replace(/[ux]/g, "");
    return "";
  });
  if (body !== pattern) {
    const uniq: string = Array.from(new Set(collected.split(""))).join("");
    try {
      return new RegExp(body, "g" + uniq);
    } catch (e) {
      return null;
    }
  }
  return null;
}

export function replaceAllWithGroups(text: string, pattern: string, replacement: string): string {
  const regex = compileRuleRegex(pattern);
  if (regex === null) {
    throw new Error("regex not supported: " + pattern);
  }
  let out = "";
  let copiedUpTo = 0;
  while (true) {
    const match = regex.exec(text);
    if (match === null) break;
    out += text.slice(copiedUpTo, match.index);
    out += expandReplacement(match, replacement);
    copiedUpTo = match.index + match[0].length;
    // 零宽匹配时 exec 不会自增 lastIndex，会死循环；Java 的 find() 在零宽匹配后同样前移 1 个 UTF-16 码元。
    if (match[0].length === 0) regex.lastIndex += 1;
  }
  out += text.slice(copiedUpTo);
  return out;
}

/** Java `Matcher.appendExpandedReplacement` 的字符串替换展开。 */
export function expandReplacement(match: RegExpExecArray, replacement: string): string {
  // match[0] 是整个匹配，其余为捕获组；未参与匹配的组在运行时是 undefined。
  const groupCount = match.length - 1;
  let out = "";
  let cursor = 0;
  while (cursor < replacement.length) {
    const ch = replacement.charAt(cursor);
    if (ch === "\\") {
      cursor++;
      if (cursor === replacement.length) {
        throw new Error("character to be escaped is missing");
      }
      out += replacement.charAt(cursor);
      cursor++;
    } else if (ch === "$") {
      cursor++;
      if (cursor === replacement.length) {
        throw new Error("Illegal group reference: group index is missing");
      }
      if (replacement.charAt(cursor) === "{") {
        // Java 支持 ${name} 具名分组引用；JS 侧要经 match.groups 的索引签名取值，
        // ArkTS 不支持索引签名，这里按 Java「找不到具名分组」的路径抛错（golden 未覆盖）。
        throw new Error("named capturing group reference is not supported");
      }
      let refNum = replacement.charCodeAt(cursor) - 48;
      if (refNum < 0 || refNum > 9) {
        throw new Error("Illegal group reference");
      }
      cursor++;
      while (cursor < replacement.length) {
        const nextDigit = replacement.charCodeAt(cursor) - 48;
        if (nextDigit < 0 || nextDigit > 9) break;
        const newRefNum = refNum * 10 + nextDigit;
        if (groupCount < newRefNum) break;
        refNum = newRefNum;
        cursor++;
      }
      if (refNum > groupCount) {
        throw new Error("No group " + refNum);
      }
      // 声明成 string | undefined，才能表达“该组未参与匹配”（Java 的 start()/end() 为 -1，追加空串）。
      const groupText: string | undefined = match[refNum];
      if (groupText !== undefined) out += groupText;
    } else {
      out += ch;
      cursor++;
    }
  }
  return out;
}

/** Kotlin `String.replace(oldValue, newValue)`：字面量、非重叠、从左到右全量替换。 */
export function replaceLiteralAll(text: string, oldValue: string, newValue: string): string {
  if (oldValue.length === 0) return text;
  let out = "";
  let from = 0;
  let index = text.indexOf(oldValue, from);
  while (index >= 0) {
    out += text.slice(from, index) + newValue;
    from = index + oldValue.length;
    index = text.indexOf(oldValue, from);
  }
  return out + text.slice(from);
}

/** Kotlin: Main.applyRules(text, rules, forTitle) */
export function applyReplaceRules(text: string, rules: ReplaceRule[], forTitle: boolean): string {
  let out = text;
  // Kotlin: rules.sortedBy { it.order }。sortedBy 稳定；JS 的 Array.sort 自 ES2019 起也是稳定排序。
  const ordered = rules.slice();
  ordered.sort((left: ReplaceRule, right: ReplaceRule): number => left.order - right.order);
  for (const rule of ordered) {
    if (!rule.isEnabled) continue;
    if (rule.pattern.length === 0) continue;
    const inScope = forTitle ? rule.scopeTitle : rule.scopeContent;
    if (!inScope) continue;
    try {
      if (rule.isRegex) {
        out = replaceAllWithGroups(out, rule.pattern, rule.replacement);
      } else {
        out = replaceLiteralAll(out, rule.pattern, rule.replacement);
      }
    } catch (error) {
      // Kotlin: catch (_: Exception) { out } —— 保留本条规则处理前的文本，继续下一条。
    }
  }
  return out;
}
