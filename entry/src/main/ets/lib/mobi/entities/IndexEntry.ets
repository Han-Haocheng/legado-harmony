// 上游 app/src/main/java/io/legado/app/lib/mobi/entities/IndexEntry.kt（9 行）逐字段转写。
// 上游 `android.util.SparseArray<IndexTag>` -> ArkTS `Map<number, IndexTag>`（B 档平台替身；可证/失效范围见 README）。
// 上游 data class 的字段名/构造参数顺序逐字保留；未转 data class 生成的 equals/hashCode/toString/copy/componentN
// （本域 34 文件无消费者，见 README「证据边界」）。

import { IndexTag } from './IndexTag';

export class IndexEntry {
  readonly label: string;
  readonly tags: Array<IndexTag>;
  readonly tagMap: Map<number, IndexTag>;

  constructor(label: string, tags: Array<IndexTag>, tagMap: Map<number, IndexTag>) {
    this.label = label;
    this.tags = tags;
    this.tagMap = tagMap;
  }
}
