// 上游 app/src/main/java/io/legado/app/lib/mobi/entities/TagxHeader.kt（7 行）逐字段转写。
// 上游 data class 的字段名/构造参数顺序逐字保留；未转 data class 生成的 equals/hashCode/toString/copy/componentN
// （本域 34 文件无消费者，见 README「证据边界」）。

export class TagxHeader {
  readonly magic: string;
  readonly length: number;
  readonly numControlBytes: number;

  constructor(magic: string, length: number, numControlBytes: number) {
    this.magic = magic;
    this.length = length;
    this.numControlBytes = numControlBytes;
  }
}
