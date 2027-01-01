// 上游 app/src/main/java/io/legado/app/lib/mobi/entities/TOC.kt（7 行）逐字段转写。
// 上游 `subitems: List<TOC>? = null` -> 构造参数默认值 null；列表为 Array<TOC>。
// 上游 data class 的字段名/构造参数顺序逐字保留；未转 data class 生成的 equals/hashCode/toString/copy/componentN
// （本域 34 文件无消费者，见 README「证据边界」）。

export class TOC {
  readonly label: string;
  readonly href: string;
  readonly subitems: Array<TOC> | null;

  constructor(label: string, href: string, subitems: Array<TOC> | null = null) {
    this.label = label;
    this.href = href;
    this.subitems = subitems;
  }
}
