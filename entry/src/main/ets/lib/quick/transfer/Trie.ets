// Java 源: com/github/liuyueyi/quick/transfer/Trie.java（96 行）
//
// 逐行等价转写。与 JVM 语义显式对齐的地方：
//   1. add(char[] w, T value) 与 add(String w, T value) 是 Java 重载；TS 不能按参数类型重载，
//      这里拆成 addUnits(w: string[], value) 与 add(w: string, value) 两个方法，
//      逻辑逐行一致（前者接收「已经拆好的 code unit 数组」，后者按 code unit 拆）。
//   2. match / bestMatch 的 len 参数是**上界**（不含），与 Java 的 for (i = offset; i < len; i++) 一致。
//   3. bestMatch 找到叶子后**不停止**，继续往下走并把更新的叶子记为结果 ——
//      这就是「最长匹配」，是词组优先的唯一实现点。
//   4. match(char[], int, int) 在 TS 叫 matchRange（避免与 bestMatch 的语义混淆，名字保持可检索）。
import { TrieNode } from "./TrieNode";

export class Trie {
  private root: TrieNode = new TrieNode(" ");

  addUnits(w: string[], value: string): void {
    if (w.length < 1) {
      return;
    }
    let p: TrieNode = this.root;
    for (let i = 0; i < w.length; i++) {
      let n: TrieNode | null = p.child(w[i]);
      if (n === null) {
        n = p.addChild(w[i]);
      }
      p = n;
    }
    p.setLeaf(true);
    p.setValue(value);
  }

  add(w: string, value: string): void {
    if (w === null || w === undefined) {
      return;
    }
    const units: string[] = [];
    for (let i = 0; i < w.length; i++) {
      units.push(w.charAt(i));
    }
    this.addUnits(units, value);
  }

  matchRange(sen: string[], offset: number, len: number): TrieNode | null {
    let node: TrieNode = this.root;
    for (let i = 0; i < len; i++) {
      const next: TrieNode | null = node.child(sen[offset + i]);
      if (next === null) {
        return null;
      }
      node = next;
    }
    return node;
  }

  /**
   * 在 Trie 树中查找「最长匹配」节点：沿树走到走不动为止，把路上最后一个叶子作为结果。
   * 返回的节点 level 就是匹配到的 code unit 数，value 就是替换值。
   */
  bestMatch(sen: string[], offset: number, len: number): TrieNode | null {
    let ret: TrieNode | null = null;
    let node: TrieNode = this.root;
    for (let i = offset; i < len; i++) {
      const next: TrieNode | null = node.child(sen[i]);
      if (next !== null) {
        node = next;
        if (node.isLeaf()) {
          ret = node;
        }
      } else {
        break;
      }
    }
    return ret;
  }

  bestMatchFrom(sen: string[], offset: number): TrieNode | null {
    return this.bestMatch(sen, offset, sen.length);
  }
}
