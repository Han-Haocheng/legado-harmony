/**
 * 书籍分组。与上游 data/entities/BookGroup.kt 对齐的最小集合：
 * 上游还有 show/bookSort/enableRefresh/coverName 等展示字段，鸿蒙端 MVP 只保留分组本身。
 */
export class BookGroup {
  /** 0 是内置的「全部」分组，用户分组从 1 开始 */
  groupId: number = 0;
  groupName: string = '';
  /** 排序权重，升序 */
  order: number = 0;

  static copyOf(other: BookGroup): BookGroup {
    const g = new BookGroup();
    g.groupId = other.groupId;
    g.groupName = other.groupName;
    g.order = other.order;
    return g;
  }
}
