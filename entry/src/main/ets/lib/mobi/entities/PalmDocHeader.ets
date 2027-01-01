// 上游 app/src/main/java/io/legado/app/lib/mobi/entities/PalmDocHeader.kt（8 行）逐字段转写。
// 上游 data class 的字段名/构造参数顺序逐字保留；未转 data class 生成的 equals/hashCode/toString/copy/componentN
// （本域 34 文件无消费者，见 README「证据边界」）。

export class PalmDocHeader {
  readonly compression: number;
  readonly numTextRecords: number;
  readonly recordSize: number;
  readonly encryption: number;

  constructor(compression: number, numTextRecords: number, recordSize: number, encryption: number) {
    this.compression = compression;
    this.numTextRecords = numTextRecords;
    this.recordSize = recordSize;
    this.encryption = encryption;
  }
}
