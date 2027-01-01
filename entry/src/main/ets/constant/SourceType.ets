/**
 * 源类型常量（逻辑层 1:1）。上游：app/src/main/java/io/legado/app/constant/SourceType.kt（16 行），
 * pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd。
 *
 * 上游 `object SourceType`：book = 0 / rss = 1，外加仅供 lint 的 `@IntDef(book, rss) annotation class Type`。
 * ArkTS 无注解约束，`@IntDef` 与 `annotation class Type` 不落（同 constant/BookSourceType.ets 惯例）。
 * 同 PR 收口：help/source/BaseSourceExtensions.ets 的 SOURCE_TYPE_BOOK/RSS 内联常量与
 * data/repository/manga 两文件的内联 SOURCE_TYPE_BOOK 删除，统一引用本文件。
 */
export class SourceType {
  /** 书源（上游 SourceType.book = 0） */
  static readonly book: number = 0;
  /** 订阅源（上游 SourceType.rss = 1） */
  static readonly rss: number = 1;
}
