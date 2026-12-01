import { MangaReaderSession } from './MangaReaderSession';

/**
 * MangaReaderSessionFactory —— 上游 domain/gateway/MangaReaderSessionFactory.kt（5 行，1 个方法）逐项复刻。
 *
 * 形态差异：上游是 Kotlin 的 `fun interface`（SAM，可直接传 lambda），ArkTS 没有 SAM 自动转换，
 * 实现侧需要用类/对象显式满足本接口；方法形状（无参、返回会话）不变。
 */
export interface MangaReaderSessionFactory {
  /** 上游 fun create(): MangaReaderSession */
  create(): MangaReaderSession;
}
