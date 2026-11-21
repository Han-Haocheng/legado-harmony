/** TextProcessAnchor 的 JSON 形状（GSON 省略 null 键，这里同样只放有值的键） */
export interface MarkingAnchorJson {
  chapterIndex: number;
  chapterPosition?: number;
  selectedText: string;
  contextBefore?: string;
  contextAfter?: string;
  normalizedTextHash?: string;
}

/**
 * 划线笔记 —— 上游 data/entities/BookMarking.kt 逐项复刻（Room 表 book_marks，12 列）。
 *
 * 与 1.0 的差异（本批按上游收敛，含迁移）：旧表 book_markings 是平铺字段
 * （time/bookText/content/chapterPos），上游 HEAD 是 book_marks + anchorJson/styleJson。
 * 一次性迁移见 data/BookMarkingMigration.ets；JSON 编解码与 1.0 字段映射见 data/BookMarkingCodec.ets
 * （对应上游 Room 的 TypeConverter，本端没有那一层，所以放在显式的 codec 里）。
 *
 * 本类只保留上游字段：1.0 的 time/bookText/chapterPos/content 在本端不存在，
 * 需要时用 BookMarkingCodec.anchorText / anchorPosition 从 anchorJson 读。
 */
export class BookMarking {
  /** 主键：上游是字符串 id（备份按 id 覆盖写入，重复导入幂等） */
  id: string = '';
  /** 创建时的源（源指纹），跳转校验用 */
  bookUrl: string = '';
  /** 跨源关联键：书名 + 作者，换源后笔记仍可见 */
  bookName: string = '';
  bookAuthor: string = '';
  chapterIndex: number | null = null;
  /** TextProcessAnchor 的 JSON */
  anchorJson: string = '';
  /** TextProcessStyle 的 JSON，空表示用默认样式 */
  styleJson: string | null = null;
  note: string = '';
  /** 章节标题，目录 Sheet 笔记页展示用 */
  chapterName: string = '';
  enabled: boolean = true;
  createdAt: number = 0;
  updatedAt: number = 0;
}
