import { Book } from '../entities/Book';
import { BookGroup } from '../entities/BookGroup';
import { BookDao } from '../dao/BookDao';
import { BookGroupDao } from '../dao/BookGroupDao';
import { AppDatabase } from '../AppDatabase';
import { BookshelfAutoGroupGateway } from '../../domain/gateway/BookshelfAutoGroupGateway';
import {
  BookshelfAutoGroupApplyResult,
  BookshelfAutoGroupBook,
  BookshelfAutoGroupErrorReason,
  BookshelfAutoGroupException,
  BookshelfAutoGroupOptions,
  BookshelfAutoGroupPlan,
  BookshelfAutoGroupPlanGroup,
  BookshelfAutoGroupSource
} from '../../domain/model/BookshelfAutoGroup';

/**
 * 书架自动分组（读源 + 原子落盘）。上游：`app/src/main/java/io/legado/app/data/repository/BookshelfAutoGroupRepository.kt`（176 行）。
 *
 * 1:1 口径：loadSource / applyPlan 的分支顺序、过滤条件、计数口径逐条对齐：
 *   - loadSource：只取用户组且非私有组做 existingGroupNames；书籍过滤 isNotShelf 与私有组位，按 name→author 排序；
 *   - applyPlan：先解析现有行（避免计划过期造空组）、增量模式跳过已入公共组的书、容量检查（位图剩余）、
 *     建组前清历史位、只替换公共组成员关系（保留私有位），最后统计 created/reused/updated/ignored。
 * TODO(依赖缺口)：缺 AppDatabase.withTransaction（产品 AppDatabase 无实例句柄）→ applyPlan 未包事务，
 *   中途抛错会留下部分写入；等事务能力落地后包一层。
 * TODO(C 类平台差异)：上游位图是 Long（64 位）；产品 BookGroupDao 用 number + 位运算（32 位上界），
 *   本文件的 privateGroupMask/publicGroupMask 沿用同一约定（与 BookGroupDaoImpl.getUnusedId 同限），
 *   超过 2^31 的组位会退化，MAX_USER_GROUPS 仍按上游 64 记录语义。
 * TODO(实现差异)：上游 `BookshelfAutoGroupErrorReason` 是 enum，本端用字符串常量类承载（ArkTS 侧 enum 可用，
 *   此处为与 domain/model 其它常量类一致而用常量），比较用字符串相等。
 */
export class BookshelfAutoGroupRepository implements BookshelfAutoGroupGateway {
  private static readonly MAX_INTRO_CHARS: number = 320;
  private static readonly MAX_USER_GROUPS: number = 64;
  /** Kotlin Long.MIN_VALUE（私有组保留位） */
  private static readonly LONG_MIN_VALUE: number = -9223372036854775808;

  private readonly bookDao: BookDao;
  private readonly bookGroupDao: BookGroupDao;

  constructor(bookDao: BookDao, bookGroupDao: BookGroupDao) {
    this.bookDao = bookDao;
    this.bookGroupDao = bookGroupDao;
  }

  /** 上游 override suspend fun loadSource(): BookshelfAutoGroupSource */
  async loadSource(): Promise<BookshelfAutoGroupSource> {
    const allGroups: BookGroup[] = await this.bookGroupDao.queryAll();
    const publicGroups: BookGroup[] = allGroups.filter((group: BookGroup) =>
      BookshelfAutoGroupRepository.isUserGroup(group) && !group.isPrivate);
    let privateGroupMask: number = 0;
    for (const group of allGroups) {
      if (BookshelfAutoGroupRepository.isUserGroup(group) && group.isPrivate) {
        privateGroupMask = privateGroupMask | group.groupId; // TODO(C 类)：32 位退化，见文件头
      }
    }
    const allBooks: Book[] = await this.bookDao.getAll();
    const books: Book[] = allBooks
      .filter((book: Book) => !Book.isNotShelf(book))
      // Private shelf metadata must not be sent to an external AI provider.
      .filter((book: Book) => (book.group & privateGroupMask) === 0)
      .sort((left: Book, right: Book): number => {
        if (left.name !== right.name) return left.name < right.name ? -1 : 1;
        if (left.author !== right.author) return left.author < right.author ? -1 : 1;
        return 0;
      });

    const source = new BookshelfAutoGroupSource();
    for (const book of books) {
      const item = new BookshelfAutoGroupBook();
      item.bookUrl = book.bookUrl;
      item.name = book.name;
      item.author = book.author;
      item.intro = BookshelfAutoGroupRepository.groupingIntro(book);
      item.kind = book.customTag !== null ? book.customTag : (book.kind !== null ? book.kind : '');
      item.currentGroupNames = await this.bookGroupDao.getGroupNames(book.group);
      source.books.push(item);
    }
    for (const group of publicGroups) {
      if (group.groupName !== undefined && group.groupName.trim().length > 0) {
        source.existingGroupNames.push(group.groupName);
      }
    }
    return source;
  }

