// Java 源: com/github/liuyueyi/quick/transfer/TrieNode.java（86 行）
//
// 逐行等价转写。与 JVM 语义显式对齐的地方：
//   1. Java 的 char 是 UTF-16 code unit。这里用「长度 1 的 string」（charAt(i) 的结果）承载，
//      全程不用 code point 语义 —— 否则代理对（如 𠗣）会与 JVM 漂移。
//   2. children 是 HashMap<Character, TrieNode>；本类不迭代 children，所以迭代顺序不参与行为，
//      用 Map<string, TrieNode> 承载。
//   3. value 在 Java 里是未初始化的 null；这里用 string | null。
//   4. level 只在 addChild 时按 parent.level + 1 设置（root 为 0），而 bestMatch 把 level 当
//      「匹配到的 code unit 数」用，属于算法事实，不是展示字段。
//   5. 类型窄化（唯一一处）：Java 是 TrieNode<T>，但整个库只用 Trie<String> 实例化。
//      ArkTS 对「泛型 + Object.toString」支持有限，而 toString() 只服务调试输出，
//      因此这里把 value 定为 string。转换语义不受影响（见 README 的偏差表）。
export class TrieNode {
  private level: number;
  private key: string;
  private children: Map<string, TrieNode>;
  private leaf: boolean;
  private value: string | null;

  constructor(key: string) {
    this.level = 0;
    this.key = key;
    this.children = new Map<string, TrieNode>();
    this.leaf = false;
    this.value = null;
  }

  getKey(): string {
    return this.key;
  }

  setKey(key: string): void {
    this.key = key;
  }

  isLeaf(): boolean {
    return this.leaf;
  }

  setLeaf(leaf: boolean): void {
    this.leaf = leaf;
  }

  getValue(): string | null {
    return this.value;
  }

  setValue(value: string | null): void {
    this.value = value;
  }

  addChild(k: string): TrieNode {
    const node: TrieNode = new TrieNode(k);
    node.level = this.level + 1;
    this.children.set(k, node);
    return node;
  }

  child(k: string): TrieNode | null {
    const node: TrieNode | undefined = this.children.get(k);
    return node === undefined ? null : node;
  }

  getLevel(): number {
    return this.level;
  }

  setLevel(level: number): void {
    this.level = level;
  }

  // Java 的 StringBuilder(key) + append(value)：只用于调试，value 是 string。
  toString(): string {
    if (this.value !== null) {
      return this.key + ":" + this.value;
    }
    return this.key;
  }
}
