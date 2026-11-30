import {
  BookshelfAutoGroupApplyResult,
  BookshelfAutoGroupOptions,
  BookshelfAutoGroupPlan,
  BookshelfAutoGroupSource
} from '../model/BookshelfAutoGroup';

/** 逐项取自上游 `domain/gateway/BookshelfAutoGroupGateway.kt`（17 行）。 */
export interface BookshelfAutoGroupGateway {
  loadSource(): Promise<BookshelfAutoGroupSource>;

  /** Applies the complete plan atomically. */
  applyPlan(plan: BookshelfAutoGroupPlan, options: BookshelfAutoGroupOptions): Promise<BookshelfAutoGroupApplyResult>;
}
