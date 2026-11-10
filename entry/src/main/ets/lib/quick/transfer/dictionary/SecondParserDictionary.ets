// Java 源: com/github/liuyueyi/quick/transfer/dictionary/SecondParserDictionary.java（41 行）
//
// 逐行等价转写：两级词典（简体 -> 繁体 -> 香港/台湾繁体；反向是 港台 -> 繁体 -> 简体）。
// reverse=true 时先跑本词典（super.convert），再跑父词典；false 时顺序相反。
import { BasicDictionary } from "./BasicDictionary";
import { Trie } from "../Trie";

export class SecondParserDictionary extends BasicDictionary {
  private reverse: boolean;
  /** t2s / s2t 的父词典 */
  private parentDictionary: BasicDictionary;

  constructor(
    name: string,
    parentDictionary: BasicDictionary,
    chars: Map<string, string>,
    dict: Trie,
    maxLen: number,
    reverse: boolean,
  ) {
    super(name, chars, dict, maxLen);
    this.parentDictionary = parentDictionary;
    this.reverse = reverse;
  }

  convert(str: string): string {
    let text: string = str;
    if (this.reverse) {
      // hk -> t -> s
      text = super.convert(text);
      return this.parentDictionary.convert(text);
    } else {
      // s -> t -> hk
      text = this.parentDictionary.convert(text);
      return super.convert(text);
    }
  }
}
