/**
 * PrivateAccessGateway —— 上游 domain/gateway/PrivateAccessGateway.kt（80 行：state / settings /
 * updateSettings / verifyPassword / verifyPasswordOnly / revoke / isGrantedNow /
 * disableBiometricShortcut / storeBiometricEnvelope / refreshBiometricStatus）。
 *
 * 本文件只搬「同步判定」这一条 isGrantedNow。理由（不是懒，是不造透传替身）：上游其余成员
 * 全都依赖 Flow（state / settings 两条流）与验证链路（help/security/PrivatePasswordCipher、
 * BiometricUnlockLauncher、PrivateAccessState 的组合流），本端这些依赖尚未移植；先占位只会
 * 得到「调用即假成功」的壳。唯一有真实调用方的是 isGrantedNow：data/repository/AiToolRepository.ets
 * 的私密书守卫必须在同步路径里回答「这目标此刻是否获准」（上游注释原文：给必须同步返回的路径用，
 * 只读内存里的授权集合，不查盘、不做 IO）。其余成员的补齐位置见
 * data/repository/PrivateAccessRepository.ets 文件头的 TODO 段。
 *
 * 声明来源：原先就地写在 data/repository/AiToolRepository.ets:41（带 TODO(依赖缺口)），
 * 本文件搬出后 AiToolRepository 改为 import。方法签名逐字未改：
 *   isGrantedNow(bookUrl: string, groupMask: number): boolean
 * 上游 group: Long -> 本端 number（书籍分组位掩码；位运算按 32 位有符号执行，与
 * domain/model/PrivateAccess.ets 的 isTargetGranted / isPrivateBook 一致）。
 */
export interface PrivateAccessGateway {
  /**
   * 同步判定「这个目标此刻是否已获准」。
   *
   * 上游注释（语义保留）：给必须同步返回的路径用（AI 工具同步拼字符串、等不了挂起调用）；
   * 只读内存里的授权集合，不查盘、不做 IO；判定复用 PrivateAccessState.isTargetGranted，不另立一套规则。
   */
  isGrantedNow(bookUrl: string, groupMask: number): boolean;
}
