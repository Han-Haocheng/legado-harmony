// Kotlin 源: app/src/main/java/io/legado/app/utils/ChineseUtils.kt（77 行）
//
// 逐行等价转写（legado 包装层；被 ContentProcessor / BookChapter / SearchContentRepository 使用）。
// 与 JVM 语义显式对齐的地方：
//   1. 上游文件顶部 import 的 com.github.liuyueyi.quick.transfer.ChineseUtils 与文件内 object 同名，
//      Kotlin 的显式 import 优先于同文件声明，所以 object 内的 ChineseUtils.s2t(...) 调的是**库**。
//      这里用别名 LibChineseUtils 显式表达这层指向，避免读成自引用。
//   2. t2s 的惰性修正：fixed 为 false 时先 fixT2sDict()（把排除词灌进 t2s 词典）再转。
//      fixed 是模块级状态，一旦置真不再复位 —— 与上游 object 的私有字段一致。
//   3. convertMapped 用 dictionary.dict（getDict()）+ dictionary.maxLen（getMaxLen()）做窗口最长匹配，
//      逐字符写 StringBuilder，并记录 TextProjection.Edit(cursor, cursor + count, value.length)：
//        - 只有「替换值与原文字面不同」或「替换值长度 != 命中长度」才记 Edit；
//        - 未命中 Trie 时用单字表 convert(char)，count 恒为 1。
//   4. regionMatches 用 java.lang.String.regionMatches(int, String, int, int) 的确切边界：
//      toffset/ooffset 为负、或 toffset > length()-len、或 ooffset > other.length()-len 一律 false。
//      JS 的 startsWith 在多字节/越界行为上不同，所以单独实现。
import { ChineseUtils as LibChineseUtils } from "../lib/quick/transfer/ChineseUtils";
import { DictionaryContainer } from "../lib/quick/transfer/dictionary/DictionaryContainer";
import { TransTypes } from "../lib/quick/transfer/constants/TransType";
import type { TransType } from "../lib/quick/transfer/constants/TransType";
import { BasicDictionary } from "../lib/quick/transfer/dictionary/BasicDictionary";
import type { TrieNode } from "../lib/quick/transfer/TrieNode";
import { TextProjection, TextProjectionEdit } from "../domain/model/TextProjection";
import { T2S_EXCLUDE_WORDS } from "./T2sExcludeWords";

let fixed: boolean = false;

/** java.lang.String.regionMatches(int toffset, String other, int ooffset, int len) 的等价实现。 */
function regionMatches(content: string, toffset: number, other: string, ooffset: number, len: number): boolean {
  if (toffset < 0 || ooffset < 0 || toffset > content.length - len || ooffset > other.length - len) {
    return false;
  }
  for (let i = 0; i < len; i++) {
    if (content.charAt(toffset + i) !== other.charAt(ooffset + i)) {
      return false;
    }
  }
  return true;
}

/** Kotlin String.toCharArray()：拆成 UTF-16 code unit 数组（不能用 Array.from / 展开语法，那是 code point）。 */
function toCharUnits(text: string): string[] {
  const chars: string[] = [];
  for (let i = 0; i < text.length; i++) {
    chars.push(text.charAt(i));
  }
  return chars;
}

export class ChineseUtils {
  /** 简体转繁体（上游不做排除词修正） */
  static s2t(content: string): string {
    return LibChineseUtils.s2t(content);
  }

  /** 繁体转简体（首次调用会灌入排除词表） */
  static t2s(content: string): string {
    if (!fixed) {
      ChineseUtils.fixT2sDict();
    }
    return LibChineseUtils.t2s(content);
  }

  /**
   * 带投影记账的定向转换：type == 1 繁转简，其余简转繁。
   * projection 为 null 时退化成 t2s/s2t（与上游一致）。
   */
  static convertMapped(content: string, type: number, projection: TextProjection | null): string {
    if (projection === null) {
      return type === 1 ? ChineseUtils.t2s(content) : ChineseUtils.s2t(content);
    }
    if (type === 1 && !fixed) {
      ChineseUtils.fixT2sDict();
    }
    const dictionary: BasicDictionary = DictionaryContainer.getInstance()
      .getDictionary(type === 1 ? TransTypes.TRADITIONAL_TO_SIMPLE : TransTypes.SIMPLE_TO_TRADITIONAL);
    const chars: string[] = toCharUnits(content);
    let result: string = "";
    const edits: TextProjectionEdit[] = [];
    let cursor: number = 0;
    while (cursor < chars.length) {
      const windowEnd: number = Math.min(chars.length, cursor + dictionary.getMaxLen());
      const match: TrieNode | null = dictionary.getDict().bestMatch(chars, cursor, windowEnd);
      const count: number = match === null ? 1 : match.getLevel();
      let value: string;
      if (match === null) {
        value = dictionary.convertChar(chars[cursor]);
      } else {
        const matched: string | null = match.getValue();
        value = matched === null ? "" : matched;
      }
      result = result + value;
      if (!regionMatches(content, cursor, value, 0, value.length) || value.length !== count) {
        edits.push(new TextProjectionEdit(cursor, cursor + count, value.length));
      }
      cursor += count;
    }
    projection.replaceEdits(edits);
    return result;
  }

  /** 预热（async 在 ArkTS/TS 侧退化为同步，见库层 ChineseUtils.ts 文件头） */
  static preLoad(async: boolean, types: TransType[]): void {
    LibChineseUtils.preLoad(async, types);
  }

  /** 卸载词典 */
  static unLoad(types: TransType[]): void {
    LibChineseUtils.unLoad(types);
  }

  /** 把上游修好的 t2s 排除词灌进词典（幂等；词典重载后由容器自动重放） */
  static fixT2sDict(): void {
    fixed = true;
    const excludeList: Set<string> = new Set<string>();
    for (const word of T2S_EXCLUDE_WORDS) {
      excludeList.add(word);
    }
    LibChineseUtils.loadExcludeDict(TransTypes.TRADITIONAL_TO_SIMPLE, excludeList);
  }
}
