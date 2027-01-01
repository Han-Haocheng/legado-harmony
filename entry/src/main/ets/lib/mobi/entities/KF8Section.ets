// 上游 app/src/main/java/io/legado/app/lib/mobi/entities/KF8Section.kt（14 行）逐字段转写。
// 上游 `var next: KF8Section? = null` -> 可写字段 `next: KF8Section | null`（默认 null）；其余为 val。
// 上游 `List<Fragment>` -> `Array<Fragment>`；`val linear get() = frags.isNotEmpty()` -> 只读 getter linear。
// 上游 data class 的字段名/构造参数顺序逐字保留；未转 data class 生成的 equals/hashCode/toString/copy/componentN
// （本域 34 文件无消费者，见 cases/mobi-b6/README.md「证据边界」）。

import { Fragment } from './Fragment';
import { Skeleton } from './Skeleton';

export class KF8Section {
  readonly index: number;
  readonly skeleton: Skeleton;
  readonly frags: Array<Fragment>;
  readonly fragEnd: number;
  readonly length: number;
  readonly totalLength: number;
  readonly href: string;
  next: KF8Section | null;

  constructor(index: number, skeleton: Skeleton, frags: Array<Fragment>, fragEnd: number,
    length: number, totalLength: number, href: string, next: KF8Section | null = null) {
    this.index = index;
    this.skeleton = skeleton;
    this.frags = frags;
    this.fragEnd = fragEnd;
    this.length = length;
    this.totalLength = totalLength;
    this.href = href;
    this.next = next;
  }

  get linear(): boolean {
    return this.frags.length > 0;
  }
}
