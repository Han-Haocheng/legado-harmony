// 上游 app/src/main/java/io/legado/app/lib/mobi/entities/IndxHeader.kt（16 行）逐字段转写。
// 上游 data class 的字段名/构造参数顺序逐字保留；未转 data class 生成的 equals/hashCode/toString/copy/componentN
// （本域 34 文件无消费者，见 README「证据边界」）。

export class IndxHeader {
  readonly magic: string;
  readonly length: number;
  readonly type: number;
  readonly idxt: number;
  readonly numRecords: number;
  readonly encoding: number;
  readonly language: number;
  readonly total: number;
  readonly ordt: number;
  readonly ligt: number;
  readonly numLigt: number;
  readonly numCncx: number;

  constructor(magic: string, length: number, type: number, idxt: number, numRecords: number, encoding: number,
    language: number, total: number, ordt: number, ligt: number, numLigt: number, numCncx: number) {
    this.magic = magic;
    this.length = length;
    this.type = type;
    this.idxt = idxt;
    this.numRecords = numRecords;
    this.encoding = encoding;
    this.language = language;
    this.total = total;
    this.ordt = ordt;
    this.ligt = ligt;
    this.numLigt = numLigt;
    this.numCncx = numCncx;
  }
}
