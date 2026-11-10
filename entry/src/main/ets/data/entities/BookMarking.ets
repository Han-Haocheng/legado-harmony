/**
 * 划线笔记。字段沿用上游划线实体的经典平铺列：
 * time（主键）/ bookName / bookAuthor / chapterIndex / chapterPos / bookText / content / note。
 *
 * 与上游 HEAD 的差异（已知、有意）：本仓库 app 侧的 data/entities/BookMarking.kt 已改为
 * book_marks 表 + anchorJson/styleJson 两段 JSON（锚点与样式）；本端 MVP 先按与 Bookmark
 * 同源的经典字段落库，把「列表 / 跳章 / 删除」链路跑通，锚点与样式序列化等真正的文本划线
 * 上线时再评估迁移。另补两个本端列，口径同 Bookmark：
 * - bookUrl：本地书查询键（bookName / bookAuthor 同时冗余，供展示与后续导出）；
 * - chapterName：列表展示用章节名，目录变化后也不会失效。
 *
 * 字段语义：
 * - bookText：被划线的正文摘录（当前占位实现 = 本章第一段）；
 * - content：用户笔记正文（编辑面板后续接入）；
 * - note：用户备注，与上游同名字段对齐；content 为空时列表用它兜底。
 */
export class BookMarking {
  /** 主键：创建时间（毫秒） */
  time: number = 0;
  bookName: string = '';
  bookAuthor: string = '';
  bookUrl: string = '';
  chapterIndex: number = 0;
  /** 章内起始偏移 */
  chapterPos: number = 0;
  chapterName: string = '';
  /** 被划线正文摘录 */
  bookText: string = '';
  /** 用户笔记正文 */
  content: string = '';
  /** 用户备注（与上游同名字段对齐） */
  note: string = '';
}
