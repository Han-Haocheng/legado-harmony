import { BookCacheCleanupGateway } from '../../domain/gateway/BookCacheCleanupGateway';

/**
 * 缓存清理仓储契约 —— 上游 app/src/main/java/io/legado/app/data/repository/BookCacheCleanupRepository.kt（20 行，
 * 实现 BookCacheCleanupGateway）。
 * 唯一实现：BookCacheCleanupRepositoryImpl.ets（docs/facts/reuse-index.json 族 repositoryImplSplit）。
 * 两个方法面与 BookCacheCleanupGateway 一致（clearAll / clear），此处仅收敛命名。
 */
export interface BookCacheCleanupRepository extends BookCacheCleanupGateway {
}
