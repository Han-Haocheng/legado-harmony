// Java 源: com/github/liuyueyi/quick/transfer/constants/TransType.java（59 行）
//
// 等价转写，但落地形态不同，原因写清楚：
//   Java 的 TransType 是带构造参数的枚举（常量名 + type 字符串 + getType() + typeOf()）。
//   TS 的 enum 是**非 erasable 语法**：node 的类型剥离模式（--experimental-strip-types，本仓库
//   重放用裸 node 跑 .ts）会拒绝它；而值为字符串枚举在 ArkTS 侧也没有额外收益。
//   因此这里用「字符串常量类」承载：常量值就是 Java 枚举的 type 字符串（getType() 的返回值），
//   TransType 作为类型别名等于 string，typeOf() 保留「未命中返回 null」的语义。
//   影响面：Java 里靠枚举身份做的 switch 变成字符串相等比较 —— 两者的可观测行为一致。
export type TransType = string;

export class TransTypes {
  /** 简体转繁体 */
  static readonly SIMPLE_TO_TRADITIONAL: TransType = "s2t";
  /** 简体转香港繁体 */
  static readonly SIMPLE_TO_HONGKONG: TransType = "s2hk";
  /** 简体转台湾繁体 */
  static readonly SIMPLE_TO_TAIWAN: TransType = "s2tw";
  /** 繁体转简体 */
  static readonly TRADITIONAL_TO_SIMPLE: TransType = "t2s";
  /** 香港转简体 */
  static readonly HONGKONG_TO_SIMPLE: TransType = "hk2s";
  /** 台湾转简体 */
  static readonly TAIWAN_TO_SIMPLE: TransType = "tw2s";
}

/** Java: TransType.values()，顺序与 Java 枚举声明顺序一致。 */
export function transTypeValues(): TransType[] {
  return [
    TransTypes.SIMPLE_TO_TRADITIONAL,
    TransTypes.SIMPLE_TO_HONGKONG,
    TransTypes.SIMPLE_TO_TAIWAN,
    TransTypes.TRADITIONAL_TO_SIMPLE,
    TransTypes.HONGKONG_TO_SIMPLE,
    TransTypes.TAIWAN_TO_SIMPLE,
  ];
}

/** Java: static Map<String, TransType> typeMap + typeOf(String)；未命中返回 null。 */
export function typeOf(type: string): TransType | null {
  for (const value of transTypeValues()) {
    if (value === type) {
      return value;
    }
  }
  return null;
}
