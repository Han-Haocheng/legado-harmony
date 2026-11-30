import { AppConfigStore } from '../../help/config/AppConfigStore';
import { ConfigValue } from '../../help/config/ConfigPrefs';
import { LocalPreferenceKeys } from '../../constant/LocalPreferenceKeys';
import { PrivateAccessSettings } from '../../help/config/settings/PrivateAccessSettings';
import { PrivateUnlockScope } from '../../help/config/settings/SettingsEnums';
import { SettingsRepository } from '../SettingsRepository';

/**
 * 上游 data/repository/PrivateAccessRepository.kt（320 行）—— 私密内容解锁状态宿主。
 *
 * 解锁状态只放在进程内存里：进程重启即回到锁定态，符合「一次启动验证一次」的约定，不做超时、不做切后台重锁。
 * 两种读写路径并存是有意的：设置项走 settings 的 flow（要把变化推给界面），凭据（salt / 校验值 / 信封）
 * 走 AppConfigStore 直读写 —— 它们是「校验时读一次」的短值，不需要被观察。
 *
 * 本端能落的部分（与上游逐字对齐）：
 *   - updateSettings（6 个键一次落盘）、readSettings（经 PrivateAccessSettings.read）、
 *     lock()、onAppBackground()、以及进程内存态的解锁 / 启动门槛 / 按书 / 按组授权集合。
 *
 * 尚未移植、按「不造透传替身」留 TODO 的部分：
 *   - domain/gateway/PrivateAccessGateway 的其余成员（isGrantedNow 已由 data/repository/PrivateAccessRepositoryImpl.ets
 *     实现；state / settings / verifyPassword / revoke 等仍缺）→ 本类暂不 implements
 *   - domain/model/PrivateAccessState、PrivateBiometricStatus、PrivateUnlockTarget（本端 domain/model 无对应文件）
 *   - help/security/PrivatePasswordCipher（盐 / 校验值 / 信封校验）、help/security/BiometricUnlockLauncher（生物识别探测）
 *   - 上游 state / settings 两条 Flow：本端无 Flow，且 gateway 未定，先只提供内存态读取口，接入时按端口形状补
 *     （可选：getter + subscribe 回调，或 Promise 快照 + 变更通知）。
 */
export class PrivateAccessRepository {
  /** 上游 settingsRepository：本端 SettingsRepository 只有写方法（读经 AppConfigStore.preferences），保留参数以便接入时对齐装配 */
  private readonly settingsRepository: SettingsRepository;

  /** 上游 unlockedFlow 的当前值（进程级解锁） */
  private unlocked: boolean = false;
  /** 上游 appStartVerifiedFlow：仅「启动应用时验证」这道门槛是否已过，不授权任何内容 */
  private appStartVerified: boolean = false;
  /** 上游 grantedBookUrlsFlow：仅「每次验证」频率下使用 */
  private grantedBookUrls: Set<string> = new Set<string>();
  /** 上游 grantedGroupIdsFlow：同上 */
  private grantedGroupIds: Set<number> = new Set<number>();
  /** 上游 unlockMutex：校验+授权必须串行（并发两次验证不能出现「其中一次白验」） */
  private unlocking: boolean = false;

  constructor(settingsRepository: SettingsRepository) {
    this.settingsRepository = settingsRepository;
  }

  // ---- 设置项 ---------------------------------------------------------------

  /**
   * 上游 override suspend fun updateSettings(transform)：先读当前值，transform 后与当前值相等则不写。
   * 差异：上游 data class 的 == 换成字段逐一比较（本端 PrivateAccessSettings 是普通类）。
   */
  async updateSettings(transform: (current: PrivateAccessSettings) => PrivateAccessSettings): Promise<void> {
    const current: PrivateAccessSettings = this.readSettings();
    const next: PrivateAccessSettings = transform(current);
    if (PrivateAccessRepository.settingsEquals(next, current)) {
      return;
    }
    const values: Map<string, ConfigValue> = new Map<string, ConfigValue>();
    values.set(LocalPreferenceKeys.PRIVATE_VERIFY_ON_ENTER_GROUP, next.verifyOnEnterGroup);
    values.set(LocalPreferenceKeys.PRIVATE_VERIFY_ON_OPEN_BOOK, next.verifyOnOpenBook);
    values.set(LocalPreferenceKeys.PRIVATE_VERIFY_ON_APP_START, next.verifyOnAppStart);
    values.set(LocalPreferenceKeys.PRIVATE_UNLOCK_SCOPE, next.unlockScope);
    values.set(LocalPreferenceKeys.PRIVATE_ENABLED, next.enabled);
    values.set(LocalPreferenceKeys.PRIVATE_BACKGROUND_GRACE_SECONDS, next.backgroundGraceSeconds);
    await AppConfigStore.putAllAndAwait(values);
  }

