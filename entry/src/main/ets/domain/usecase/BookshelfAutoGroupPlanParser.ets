import util from '@ohos.util';
import {
  BookshelfAutoGroupBook,
  BookshelfAutoGroupErrorReason,
  BookshelfAutoGroupException,
  BookshelfAutoGroupIgnoredBook,
  BookshelfAutoGroupPlan,
  BookshelfAutoGroupPlanBook,
  BookshelfAutoGroupPlanGroup,
} from '../model/BookshelfAutoGroup';

/**
 * 上游 domain/usecase/BookshelfAutoGroupPlanParser.kt（176 行）的 1:1 落地。
 *
 * 把模型返回的一坨文本解析成「分组计划」：从文本里找出**第一个形如计划的 JSON 对象**
 * （带 groups / ignoredBooks 字段，且存在的字段必须是数组）→ 按 promptId 映射回真实书 →
 * 每组内去重、组间同名合并（合并时复用已有组、reuseExisting 以首次出现为准）→
 * 没被任何组/忽略列表覆盖的书一律进 ignoredBooks（reason 空串）。
 *
 * TODO(接入)：
 *  1. 上游 GSON JsonParser/JsonObject → 本文件按「已知字段的 DTO 接口 + JSON.parse」实现，
 *     不使用索引签名（ArkTS 严格模式）；
 *  2. 上游 `kotlin.uuid.Uuid.random()` → 产品 util.generateRandomUUID(true)（与其它用例同口径）；
 *  3. 上游 `copy(...)`（group.copy(reuseExisting=...)/existing.copy(books=...)）→ 显式重建对象；
 *  4. 上游 internal class → export（便于测试与同目录复用）。
 */
interface RawBookEntry {
  id?: string;
  reason?: string;
}

interface RawGroupEntry {
  name?: string;
  description?: string;
  books?: RawBookEntry[];
}

interface RawPlan {
  groups?: RawGroupEntry[];
  ignoredBooks?: RawBookEntry[];
}

export class BookshelfAutoGroupPlanParser {
  static readonly MAX_GROUP_NAME_CHARS: number = 24;
  static readonly MAX_DESCRIPTION_CHARS: number = 120;
  static readonly MAX_REASON_CHARS: number = 60;
  static readonly SENTENCE_ENDINGS: string[] = ['。', '！', '？', '.', '!', '?'];

  parse(response: string, booksByPromptId: Map<string, BookshelfAutoGroupBook>,
    existingGroupNames: Set<string>): BookshelfAutoGroupPlan {
    const root: RawPlan = this.extractFirstPlanObject(response);
    const assignedIds: Set<string> = new Set<string>();
    const groups: BookshelfAutoGroupPlanGroup[] = [];

    if (root.groups !== undefined) {
      for (const groupEntry of root.groups) {
        const name: string | null = BookshelfAutoGroupPlanParser.groupName(groupEntry.name);
        if (name === null) {
          continue;
        }
        const books: BookshelfAutoGroupPlanBook[] = [];
        if (groupEntry.books !== undefined) {
          for (const bookEntry of groupEntry.books) {
            const promptId: string | undefined = bookEntry.id;
            if (promptId === undefined) {
              continue;
            }
            const book: BookshelfAutoGroupBook | undefined = booksByPromptId.get(promptId);
            if (book === undefined) {
              continue;
            }
            if (assignedIds.has(promptId)) {
              continue;
            }
            assignedIds.add(promptId);
            books.push(BookshelfAutoGroupPlanParser.makePlanBook(book,
              BookshelfAutoGroupPlanParser.toShortReason(bookEntry.reason)));
          }
        }
        if (books.length === 0) {
          continue;
        }
        const description: string = (groupEntry.description === undefined ? '' : groupEntry.description.trim())
          .slice(0, BookshelfAutoGroupPlanParser.MAX_DESCRIPTION_CHARS);
        groups.push(BookshelfAutoGroupPlanParser.makeGroup(util.generateRandomUUID(true), name, description,
          existingGroupNames.has(name), books));
      }
    }

    const ignored: BookshelfAutoGroupIgnoredBook[] = [];
    if (root.ignoredBooks !== undefined) {
      for (const ignoredEntry of root.ignoredBooks) {
        const promptId: string | undefined = ignoredEntry.id;
        if (promptId === undefined) {
          continue;
        }
        const book: BookshelfAutoGroupBook | undefined = booksByPromptId.get(promptId);
        if (book === undefined) {
          continue;
        }
        if (!assignedIds.has(promptId)) {
          assignedIds.add(promptId);
          ignored.push(BookshelfAutoGroupPlanParser.makeIgnoredBook(book,
            BookshelfAutoGroupPlanParser.toShortReason(ignoredEntry.reason)));
        }
      }
    }

    for (const promptId of booksByPromptId.keys()) {
      if (!assignedIds.has(promptId)) {
        assignedIds.add(promptId);
        const book: BookshelfAutoGroupBook | undefined = booksByPromptId.get(promptId);
        if (book !== undefined) {
          ignored.push(BookshelfAutoGroupPlanParser.makeIgnoredBook(book, ''));
        }
      }
    }
    return BookshelfAutoGroupPlanParser.makePlan(this.mergeGroups(groups, existingGroupNames), ignored);
  }

