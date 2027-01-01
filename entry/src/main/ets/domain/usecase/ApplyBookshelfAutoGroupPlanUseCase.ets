import { BookshelfAutoGroupGateway } from '../gateway/BookshelfAutoGroupGateway';
import {
  BookshelfAutoGroupApplyResult,
  BookshelfAutoGroupIgnoredBook,
  BookshelfAutoGroupOptions,
  BookshelfAutoGroupPlan,
  BookshelfAutoGroupPlanBook,
  BookshelfAutoGroupPlanGroup,
} from '../model/BookshelfAutoGroup';

/**
 * 上游 domain/usecase/ApplyBookshelfAutoGroupPlanUseCase.kt（60 行）的 1:1 落地。
 *
 * 形态差异：suspend→async；`require(...) { msg }`→`throw new Error(msg)`；
 * data class `copy`→逐字段复制（新建对象，不改入参）。
 */
export class ApplyBookshelfAutoGroupPlanUseCase {
  private static readonly MAX_GROUP_NAME_CHARS: number = 24;
  private readonly gateway: BookshelfAutoGroupGateway;

  constructor(gateway: BookshelfAutoGroupGateway) {
    this.gateway = gateway;
  }

  async execute(plan: BookshelfAutoGroupPlan, options: BookshelfAutoGroupOptions): Promise<BookshelfAutoGroupApplyResult> {
    const normalizedPlan: BookshelfAutoGroupPlan = this.normalize(plan);
    if (normalizedPlan.groups.length === 0) {
      throw new Error('No applicable grouping plan');
    }
    return await this.gateway.applyPlan(normalizedPlan, options);
  }

  normalize(plan: BookshelfAutoGroupPlan, existingGroupNames: Set<string> = new Set<string>()): BookshelfAutoGroupPlan {
    const assignedBookUrls: Set<string> = new Set<string>();
    const groupsByName: Map<string, BookshelfAutoGroupPlanGroup> = new Map<string, BookshelfAutoGroupPlanGroup>();
    for (const group of plan.groups) {
      const name: string = group.name.trim().substring(0, ApplyBookshelfAutoGroupPlanUseCase.MAX_GROUP_NAME_CHARS);
      if (name.length === 0) {
        continue;
      }
      const uniqueBooks: BookshelfAutoGroupPlanBook[] = [];
      for (const book of group.books) {
        if (!assignedBookUrls.has(book.bookUrl)) {
          assignedBookUrls.add(book.bookUrl);
          uniqueBooks.push(book);
        }
      }
      if (uniqueBooks.length === 0) {
        continue;
      }
      const existing: BookshelfAutoGroupPlanGroup | undefined = groupsByName.get(name);
      if (existing === undefined) {
        groupsByName.set(name, ApplyBookshelfAutoGroupPlanUseCase.copyGroup(group, name, uniqueBooks,
          existingGroupNames.has(name)));
      } else {
        const books: BookshelfAutoGroupPlanBook[] = [];
        for (const book of existing.books) {
          books.push(book);
        }
        for (const book of uniqueBooks) {
          books.push(book);
        }
        groupsByName.set(name, ApplyBookshelfAutoGroupPlanUseCase.copyGroup(existing, existing.name, books,
          existingGroupNames.has(name)));
      }
    }
    const ignoredBookUrls: Set<string> = new Set<string>();
    const ignoredBooks: BookshelfAutoGroupIgnoredBook[] = [];
    for (const book of plan.ignoredBooks) {
      if (!assignedBookUrls.has(book.bookUrl) && !ignoredBookUrls.has(book.bookUrl)) {
        ignoredBookUrls.add(book.bookUrl);
        ignoredBooks.push(book);
      }
    }
    const groups: BookshelfAutoGroupPlanGroup[] = [];
    groupsByName.forEach((group: BookshelfAutoGroupPlanGroup) => {
      groups.push(group);
    });
    const result: BookshelfAutoGroupPlan = new BookshelfAutoGroupPlan();
    result.groups = groups;
    result.ignoredBooks = ignoredBooks;
    return result;
  }

  private static copyGroup(group: BookshelfAutoGroupPlanGroup, name: string,
    books: BookshelfAutoGroupPlanBook[], reuseExisting: boolean): BookshelfAutoGroupPlanGroup {
    const copied: BookshelfAutoGroupPlanGroup = new BookshelfAutoGroupPlanGroup();
    copied.key = group.key;
    copied.name = name;
    copied.description = group.description;
    copied.reuseExisting = reuseExisting;
    copied.books = books;
    return copied;
  }
}
