// 上游 app/src/main/java/io/legado/app/lib/mobi/entities/KF6Section.kt（10 行）逐字段转写。
// 上游 `var next: KF6Section? = null` -> 可写字段 `next: KF6Section | null`（默认 null）；其余为 val。
// 上游 data class 的字段名/构造参数顺序逐字保留；未转 data class 生成的 equals/hashCode/toString/copy/componentN
// （本域 34 文件无消费者，见 cases/mobi-b6/README.md「证据边界」）。

export class KF6Section {
  readonly index: number;
  readonly start: number;
  readonly end: number;
  readonly length: number;
  readonly href: string;
  next: KF6Section | null;

  constructor(index: number, start: number, end: number, length: number, href: string,
    next: KF6Section | null = null) {
    this.index = index;
    this.start = start;
    this.end = end;
    this.length = length;
    this.href = href;
    this.next = next;
  }
}
