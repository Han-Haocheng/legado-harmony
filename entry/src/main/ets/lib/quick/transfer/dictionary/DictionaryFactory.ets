// Java 源: com/github/liuyueyi/quick/transfer/dictionary/DictionaryFactory.java（95 行）
//
// 逐行等价转写。与 JVM 语义显式对齐的地方：
//   1. 资源读取：Java 是 ClassLoader.getResourceAsStream(mappingFile)（UTF-8 + BufferedReader.readLine）；
//      ArkTS 没有 classpath 资源，这里改成 DictionaryResources.text(name) 提供同一份文本
//      （导出脚本已保证逐字节等于 jar 内资源）。资源缺失时上游 Objects.requireNonNull 抛 NPE 并被
//      catch(Exception) 吞掉、返回空词典 —— 这里显式返回 null 文本再抛错，同样被 catch 吞掉。
//   2. readLine 语义：按 \n / \r / \r\n 切行，行尾 CR 不属于内容。
//   3. split(content, split) 用 indexOf + substring(index + 1)，不是真正的分隔符长度 ——
//      上游就这样写（EQUAL 是单字符所以没暴露问题），这里保留原式。
//   4. **上游的 maxLen 只按 pair[0]（key）计算，reverse 时也不换用 pair[1]**：
//      reverse 分支往 Trie 里放的是 pair[1]，如果它比 pair[0] 长，maxLen 就会小于真实键长，
//      那个词组永远匹配不上。这是上游的行为（t2tw 里已有 6 -> 9 的条目），本端口原样保留。
//   5. 只有「两边都是单 code unit」的条目进 charMap，其余进 Trie。
import { Trie } from "../Trie";
import { BasicDictionary } from "./BasicDictionary";
import { SecondParserDictionary } from "./SecondParserDictionary";
import { DictionaryResources } from "./DictionaryResources";

export class DictionaryFactory {
  static readonly EMPTY: string = "";
  static readonly SHARP: string = "#";
  static readonly EQUAL: string = "=";

  /** Buffered BufferedReader.readLine() 的等价切行（\r\n / \r / \n）。 */
  static readLines(text: string): string[] {
    const lines: string[] = [];
    let start: number = 0;
    let i: number = 0;
    while (i < text.length) {
      const ch: string = text.charAt(i);
      if (ch === "\n") {
        lines.push(text.substring(start, i));
        i += 1;
        start = i;
      } else if (ch === "\r") {
        lines.push(text.substring(start, i));
        i += (text.charAt(i + 1) === "\n") ? 2 : 1;
        start = i;
      } else {
        i += 1;
      }
    }
    if (start < text.length) {
      lines.push(text.substring(start));
    }
    return lines;
  }

  /** 一个简单的字符串分割，避免直接使用正则（上游注释原文）。 */
  private static split(content: string, split: string): string[] {
    const index: number = content.indexOf(split);
    if (index < 0) {
      return [content];
    }
    return [content.substring(0, index), content.substring(index + 1)];
  }

  static loadDictionary(mappingFile: string, reverse: boolean): BasicDictionary {
    const charMap: Map<string, string> = new Map<string, string>();
    const dict: Trie = new Trie();
    let maxLen: number = 2;
    try {
      const text: string | null = DictionaryResources.text(mappingFile);
      if (text === null) {
        throw new Error("NullPointerException: resource " + mappingFile + " not found");
      }
      const lines: string[] = DictionaryFactory.readLines(text);
      for (const line of lines) {
        if (line.length === 0 || line.startsWith(DictionaryFactory.SHARP)) {
          // 空行和注释直接扔掉
          continue;
        }
        const pair: string[] = DictionaryFactory.split(line, DictionaryFactory.EQUAL);
        if (pair.length < 2) {
          continue;
        }
        if (reverse) {
          if (pair[0].length === 1 && pair[1].length === 1) {
            charMap.set(pair[1], pair[0]);
          } else {
            maxLen = Math.max(pair[0].length, maxLen);
            dict.add(pair[1], pair[0]);
          }
        } else {
          if (pair[0].length === 1 && pair[1].length === 1) {
            charMap.set(pair[0], pair[1]);
          } else {
            maxLen = Math.max(pair[0].length, maxLen);
            dict.add(pair[0], pair[1]);
          }
        }
      }
    } catch (error) {
      // 上游：e.printStackTrace()，然后仍然返回已经解析出来的部分（资源缺失时是空词典）
      console.error((error as Error).message);
    }
    return new BasicDictionary(mappingFile, charMap, dict, maxLen);
  }

  static loadSecondDictionary(parent: BasicDictionary, mappingFile: string, reverse: boolean): SecondParserDictionary {
    const current: BasicDictionary = DictionaryFactory.loadDictionary(mappingFile, reverse);
    return new SecondParserDictionary(
      mappingFile,
      parent,
      current.getChars(),
      current.getDict(),
      current.getMaxLen(),
      reverse,
    );
  }
}
