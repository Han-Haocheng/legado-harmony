import { ReadRecordIdentity } from '../../data/entities/readRecord/ReadRecordIdentity';

/**
 * 取自上游 `domain/model/BookMatchKey.kt:of`：先 NFKC，再折叠空白。
 * NFKC 依赖运行时的 `String.prototype.normalize`（见 README §3 边界 5）。
 */
export class BookMatchKey {
  static of(value: string): string {
    return ReadRecordIdentity.bookName(value.normalize('NFKC'));
  }
}
