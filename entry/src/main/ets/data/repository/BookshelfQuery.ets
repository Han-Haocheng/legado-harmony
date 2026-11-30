import { Book } from '../entities/Book';

/**
 * 书架「分组过滤 + 搜索匹配」的纯计算（数据面）。
 *
 * 上游口径（逐条对应，改这里前先看上游）：
 *   1. 分组过滤：data/dao/BookDao.kt:334
 *      `@Query("SELECT * FROM books WHERE (`group` & :group) > 0")`
 *      —— 书籍的分组是**位掩码**，不是单值；上游 1.0 历史表列名 `group` 在本端是 group_id。
 *      「全部」在本端用 groupId=0 表示（上游用负 id 的内置分组），0 恒匹配。
 *   2. 搜索匹配：ui/main/bookshelf/BookshelfViewModel.kt:1422 `BookShelfItem.matchesSearchKey`
 *      —— name / author / originName / kind / customTag 五个字段，忽略大小写。
 *
 * 为什么放在数据面：这两项都能脱离 UI 独立计算（三层口径 Q1），页面只消费结果，
 * 不再各自写一份判断（此前 BookshelfView/ShelfSearchView/BookshelfViewModel 各写了一份，
 * 字段数与位运算口径已经出现不一致）。纯函数无 RDB 依赖，可在 Node 里对拍。
 */
export class BookshelfQuery {
  /** 「全部」分组（本端约定 0；上游用 BookGroup.IdAll 等负 id） */
  static readonly GROUP_ALL: number = 0;

  /** 上游 `(group & :group) > 0`；groupId 为全部时恒真 */
  static matchesGroup(bookGroup: number, groupId: number): boolean {
    if (groupId === BookshelfQuery.GROUP_ALL) {
      return true;
    }
    return (bookGroup & groupId) !== 0;
  }

  /** 上游 matchesSearchKey：五个字段忽略大小写的包含匹配；空关键词恒真 */
  static matchesSearchKey(name: string, author: string, originName: string,
    kind: string | null, customTag: string | null, searchKey: string): boolean {
    const key: string = searchKey.trim().toLowerCase();
    if (key.length === 0) {
      return true;
    }
    if (name.toLowerCase().indexOf(key) >= 0) {
      return true;
    }
    if (author.toLowerCase().indexOf(key) >= 0) {
      return true;
    }
    if (originName.toLowerCase().indexOf(key) >= 0) {
      return true;
    }
    if (kind !== null && kind.toLowerCase().indexOf(key) >= 0) {
      return true;
    }
    if (customTag !== null && customTag.toLowerCase().indexOf(key) >= 0) {
      return true;
    }
    return false;
  }

  /** Book 行的「分组 + 搜索」过滤，保持入参顺序（排序由 BookshelfRepository 负责） */
  static filterBooks(books: Book[], groupId: number, searchKey: string): Book[] {
    const out: Book[] = [];
    for (const book of books) {
      if (!BookshelfQuery.matchesGroup(book.groupId, groupId)) {
        continue;
      }
      const kind: string | null = book.kind;
      const customTag: string | null = book.customTag;
      if (!BookshelfQuery.matchesSearchKey(book.name, book.author, book.originName, kind, customTag, searchKey)) {
        continue;
      }
      out.push(book);
    }
    return out;
  }
}
