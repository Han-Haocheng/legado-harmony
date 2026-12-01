/**
 * 书架自动分组领域模型。逐项取自上游 `domain/model/BookshelfAutoGroup.kt`（86 行）：
 * 6 个 data class + 4 个计划/结果类 + 1 个 enum + 1 个异常类，字段名与默认值 1:1。
 *
 * TODO(C 类平台差异)：上游分组位图是 `Long`（64 位，Long.MIN_VALUE 为私有组保留位）；
 *   产品 `BookGroup.groupId` 是 ArkTS `number`（位运算按 32 位，2^63 无法精确表示）。
 *   本文件的模型只承载值，不做位运算；位图语义见 BookshelfAutoGroupRepository 的 TODO。
 * TODO(实现差异)：上游异常继承 IllegalStateException；ArkTS 只能继承 Error，reason 字段保留。
 */
export class BookshelfAutoGroupBook {
  bookUrl: string = '';
  name: string = '';
  author: string = '';
  intro: string = '';
  kind: string = '';
  currentGroupNames: string[] = [];
}

export class BookshelfAutoGroupSource {
  books: BookshelfAutoGroupBook[] = [];
  existingGroupNames: string[] = [];

  /** 上游 val bookCount: Int */
  get bookCount(): number {
    return this.books.length;
  }

  /** 上游 val groupedBookCount: Int */
  get groupedBookCount(): number {
    return this.books.filter((book: BookshelfAutoGroupBook) => book.currentGroupNames.length > 0).length;
  }
}

export class BookshelfAutoGroupPreflight {
  analyzedBookCount: number = 0;
  effectiveInputCharLimit: number = 0;
  estimatedRequestCount: number = 0;
}

export class BookshelfAutoGroupOptions {
  incrementalOnly: boolean = true;
  includeBookIntro: boolean = false;
  enableDeepThinking: boolean = false;
}

export class BookshelfAutoGroupProgress {
  currentBatch: number = 0;
  totalBatches: number = 0;
}

export class BookshelfAutoGroupErrorReason {
  static readonly EmptyBookshelf: string = 'EmptyBookshelf';
  static readonly MissingModel: string = 'MissingModel';
  static readonly CapacityTooSmall: string = 'CapacityTooSmall';
  static readonly GroupCapacityExceeded: string = 'GroupCapacityExceeded';
  static readonly InvalidResponse: string = 'InvalidResponse';
}

export class BookshelfAutoGroupException extends Error {
  readonly reason: string;

  constructor(reason: string, message: string = '') {
    super(message);
    this.reason = reason;
  }
}

export class BookshelfAutoGroupPlanBook {
  bookUrl: string = '';
  name: string = '';
  author: string = '';
  currentGroupNames: string[] = [];
  reason: string = '';
}

export class BookshelfAutoGroupPlanGroup {
  key: string = '';
  name: string = '';
  description: string = '';
  reuseExisting: boolean = false;
  books: BookshelfAutoGroupPlanBook[] = [];
}

export class BookshelfAutoGroupIgnoredBook {
  bookUrl: string = '';
  name: string = '';
  author: string = '';
  reason: string = '';
}

export class BookshelfAutoGroupPlan {
  groups: BookshelfAutoGroupPlanGroup[] = [];
  ignoredBooks: BookshelfAutoGroupIgnoredBook[] = [];

  /** 上游 val assignedBookCount: Int */
  get assignedBookCount(): number {
    let total = 0;
    for (const group of this.groups) total += group.books.length;
    return total;
  }

  /** 上游 val newGroupCount: Int */
  get newGroupCount(): number {
    return this.groups.filter((group: BookshelfAutoGroupPlanGroup) => !group.reuseExisting).length;
  }
}

export class BookshelfAutoGroupApplyResult {
  createdGroupCount: number = 0;
  reusedGroupCount: number = 0;
  updatedBookCount: number = 0;
  ignoredBookCount: number = 0;
}
