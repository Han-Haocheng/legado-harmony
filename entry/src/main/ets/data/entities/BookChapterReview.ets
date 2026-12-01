/**
 * BookChapterReview — 上游 data/entities/BookChapterReview.kt 逐项复刻（3 个字段，字段名 / 顺序 / 默认值一致）。
 *
 * 注解映射：
 *  - 上游 @Parcelize / Parcelable：本端跨进程传参走 ArkTS 对象，不需要 parcel 序列化，未搬。
 *  - 上游 @ColumnInfo(defaultValue = "0") bookId：本端把默认值直接写在字段初始化上（= 0）；
 *    建表 DDL 的 DEFAULT 由 schema 脚本按同一默认值写。
 * 上游该类没有 @Entity 注解（作为 Room 查询投影 / 内嵌使用），因此本端不建表、不配 DAO。
 */
export class BookChapterReview {
  bookId: number = 0;
  chapterId: number = 0;
  summaryUrl: string = '';
}