  /** 上游 override suspend fun applyPlan(plan, options): BookshelfAutoGroupApplyResult */
  async applyPlan(plan: BookshelfAutoGroupPlan,
                  options: BookshelfAutoGroupOptions): Promise<BookshelfAutoGroupApplyResult> {
    const allGroups: BookGroup[] = await this.bookGroupDao.queryAll();
    let privateGroupMask: number = 0;
    let publicGroupMask: number = 0;
    for (const group of allGroups) {
      if (BookshelfAutoGroupRepository.isUserGroup(group)) {
        if (group.isPrivate) {
          privateGroupMask = privateGroupMask | group.groupId;
        } else {
          publicGroupMask = publicGroupMask | group.groupId;
        }
      }
    }
    const existingGroups: Map<string, BookGroup> = new Map<string, BookGroup>();
    for (const group of allGroups) {
      if (BookshelfAutoGroupRepository.isUserGroup(group) && !group.isPrivate) {
        existingGroups.set(group.groupName, group);
      }
    }
    let createdGroupCount: number = 0;
    let reusedGroupCount: number = 0;
    let skippedBookCount: number = 0;

    // Resolve current rows before creating groups so stale plans cannot create empty groups.
    const applicableGroups: Array<[BookshelfAutoGroupPlanGroup, Book[]]> = [];
    for (const group of plan.groups) {
      const books: Book[] = [];
      for (const plannedBook of group.books) {
        const entity: Book | null = await this.bookDao.getBook(plannedBook.bookUrl);
        // Re-check membership because the user may have grouped the book after analysis.
        const shouldSkip: boolean = entity === null
          || (options.incrementalOnly && (entity.group & publicGroupMask) !== 0);
        if (shouldSkip) {
          skippedBookCount = skippedBookCount + 1;
        } else {
          books.push(entity as Book);
        }
      }
      if (books.length > 0) applicableGroups.push([group, books]);
    }

    const newGroupNames: Set<string> = new Set<string>();
    for (const entry of applicableGroups) {
      newGroupNames.add(entry[0].name);
    }
    let newGroupCount: number = 0;
    newGroupNames.forEach((name: string) => {
      if (!existingGroups.has(name)) newGroupCount = newGroupCount + 1;
    });
    let occupiedGroupBits: number = 0;
    for (const group of allGroups) {
      if (BookshelfAutoGroupRepository.isUserGroup(group)) occupiedGroupBits = occupiedGroupBits + 1;
    }
    const availableGroupBits: number = Math.max(BookshelfAutoGroupRepository.MAX_USER_GROUPS - occupiedGroupBits, 0);
    if (newGroupCount > availableGroupBits) {
      throw new BookshelfAutoGroupException(BookshelfAutoGroupErrorReason.GroupCapacityExceeded);
    }

    const targetGroupIds: Map<string, number> = new Map<string, number>();
    const updates: Book[] = [];
    // 建组 + 批量归组放同一个事务：改前两条写路径各自提交，中途失败会留下
    // 「空分组」（book_groups 有行、没有任何 books.groupId 指它），
    // 以及 removeGroup(newGroupId) 与 insert(newGroup) 之间失败 → 历史组 id 的成员清掉了、组却没建。
    await AppDatabase.withTransaction(async (): Promise<void> => {
      for (const entry of applicableGroups) {
        const group: BookshelfAutoGroupPlanGroup = entry[0];
        const existing: BookGroup | undefined = existingGroups.get(group.name);
        let groupId: number = 0;
        if (existing !== undefined) {
          reusedGroupCount = reusedGroupCount + 1;
          groupId = existing.groupId;
        } else {
          const newGroupId: number = await this.bookGroupDao.getUnusedId();
          // A zero id means all group bits are already occupied; Long.MIN_VALUE is the reserved
          // private-group bit and must not back a public group.
          if (newGroupId === 0 || newGroupId === BookshelfAutoGroupRepository.LONG_MIN_VALUE) {
            throw new BookshelfAutoGroupException(BookshelfAutoGroupErrorReason.GroupCapacityExceeded);
          }
          const newGroup = new BookGroup();
          newGroup.groupId = newGroupId;
          newGroup.groupName = group.name;
          newGroup.order = (await this.bookGroupDao.maxOrder()) + 1;
          newGroup.enableRefresh = true;
          newGroup.show = true;
          newGroup.bookSort = -1;
          newGroup.isPrivate = false;
          // Clear any stale bit before reusing a historical group id.
          await this.bookDao.removeGroup(newGroupId);
          await this.bookGroupDao.insert(newGroup);
          existingGroups.set(group.name, newGroup);
          createdGroupCount = createdGroupCount + 1;
          groupId = newGroupId;
        }
        targetGroupIds.set(group.key, groupId);
      }

      for (const entry of applicableGroups) {
        const group: BookshelfAutoGroupPlanGroup = entry[0];
        const books: Book[] = entry[1];
        const targetGroupId: number | undefined = targetGroupIds.get(group.key);
        if (targetGroupId === undefined) continue;
        for (const entity of books) {
          // Auto-grouping replaces public memberships but never removes private ones.
          const updatedGroup: number = (entity.group & privateGroupMask) | targetGroupId;
          if (entity.group !== updatedGroup) {
            const copy: Book = Book.copyOf(entity);
            copy.group = updatedGroup;
            updates.push(copy);
          }
        }
      }
      if (updates.length > 0) {
        await this.bookDao.update(updates);
      }
    });

    const result = new BookshelfAutoGroupApplyResult();
    result.createdGroupCount = createdGroupCount;
    result.reusedGroupCount = reusedGroupCount;
    result.updatedBookCount = updates.length;
    result.ignoredBookCount = plan.ignoredBooks.length + skippedBookCount;
    return result;
  }

  /** 上游 private fun Book.groupingIntro(): String */
  private static groupingIntro(book: Book): string {
    const raw: string = book.customIntro !== null && book.customIntro !== undefined
      ? book.customIntro
      : (book.intro !== null && book.intro !== undefined
        ? book.intro
        : (book.listIntro !== null && book.listIntro !== undefined ? book.listIntro : ''));
    const collapsed: string = raw.replace(/\s+/g, ' ');
    return collapsed.substring(0, BookshelfAutoGroupRepository.MAX_INTRO_CHARS);
  }

  /** 上游 private fun BookGroup.isUserGroup(): Boolean */
  private static isUserGroup(group: BookGroup): boolean {
    return group.groupId > 0 || group.groupId === BookshelfAutoGroupRepository.LONG_MIN_VALUE;
  }
}