  /** 上游 private fun readSettings()：六项逐一 getXxx(...) ?: 默认值（逻辑已在 PrivateAccessSettings.read 内落好） */
  readSettings(): PrivateAccessSettings {
    return PrivateAccessSettings.read(AppConfigStore.preferences);
  }

  // ---- 内存态 ---------------------------------------------------------------

  /** 上游 isGrantedNow(bookUrl, group)：同步读内存当前值（AI 工具等同步路径要用） */
  isUnlockedNow(): boolean {
    return this.unlocked;
  }

  isAppStartVerifiedNow(): boolean {
    return this.appStartVerified;
  }

  /**
   * 上游 grantedBookUrlsFlow.value / grantedGroupIdsFlow.value 的同步读口。
   *
   * 给同步判定口 data/repository/PrivateAccessRepositoryImpl.ets 用（上游 isGrantedNow 就是
   * 拿这两个 flow 的当前值构造 PrivateAccessState）；返回数组快照，每次新数组，避免调用方
   * 改到本类的 Set。只在 EveryTime 频率下有内容，进程内有效。
   */
  getGrantedBookUrlsNow(): string[] {
    const urls: string[] = [];
    this.grantedBookUrls.forEach((url: string) => {
      urls.push(url);
    });
    return urls;
  }

  getGrantedGroupIdsNow(): number[] {
    const ids: number[] = [];
    this.grantedGroupIds.forEach((id: number) => {
      ids.push(id);
    });
    return ids;
  }

  /**
   * 上游 lock()：解锁态、启动门槛、两个授权集合全部清空
   * （主动回到锁定态要重新过启动门槛，否则「锁了却还留在应用里」）。
   */
  lock(): void {
    this.unlocked = false;
    this.appStartVerified = false;
    this.grantedBookUrls = new Set<string>();
    this.grantedGroupIds = new Set<number>();
  }

  /** 上游 onAppBackground()：只有 UntilBackground 频率需要在这里失效，其它频率切后台不该有任何影响 */
  onAppBackground(): void {
    if (this.readSettings().unlockScope !== PrivateUnlockScope.UntilBackground) {
      return;
    }
    this.lock();
  }

  // ---- 未接入（依赖缺失） ----------------------------------------------------

  /*
   * TODO(缺 PrivatePasswordCipher + PrivateAccessGateway)：
   *   verifyPasswordOnly(password): Boolean   —— withContext(Default){ checkPassword(password) }
   *   checkPassword(password): Boolean        —— ensurePasswordVerifier() 后按 salt/verifier 校验
   *   ensurePasswordVerifier(): Boolean       —— 老用户兜底：只有 PASSWORD、没有 salt/校验值时就地补建一次
   *
   * TODO(缺 PrivateAccessState / PrivateBiometricStatus / PrivateUnlockTarget)：
   *   verifyPassword(password, target): Boolean —— 校验通过后按 unlockScope 分流：
   *       scope != EveryTime → 进程级解锁；target == null → 只记「过启动门槛」；否则按书 / 按组授权
   *   isGrantedNow(bookUrl, group): Boolean    —— 已落地：data/repository/PrivateAccessRepositoryImpl.ets（读本类内存态 + isTargetGranted）
   *   revoke(target)                            —— 只在 EveryTime 频率下撤销对应授权
   *   state: Flow<PrivateAccessState>           —— 解锁 / 有密码 / 生物状态 / 生物开关 / 授权集合的组合流
   *   settings: Flow<PrivateAccessSettings>     —— 上游由 settingsRepository.getString/getBoolean/getInt 组合而来
   *
   * TODO(缺 BiometricUnlockLauncher)：refreshBiometricStatus()、storeBiometricEnvelope(ciphertext, iv)、
   *   disableBiometricShortcut() —— 三者都要 detectStatus(appContext) 与生物信封写入。
   */
  private static settingsEquals(a: PrivateAccessSettings, b: PrivateAccessSettings): boolean {
    return a.verifyOnEnterGroup === b.verifyOnEnterGroup
      && a.verifyOnOpenBook === b.verifyOnOpenBook
      && a.verifyOnAppStart === b.verifyOnAppStart
      && a.unlockScope === b.unlockScope
      && a.enabled === b.enabled
      && a.backgroundGraceSeconds === b.backgroundGraceSeconds;
  }
}
