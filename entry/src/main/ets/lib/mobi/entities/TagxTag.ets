// 上游 app/src/main/java/io/legado/app/lib/mobi/entities/TagxTag.kt（8 行）逐字段转写。
// 上游 data class 的字段名/构造参数顺序逐字保留；未转 data class 生成的 equals/hashCode/toString/copy/componentN
// （本域 34 文件无消费者，见 README「证据边界」）。

export class TagxTag {
  readonly tag: number;
  readonly numValues: number;
  readonly bitmask: number;
  readonly controlByte: number;

  constructor(tag: number, numValues: number, bitmask: number, controlByte: number) {
    this.tag = tag;
    this.numValues = numValues;
    this.bitmask = bitmask;
    this.controlByte = controlByte;
  }
}
