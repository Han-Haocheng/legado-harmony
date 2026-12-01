import {
  BookshelfAutoGroupApplyResult,
  BookshelfAutoGroupIgnoredBook,
  BookshelfAutoGroupOptions,
  BookshelfAutoGroupPlan,
  BookshelfAutoGroupPlanBook,
  BookshelfAutoGroupPlanGroup,
} from '../model/BookshelfAutoGroup';
import { BookshelfAutoGroupGateway } from '../gateway/BookshelfAutoGroupGateway';

/**
 * 上游 domain/usecase/ApplyBookshelfAutoGroupPlanUseCase.kt（60 行）的 1:1 落地。
 *
 * 模型与端口用规范定义，不再内联：
 *  - `domain/model/BookshelfAutoGroup.ets`（Plan / PlanGroup / PlanBook / IgnoredBook / Options / ApplyResult）；
 *  - `domain/gateway/BookshelfAutoGroupGateway.ets`（loadSource + applyPlan）。
 *
 * 形态差异：规范模型是「字段 + 默认值」的类（上游 data class 的等价物），没有位置构造参数，
 * 本文件用 makeGroup / makePlan 两个私有助手按字段赋值后返回；**对外方法名与签名不变**。
 */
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
  normalize(plan: BookshelfAutoGroupPlan,
    existingGroupNames: Set<string> = new Set<string>()): BookshelfAutoGroupPlan {
    const assignedBookUrls: Set<string> = new Set<string>();
    const groupsByName: Map<string, BookshelfAutoGroupPlanGroup> =
      new Map<string, BookshelfAutoGroupPlanGroup>();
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
        groupsByName.set(name, ApplyBookshelfAutoGroupPlanUseCase.makeGroup(group.key, name,
          group.description, existingGroupNames.has(name), uniqueBooks));
      } else {
        groupsByName.set(name, ApplyBookshelfAutoGroupPlanUseCase.makeGroup(existing.key, name,
          existing.description, existingGroupNames.has(name), existing.books.concat(uniqueBooks)));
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
    return ApplyBookshelfAutoGroupPlanUseCase.makePlan(Array.from(groupsByName.values()), ignoredBooks);
  }

  /** 上游 BookshelfAutoGroupPlanGroup(...) 的等价构造（规范模型没有位置构造参数）。 */
  private static makeGroup(key: string, name: string, description: string, reuseExisting: boolean,
    books: BookshelfAutoGroupPlanBook[]): BookshelfAutoGroupPlanGroup {
    const group: BookshelfAutoGroupPlanGroup = new BookshelfAutoGroupPlanGroup();
    group.key = key;
    group.name = name;
    group.description = description;
    group.reuseExisting = reuseExisting;
    group.books = books;
    return group;
  }

  private static makePlan(groups: BookshelfAutoGroupPlanGroup[],
    ignoredBooks: BookshelfAutoGroupIgnoredBook[]): BookshelfAutoGroupPlan {
    const plan: BookshelfAutoGroupPlan = new BookshelfAutoGroupPlan();
    plan.groups = groups;
    plan.ignoredBooks = ignoredBooks;
    return plan;
  }
}
