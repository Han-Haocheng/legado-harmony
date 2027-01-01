// 上游 app/src/main/java/io/legado/app/lib/mobi/entities/KF8Pos.kt（6 行）逐字段转写。
// 上游 data class 的字段名/构造参数顺序逐字保留；未转 data class 生成的 equals/hashCode/toString/copy/componentN
// （本域 34 文件无消费者，见 README「证据边界」）。

export class KF8Pos {
  readonly fid: number;
  readonly offset: number;

  constructor(fid: number, offset: number) {
    this.fid = fid;
    this.offset = offset;
  }
}
