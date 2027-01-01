// 上游 app/src/main/java/io/legado/app/lib/mobi/entities/Fragment.kt（9 行）逐字段转写。
// 上游 data class 的字段名/构造参数顺序逐字保留；未转 data class 生成的 equals/hashCode/toString/copy/componentN
// （本域 34 文件无消费者，见 README「证据边界」）。

export class Fragment {
  readonly insertOffset: number;
  readonly selector: string;
  readonly index: number;
  readonly offset: number;
  readonly length: number;

  constructor(insertOffset: number, selector: string, index: number, offset: number, length: number) {
    this.insertOffset = insertOffset;
    this.selector = selector;
    this.index = index;
    this.offset = offset;
    this.length = length;
  }
}
