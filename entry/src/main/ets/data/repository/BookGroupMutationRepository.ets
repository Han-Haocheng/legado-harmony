import { BookGroupMutationGateway } from '../../domain/gateway/BookGroupMutationGateway';

/**
 * 分组变更（建组/改组/规则增删）契约 —— 上游 app/src/main/java/io/legado/app/data/repository/
 * BookGroupMutationRepository.kt（123 行，实现 BookGroupMutationGateway）。
 * 唯一实现：BookGroupMutationRepositoryImpl.ets（docs/facts/reuse-index.json 族 repositoryImplSplit）。
 * 5 个方法面与 BookGroupMutationGateway 一致（addGroup/saveGroup/saveTagGroupRule/
 * deleteTagGroupRule/deleteGroup），此处仅收敛命名。
 * TODO(依赖缺口)（实现侧保留）：withTransaction 未转写；TagGroupRuleApplier.applyInCurrentTransaction 留 TODO。
 */
export interface BookGroupMutationRepository extends BookGroupMutationGateway {
}