  /**
   * 上游 extractFirstPlanObject：从头扫每个 '{'，做「深度 + 字符串/转义」跟踪找到配平的片段，
   * 解析后若具备计划形状（groups / ignoredBooks 至少一个，且出现的是数组）就返回；
   * 全部候选都不合格 → 抛 InvalidResponse。
   */
  private extractFirstPlanObject(text: string): RawPlan {
    for (let start: number = 0; start < text.length; start++) {
      if (text.charAt(start) !== '{') {
        continue;
      }
      let depth: number = 0;
      let inString: boolean = false;
      let escaped: boolean = false;
      for (let index: number = start; index < text.length; index++) {
        const char: string = text.charAt(index);
        if (inString) {
          if (escaped) {
            escaped = false;
          } else if (char === '\\') {
            escaped = true;
          } else if (char === '"') {
            inString = false;
          }
          continue;
        }
        if (char === '"') {
          inString = true;
        } else if (char === '{') {
          depth++;
        } else if (char === '}') {
          depth--;
          if (depth === 0) {
            const candidate: RawPlan | null =
              BookshelfAutoGroupPlanParser.tryParsePlan(text.substring(start, index + 1));
            if (candidate !== null) {
              return candidate;
            }
            break;
          }
        }
      }
    }
    throw new BookshelfAutoGroupException(BookshelfAutoGroupErrorReason.InvalidResponse);
  }

  private static tryParsePlan(candidate: string): RawPlan | null {
    let parsed: RawPlan;
    try {
      parsed = JSON.parse(candidate) as RawPlan;
    } catch (err) {
      return null;
    }
    if (parsed === null || typeof parsed !== 'object') {
      return null;
    }
    const hasGroups: boolean = parsed.groups !== undefined;
    const hasIgnored: boolean = parsed.ignoredBooks !== undefined;
    if (!hasGroups && !hasIgnored) {
      return null;
    }
    if (hasGroups && !Array.isArray(parsed.groups)) {
      return null;
    }
    if (hasIgnored && !Array.isArray(parsed.ignoredBooks)) {
      return null;
    }
    return parsed;
  }

  /** 上游 mergeGroups：同名组合并 books，reuseExisting 以首次出现为准（由调用方按 existingNames 定）。 */
  private mergeGroups(groups: BookshelfAutoGroupPlanGroup[],
    existingNames: Set<string>): BookshelfAutoGroupPlanGroup[] {
    const groupsByName: Map<string, BookshelfAutoGroupPlanGroup> =
      new Map<string, BookshelfAutoGroupPlanGroup>();
    const order: string[] = [];
    for (const group of groups) {
      const existing: BookshelfAutoGroupPlanGroup | undefined = groupsByName.get(group.name);
      if (existing === undefined) {
        groupsByName.set(group.name, BookshelfAutoGroupPlanParser.makeGroup(group.key, group.name,
          group.description, existingNames.has(group.name), group.books));
        order.push(group.name);
      } else {
        const mergedBooks: BookshelfAutoGroupPlanBook[] = existing.books.slice();
        for (const book of group.books) {
          mergedBooks.push(book);
        }
        groupsByName.set(group.name, BookshelfAutoGroupPlanParser.makeGroup(existing.key, existing.name,
          existing.description, existing.reuseExisting, mergedBooks));
      }
    }
    const merged: BookshelfAutoGroupPlanGroup[] = [];
    for (const name of order) {
      const group: BookshelfAutoGroupPlanGroup | undefined = groupsByName.get(name);
      if (group !== undefined) {
        merged.push(group);
      }
    }
    return merged;
  }

  /** 规范模型只有字段+默认值（无位置构造参数），统一用 make 助手，不改规范类。 */
  private static makePlanBook(book: BookshelfAutoGroupBook,
    reason: string): BookshelfAutoGroupPlanBook {
    const planBook: BookshelfAutoGroupPlanBook = new BookshelfAutoGroupPlanBook();
    planBook.bookUrl = book.bookUrl;
    planBook.name = book.name;
    planBook.author = book.author;
    planBook.currentGroupNames = book.currentGroupNames;
    planBook.reason = reason;
    return planBook;
  }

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

  private static makeIgnoredBook(book: BookshelfAutoGroupBook,
    reason: string): BookshelfAutoGroupIgnoredBook {
    const ignoredBook: BookshelfAutoGroupIgnoredBook = new BookshelfAutoGroupIgnoredBook();
    ignoredBook.bookUrl = book.bookUrl;
    ignoredBook.name = book.name;
    ignoredBook.author = book.author;
    ignoredBook.reason = reason;
    return ignoredBook;
  }

  private static makePlan(groups: BookshelfAutoGroupPlanGroup[],
    ignoredBooks: BookshelfAutoGroupIgnoredBook[]): BookshelfAutoGroupPlan {
    const plan: BookshelfAutoGroupPlan = new BookshelfAutoGroupPlan();
    plan.groups = groups;
    plan.ignoredBooks = ignoredBooks;
    return plan;
  }

  private static groupName(raw: string | undefined): string | null {
    if (raw === undefined) {
      return null;
    }
    const trimmed: string = raw.trim().slice(0, BookshelfAutoGroupPlanParser.MAX_GROUP_NAME_CHARS);
    return trimmed.trim().length === 0 ? null : trimmed;
  }

  /** 上游 String?.toShortReason()：取第一个句末标点（含）为止，再多取也不超过 60 字。 */
  private static toShortReason(raw: string | undefined): string {
    const reason: string = raw === undefined ? '' : raw.trim();
    let sentenceEnd: number = -1;
    for (const ending of BookshelfAutoGroupPlanParser.SENTENCE_ENDINGS) {
      const index: number = reason.indexOf(ending);
      if (index >= 0 && (sentenceEnd < 0 || index < sentenceEnd)) {
        sentenceEnd = index;
      }
    }
    const cut: number = sentenceEnd >= 0 ? sentenceEnd + 1 : BookshelfAutoGroupPlanParser.MAX_REASON_CHARS;
    return reason.substring(0, cut).slice(0, BookshelfAutoGroupPlanParser.MAX_REASON_CHARS);
  }
}
