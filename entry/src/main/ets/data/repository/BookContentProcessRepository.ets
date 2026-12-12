import { BookContentProcess } from '../entities/BookContentProcess';
import { BookContentProcessGateway } from '../../domain/gateway/BookContentProcessGateway';

/**
 * 书籍内容处理（净化/替换规则）仓储契约 —— 上游 app/src/main/java/io/legado/app/data/repository/
 * BookContentProcessRepository.kt（50 行，实现 BookContentProcessGateway）。
 * 唯一实现：BookContentProcessRepositoryImpl.ets（docs/facts/reuse-index.json 族 repositoryImplSplit）。
 * 7 个方法面与 BookContentProcessGateway 一致，此处仅收敛命名。
 * TODO(依赖缺口)（实现侧保留）：chapterIndex 非空映射 -1；ContentProcessor.invalidateSemanticContent 三处失效调用。
 */
export interface BookContentProcessRepository extends BookContentProcessGateway {
}
