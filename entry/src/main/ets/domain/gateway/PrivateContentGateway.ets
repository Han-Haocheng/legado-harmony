import { PrivateBookFacts } from '../../data/entities/PrivateBookFacts';

/**
 * PrivateContentGateway —— 上游 domain/gateway/PrivateContentGateway.kt（39 行，5 个方法）逐项复刻。
 *
 * 上游注释（语义要保留）：私密判定取并集——书籍自身被标记私密，或书籍属于任一私密分组；
 * 判定所需数据源都在数据层组装，UI 只消费结果。
 *
 * 形态差异：Flow<Set<String>> -> Promise<string[]>（一次性快照）；suspend -> async；
 * 上游 isBookPrivate 带默认实现（= factsOf(bookUrl).isPrivate），ArkTS 接口不能写默认体，
 * 因此这里只声明签名，实现侧按同一表达式提供（不是 TODO，是接口形态限制）。
 */
export interface PrivateContentGateway {
  /** 上游 fun flowPrivateBookUrls(): Flow<Set<String>> —— 被单独标记私密的书籍 url */
  flowPrivateBookUrls(): Promise<string[]>;

  /** 上游 suspend fun factsOf(bookUrl: String): PrivateBookFacts */
  factsOf(bookUrl: string): Promise<PrivateBookFacts>;

  /** 上游 suspend fun factsOfByName(name: String, author: String): PrivateBookFacts?（反查不到返回 null） */
  factsOfByName(name: string, author: string): Promise<PrivateBookFacts | null>;

  /** 上游 suspend fun isBookPrivate(bookUrl: String): Boolean = factsOf(bookUrl).isPrivate */
  isBookPrivate(bookUrl: string): Promise<boolean>;

  /** 上游 suspend fun setBooksPrivate(bookUrls: Set<String>, isPrivate: Boolean) */
  setBooksPrivate(bookUrls: string[], isPrivate: boolean): Promise<void>;
}
