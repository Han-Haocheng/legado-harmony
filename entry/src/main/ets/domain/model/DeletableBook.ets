/**
 * DeletableBook —— 上游 domain/model/DeletableBook.kt（7 行）逐项复刻。
 *
 * data class -> 带只读字段的类；isLocal 对应上游布尔字段。
 */
export class DeletableBook {
  readonly bookUrl: string;
  readonly origin: string;
  readonly isLocal: boolean;

  constructor(bookUrl: string, origin: string, isLocal: boolean) {
    this.bookUrl = bookUrl;
    this.origin = origin;
    this.isLocal = isLocal;
  }
}
