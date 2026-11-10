// Java 源: com/github/liuyueyi/quick/transfer/dictionary/DictionaryContainer.java（174 行）
//
// 逐行等价转写。与 JVM 语义显式对齐的地方：
//   1. Java 的单例是 volatile + 双重检查锁；ArkTS 单线程/单 UI 实例，结构保留（instance 判空再 new），
//      锁语义不再需要 —— 可观测行为一致。
//   2. 排除词（loadExcludeDict）不是「一次性配置」：getDictionary() 每次返回前都会把
//      selfExcludeWords 里的词重新 remove 一遍（幂等）。所以 unload + 重新加载之后排除词仍然生效，
//      这正是 golden 里 s20/s22 钉住的行为。
//   3. switch(transType) 的 6 个分支与上游一一对应；getDictionary(String) 是 @Deprecated 重载，
//      这里叫 getDictionaryByName，未命中时按上游 typeOf 返回 null 之后的 NPE 抛错。
//   4. HashMap/HashSet 的迭代顺序不参与行为（remove 对每个词典独立生效），用 Map/Set 承载。
import { TransTypes, typeOf } from "../constants/TransType";
import type { TransType } from "../constants/TransType";
import { BasicDictionary } from "./BasicDictionary";
import { DictionaryFactory } from "./DictionaryFactory";

export class DictionaryContainer {
  private static instance: DictionaryContainer | null = null;

  private dictionaryMap: Map<string, BasicDictionary> = new Map<string, BasicDictionary>();
  private selfExcludeWords: Map<string, Set<string>> = new Map<string, Set<string>>();

  private constructor() {
  }

  static getInstance(): DictionaryContainer {
    if (DictionaryContainer.instance === null) {
      DictionaryContainer.instance = new DictionaryContainer();
    }
    return DictionaryContainer.instance;
  }

  /** @see DictionaryContainer#getDictionary(TransType) */
  getDictionaryByName(key: string): BasicDictionary {
    const transType: TransType | null = typeOf(key);
    if (transType === null) {
      throw new Error("NullPointerException: unknown trans type " + key);
    }
    return this.getDictionary(transType);
  }

  getDictionary(transType: TransType): BasicDictionary {
    const key: string = transType;
    let dictionary: BasicDictionary | undefined = this.dictionaryMap.get(key);
    if (dictionary !== undefined) {
      return dictionary;
    }

    // Java: synchronized (this) { 二次检查 + 按类型装载 }
    dictionary = this.dictionaryMap.get(key);
    if (dictionary === undefined) {
      if (transType === TransTypes.SIMPLE_TO_TRADITIONAL) {
        dictionary = DictionaryFactory.loadDictionary("tc/s2t.txt", false);
      } else if (transType === TransTypes.SIMPLE_TO_HONGKONG) {
        dictionary = DictionaryFactory.loadSecondDictionary(
          this.getDictionary(TransTypes.SIMPLE_TO_TRADITIONAL), "tc/t2hk.txt", false);
      } else if (transType === TransTypes.SIMPLE_TO_TAIWAN) {
        dictionary = DictionaryFactory.loadSecondDictionary(
          this.getDictionary(TransTypes.SIMPLE_TO_TRADITIONAL), "tc/t2tw.txt", false);
      } else if (transType === TransTypes.TRADITIONAL_TO_SIMPLE) {
        dictionary = DictionaryFactory.loadDictionary("tc/t2s.txt", false);
      } else if (transType === TransTypes.HONGKONG_TO_SIMPLE) {
        dictionary = DictionaryFactory.loadSecondDictionary(
          this.getDictionary(TransTypes.TRADITIONAL_TO_SIMPLE), "tc/t2hk.txt", true);
      } else if (transType === TransTypes.TAIWAN_TO_SIMPLE) {
        dictionary = DictionaryFactory.loadSecondDictionary(
          this.getDictionary(TransTypes.TRADITIONAL_TO_SIMPLE), "tc/t2tw.txt", true);
      } else {
        throw new Error("IllegalArgumentException: 暂不支持转化方式" + key);
      }
      this.dictionaryMap.set(key, dictionary);
    }

    // 移除自定义的排除限定词
    this.doLoadGlobalSelfExcludeWords(this.selfExcludeWords.get("g") ?? null);
    this.doLoadSelfExcludeWords(transType, this.selfExcludeWords.get(key) ?? null);
    return dictionary;
  }

  /** 卸载字典，减少内存占用开销 */
  unloadDictionary(transType: TransType): void {
    this.dictionaryMap.delete(transType);
  }

  /**
   * 加载排除词典：把这些词从对应词典里摘掉（单字删单字表，词组塞「自己到自己的 Trie 条目」）。
   * transType 为 null 时进全局集合 "g"。
   */
  loadExcludeDict(transType: TransType | null, dict: Set<string>): void {
    const key: string = transType === null ? "g" : transType;
    let old: Set<string> | undefined = this.selfExcludeWords.get(key);
    if (old === undefined) {
      old = new Set<string>();
      this.selfExcludeWords.set(key, old);
    }
    for (const word of dict) {
      old.add(word);
    }

    if (transType === null) {
      this.doLoadGlobalSelfExcludeWords(dict);
    } else {
      this.doLoadSelfExcludeWords(transType, dict);
    }
  }

  /** 全局排除：对**所有已装载**的词典逐个 remove。 */
  private doLoadGlobalSelfExcludeWords(selfExcludeWords: Set<string> | null): void {
    if (selfExcludeWords === null || selfExcludeWords.size === 0) {
      return;
    }
    for (const word of selfExcludeWords) {
      for (const dictionary of this.dictionaryMap.values()) {
        dictionary.remove(word);
      }
    }
  }

  /** 指定转换类型下的排除词：只作用于该类型的词典。 */
  private doLoadSelfExcludeWords(transType: TransType, selfExcludeWords: Set<string> | null): void {
    if (selfExcludeWords === null || selfExcludeWords.size === 0) {
      return;
    }
    const dictionary: BasicDictionary | undefined = this.dictionaryMap.get(transType);
    if (dictionary === undefined) {
      return;
    }
    for (const word of selfExcludeWords) {
      dictionary.remove(word);
    }
  }
}
