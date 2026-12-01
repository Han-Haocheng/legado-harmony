import { PrivateAccessGateway } from '../../domain/gateway/PrivateAccessGateway';
import { PrivateAccessRepository } from './PrivateAccessRepository';
import { PrivateAccessState, PrivateBiometricStatus } from '../../domain/model/PrivateAccess';

/**
 * PrivateAccessRepositoryImpl —— 上游 data/repository/PrivateAccessRepository.kt:212
 * 「override fun isGrantedNow(bookUrl: String, group: Long): Boolean」的产品落地
 * （domain/gateway/PrivateAccessGateway.ets 里那条同步判定的实现类）。
 *
 * 判定逻辑照抄上游（原文）：
 *   PrivateAccessState(
 *       isUnlocked = unlockedFlow.value,
 *       grantedBookUrls = grantedBookUrlsFlow.value,
 *       grantedGroupIds = grantedGroupIdsFlow.value,
 *       // 读内存里的当前值而不是 flow：这个函数是同步的（AI 工具等同步路径要用）
 *       isEnabled = AppConfigStore.getBoolean(PRIVATE_ENABLED) ?: false,
 *   ).isTargetGranted(bookUrl, group)
 * 上游把求值委托给 PrivateAccessState.isTargetGranted（本端已逐项复刻：
 * domain/model/PrivateAccess.ets:102），本类只负责把宿主内存态装进 state，不复制判定规则。
 *
 * 与任务书假设的差异（以**上游**为准，是实测比对得到的，不是「找不到实现的最小语义」）：
 *   - groupMask 不是本类去 DAO 查出来的：它是调用方传进来的书籍分组位掩码。上游是同一条调用链 ——
 *     AiToolRepository.isReadable 先 bookDao.privateFacts(bookUrl)（data/entities/PrivateBookFacts.ets，
 *     一条 SQL 产出 isPrivate + groupMask），isPrivate 为真才把 facts.groupMask 传进来；
 *     本类只回答「这个分组/这本书此刻是否已获准吗」。
 *   - 因此本类不查 BookDao / BookGroupDao：上游 isGrantedNow 也不查；在这里再查一次会引入
 *     第二条私密判定路径（AGENTS.md §2「不另立一套规则」）。
 *
 * 依赖与写域：只读 data/repository/PrivateAccessRepository.ets 的进程内存态（解锁位 / 两个授权集合）
 * 与 PrivateAccessSettings.enabled（= 上游 PRIVATE_ENABLED 键的读口），本类不改任何状态、不落盘。
 */
export class PrivateAccessRepositoryImpl implements PrivateAccessGateway {
  /** 解锁态宿主（单实例，由 di/AppModule.ets 装配；本类不持有第二份状态） */
  private readonly accessRepository: PrivateAccessRepository;

  constructor(accessRepository: PrivateAccessRepository) {
    this.accessRepository = accessRepository;
  }

  /**
   * 上游只显式传 4 个字段，其余取 data class 默认值（hasPassword=false、
   * isAppStartVerified=false、biometricStatus=Unavailable、biometricEnabled=false）。
   * 本端 PrivateAccessState 构造参数是位置参数，故把 4 个默认值也写全，语义等价：
   * isTargetGranted 只读 isEnabled / isUnlocked / grantedBookUrls / grantedGroupIds 四项。
   */
  isGrantedNow(bookUrl: string, groupMask: number): boolean {
    const state: PrivateAccessState = new PrivateAccessState(
      this.accessRepository.isUnlockedNow(),
      false,
      false,
      PrivateBiometricStatus.Unavailable,
      false,
      this.accessRepository.getGrantedBookUrlsNow(),
      this.accessRepository.getGrantedGroupIdsNow(),
      this.accessRepository.readSettings().enabled);
    return state.isTargetGranted(bookUrl, groupMask);
  }
}
