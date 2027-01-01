// 上游 app/src/main/java/io/legado/app/lib/mobi/entities/Skeleton.kt（9 行）逐字段转写。
// 上游 data class 的字段名/构造参数顺序逐字保留；未转 data class 生成的 equals/hashCode/toString/copy/componentN
// （本域 34 文件无消费者，见 README「证据边界」）。

export class Skeleton {
  readonly index: number;
  readonly name: string;
  readonly numFrag: number;
  readonly offset: number;
  readonly length: number;

  constructor(index: number, name: string, numFrag: number, offset: number, length: number) {
    this.index = index;
    this.name = name;
    this.numFrag = numFrag;
    this.offset = offset;
    this.length = length;
  }
}
