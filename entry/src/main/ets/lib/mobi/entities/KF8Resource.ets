// 上游 app/src/main/java/io/legado/app/lib/mobi/entities/KF8Resource.kt（7 行）逐字段转写。
// 上游 data class 的字段名/构造参数顺序逐字保留；未转 data class 生成的 equals/hashCode/toString/copy/componentN
// （本域 34 文件无消费者，见 README「证据边界」）。

export class KF8Resource {
  readonly resourceType: string;
  readonly id: number;
  readonly type: string;

  constructor(resourceType: string, id: number, type: string) {
    this.resourceType = resourceType;
    this.id = id;
    this.type = type;
  }
}
