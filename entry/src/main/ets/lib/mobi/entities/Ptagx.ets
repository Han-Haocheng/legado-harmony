// 上游 app/src/main/java/io/legado/app/lib/mobi/entities/Ptagx.kt（8 行）逐字段转写。
// 上游 `valueCount: Int?` / `valueBytes: Int?` 为必填可空参数（上游无默认值），这里同样无默认值。
// 上游 data class 的字段名/构造参数顺序逐字保留；未转 data class 生成的 equals/hashCode/toString/copy/componentN
// （本域 34 文件无消费者，见 README「证据边界」）。

export class Ptagx {
  readonly tag: number;
  readonly tagValueCount: number;
  readonly valueCount: number | null;
  readonly valueBytes: number | null;

  constructor(tag: number, tagValueCount: number, valueCount: number | null, valueBytes: number | null) {
    this.tag = tag;
    this.tagValueCount = tagValueCount;
    this.valueCount = valueCount;
    this.valueBytes = valueBytes;
  }
}
