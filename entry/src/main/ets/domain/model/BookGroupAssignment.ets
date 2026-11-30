/**
 * BookGroupAssignment —— 上游 domain/model/BookGroupAssignment.kt（6 行）逐项复刻。
 *
 * data class -> 带只读字段的类；Long -> number。没有方法体、没有序列化注解。
 */
export class BookGroupAssignment {
  readonly bookUrl: string;
  /** 上游 group: Long（分组 id） */
  readonly group: number;

  constructor(bookUrl: string, group: number) {
    this.bookUrl = bookUrl;
    this.group = group;
  }
}
