// 上游 app/src/main/java/io/legado/app/lib/mobi/entities/IndexTag.kt（6 行）逐字段转写。
// 上游 `List<Int>` -> ArkTS `Array<number>`（按值传递语义；上游 listOf 消费方不依赖可变性）。
// 上游 data class 的字段名/构造参数顺序逐字保留；未转 data class 生成的 equals/hashCode/toString/copy/componentN
// （本域 34 文件无消费者，见 README「证据边界」）。

export class IndexTag {
  readonly tagId: number;
  readonly tagValues: Array<number>;

  constructor(tagId: number, tagValues: Array<number>) {
    this.tagId = tagId;
    this.tagValues = tagValues;
  }
}
