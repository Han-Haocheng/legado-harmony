// 上游 app/src/main/java/io/legado/app/lib/mobi/entities/IndexData.kt（8 行）逐字段转写。
// 上游 `android.util.SparseArray<String>` -> ArkTS `Map<number, string>`（B 档平台替身；可证/失效范围见 README）。
// 上游 data class 的字段名/构造参数顺序逐字保留；未转 data class 生成的 equals/hashCode/toString/copy/componentN
// （本域 34 文件无消费者，见 README「证据边界」）。

import { IndexEntry } from './IndexEntry';

export class IndexData {
  readonly table: Array<IndexEntry>;
  readonly cncx: Map<number, string>;

  constructor(table: Array<IndexEntry>, cncx: Map<number, string>) {
    this.table = table;
    this.cncx = cncx;
  }
}
