// 上游 app/src/main/java/io/legado/app/lib/mobi/entities/FdstHeader.kt（6 行）逐字段转写。
// 上游 data class 的字段名/构造参数顺序逐字保留；未转 data class 生成的 equals/hashCode/toString/copy/componentN
// （本域 34 文件无消费者，见 cases/mobi-b6/README.md「证据边界」）。

export class FdstHeader {
  readonly magic: string;
  readonly numEntries: number;

  constructor(magic: string, numEntries: number) {
    this.magic = magic;
    this.numEntries = numEntries;
  }
}
