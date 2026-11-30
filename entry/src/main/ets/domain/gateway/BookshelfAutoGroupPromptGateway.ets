import { BookshelfAutoGroupPromptText } from '../model/BookshelfAutoGroupPromptText';

/**
 * BookshelfAutoGroupPromptGateway —— 上游 domain/gateway/BookshelfAutoGroupPromptGateway.kt（8 行，1 个方法）逐项复刻。
 *
 * 上游注释（语义要保留）：prompt 文本按当前应用语言**按需解析**，不要在构造期缓存
 * （否则切语言后提示词不跟着变）。
 */
export interface BookshelfAutoGroupPromptGateway {
  /** 上游 fun getPromptText(): BookshelfAutoGroupPromptText */
  getPromptText(): BookshelfAutoGroupPromptText;
}
