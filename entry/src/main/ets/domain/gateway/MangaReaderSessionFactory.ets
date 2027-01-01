import { MangaReaderSession } from './MangaReaderSession';

/**
 * MangaReaderSessionFactory —— 上游 domain/gateway/MangaReaderSessionFactory.kt（5 行，1 个方法）逐项复刻。
 *
 * 形态差异：上游是 fun interface（SAM 单抽象方法接口）；ArkTS 没有函数式接口语法，落成单方法 interface，
 * 实现方按对象字面量或类实现 create()。
 */
export interface MangaReaderSessionFactory {
  /** 上游 fun create(): MangaReaderSession */
  create(): MangaReaderSession;
}
