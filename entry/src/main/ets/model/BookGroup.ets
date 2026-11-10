/**
 * 书籍分组。字段与上游 data/entities/BookGroup.kt 逐项对齐：
 *   groupId / groupName / cover / order / enableRefresh / show / bookSort / isPrivate
 * 上游 groupId 是 Long 且默认 0b1，负值表示内置分组（在读/未读/本地…）。
 */
export class BookGroup {
  groupId: number = 0;
  groupName: string = '';
  /** 自定义封面路径 */
  cover: string | null = null;
  /** 排序权重，升序 */
  order: number = 0;
  enableRefresh: boolean = true;
  /** 是否在书架顶部分组标签里显示 */
  show: boolean = true;
  /** 组内排序方式，-1 表示跟随全局 */
  bookSort: number = -1;
  isPrivate: boolean = false;

  static copyOf(other: BookGroup): BookGroup {
    const g = new BookGroup();
    g.groupId = other.groupId;
    g.groupName = other.groupName;
    g.cover = other.cover;
    g.order = other.order;
    g.enableRefresh = other.enableRefresh;
    g.show = other.show;
    g.bookSort = other.bookSort;
    g.isPrivate = other.isPrivate;
    return g;
  }
}
