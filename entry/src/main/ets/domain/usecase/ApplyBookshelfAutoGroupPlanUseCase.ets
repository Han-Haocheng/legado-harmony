/**
 * 上游 domain/usecase/ApplyBookshelfAutoGroupPlanUseCase.kt（60 行）的 1:1 落地。
 *
 * TODO(接入): 上游 domain/model/BookshelfAutoGroup.kt 与 domain/gateway/BookshelfAutoGroupGateway.kt
 * 都未移植；本文件内联本用例用到的 5 个模型投影与一个网关端口（字段逐个对齐）。
 */
export class BookshelfAutoGroupPlanBook {
  bookUrl: string;
  name: string;
  author: string;
  currentGroupNames: string[];
  reason: string;

  constructor(bookUrl: string, name: string, author: string, currentGroupNames: string[],
    reason: string) {
    this.bookUrl = bookUrl;
    this.name = name;
    this.author = author;
    this.currentGroupNames = currentGroupNames;
    this.reason = reason;
  }
}

export class BookshelfAutoGroupPlanGroup {
  key: string;
  name: string;
  description: string;
  reuseExisting: boolean;
  books: BookshelfAutoGroupPlanBook[];

  constructor(key: string, name: string, description: string, reuseExisting: boolean,
    books: BookshelfAutoGroupPlanBook[]) {
    this.key = key;
    this.name = name;
    this.description = description;
    this.reuseExisting = reuseExisting;
    this.books = books;
  }
}

export class BookshelfAutoGroupIgnoredBook {
  bookUrl: string;
  name: string;
  author: string;
  reason: string;

  constructor(bookUrl: string, name: string, author: string, reason: string) {
    this.bookUrl = bookUrl;
    this.name = name;
    this.author = author;
    this.reason = reason;
  }
}

export class BookshelfAutoGroupPlan {
  groups: BookshelfAutoGroupPlanGroup[];
  ignoredBooks: BookshelfAutoGroupIgnoredBook[];

  constructor(groups: BookshelfAutoGroupPlanGroup[],
    ignoredBooks: BookshelfAutoGroupIgnoredBook[] = []) {
    this.groups = groups;
    this.ignoredBooks = ignoredBooks;
  }
}

export class BookshelfAutoGroupOptions {
  incrementalOnly: boolean;
  includeBookIntro: boolean;
  enableDeepThinking: boolean;

  constructor(incrementalOnly: boolean = true, includeBookIntro: boolean = false,
    enableDeepThinking: boolean = false) {
    this.incrementalOnly = incrementalOnly;
    this.includeBookIntro = includeBookIntro;
    this.enableDeepThinking = enableDeepThinking;
  }
}

export class BookshelfAutoGroupApplyResult {
  createdGroupCount: number;
  reusedGroupCount: number;
  updatedBookCount: number;
  ignoredBookCount: number;

  constructor(createdGroupCount: number, reusedGroupCount: number, updatedBookCount: number,
    ignoredBookCount: number) {
    this.createdGroupCount = createdGroupCount;
    this.reusedGroupCount = reusedGroupCount;
    this.updatedBookCount = updatedBookCount;
    this.ignoredBookCount = ignoredBookCount;
  }
}

export interface BookshelfAutoGroupGateway {
  applyPlan(plan: BookshelfAutoGroupPlan, options: BookshelfAutoGroupOptions): Promise<BookshelfAutoGroupApplyResult>;
}

export class ApplyBookshelfAutoGroupPlanUseCase {
  private static readonly MAX_GROUP_NAME_CHARS: number = 24;

  private readonly gateway: BookshelfAutoGroupGateway;

  constructor(gateway: BookshelfAutoGroupGateway) {
    this.gateway = gateway;
  }

  async execute(plan: BookshelfAutoGroupPlan,
    options: BookshelfAutoGroupOptions): Promise<BookshelfAutoGroupApplyResult> {
    const normalizedPlan: BookshelfAutoGroupPlan = this.normalize(plan);
    if (normalizedPlan.groups.length === 0) {
      throw new Error('No applicable grouping plan');
    }
    return this.gateway.applyPlan(normalizedPlan, options);
  }

  /** 组名 trim 后按 24 字截断；同名组合并；同一本书只进第一个组；ignored 去掉已分配的与重复的。 */
  normalize(plan: BookshelfAutoGroupPlan, existingGroupNames: Set<string> = new Set<string>()): BookshelfAutoGroupPlan {
    const assignedBookUrls: Set<string> = new Set<string>();
    const groupsByName: Map<string, BookshelfAutoGroupPlanGroup> = new Map<string, BookshelfAutoGroupPlanGroup>();
    for (const group of plan.groups) {
      const trimmed: string = group.name.trim();
      const name: string = trimmed.length > ApplyBookshelfAutoGroupPlanUseCase.MAX_GROUP_NAME_CHARS
        ? trimmed.substring(0, ApplyBookshelfAutoGroupPlanUseCase.MAX_GROUP_NAME_CHARS) : trimmed;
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
        groupsByName.set(name, new BookshelfAutoGroupPlanGroup(group.key, name, group.description,
          existingGroupNames.has(name), uniqueBooks));
      } else {
        groupsByName.set(name, new BookshelfAutoGroupPlanGroup(existing.key, name, existing.description,
          existingGroupNames.has(name), existing.books.concat(uniqueBooks)));
      }
    }
    const ignoredUrls: Set<string> = new Set<string>();
    const ignoredBooks: BookshelfAutoGroupIgnoredBook[] = [];
    for (const book of plan.ignoredBooks) {
      if (assignedBookUrls.has(book.bookUrl) || ignoredUrls.has(book.bookUrl)) {
        continue;
      }
      ignoredUrls.add(book.bookUrl);
      ignoredBooks.push(book);
    }
    return new BookshelfAutoGroupPlan(Array.from(groupsByName.values()), ignoredBooks);
  }
}
