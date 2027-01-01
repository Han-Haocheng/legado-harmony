// 上游 app/src/main/java/io/legado/app/lib/mobi/entities/NCX.kt（14 行）逐字段转写。
// 上游 `var children: List<NCX>? = null` -> 可写字段 `children: Array<NCX> | null`（默认 null）；其余为 val。
// 上游 data class 的字段名/构造参数顺序逐字保留；未转 data class 生成的 equals/hashCode/toString/copy/componentN
// （本域 34 文件无消费者，见 README「证据边界」）。

export class NCX {
  readonly index: number;
  readonly offset: number | null;
  readonly size: number | null;
  readonly label: string;
  readonly headingLevel: number | null;
  readonly pos: Array<number> | null;
  readonly parent: number | null;
  readonly firstChild: number | null;
  readonly lastChild: number | null;
  children: Array<NCX> | null;

  constructor(index: number, offset: number | null, size: number | null, label: string,
    headingLevel: number | null, pos: Array<number> | null, parent: number | null, firstChild: number | null,
    lastChild: number | null, children: Array<NCX> | null = null) {
    this.index = index;
    this.offset = offset;
    this.size = size;
    this.label = label;
    this.headingLevel = headingLevel;
    this.pos = pos;
    this.parent = parent;
    this.firstChild = firstChild;
    this.lastChild = lastChild;
    this.children = children;
  }
}
