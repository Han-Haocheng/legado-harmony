/**
 * PrivateAccess —— 上游 domain/model/PrivateAccess.kt（121 行：2 个 enum + 2 个 data class + 1 个 sealed + 2 个顶层函数）逐项复刻。
 *
 * 形态差异：
 *  - enum class（无 payload）-> ArkTS enum，值取枚举名；
 *  - data class -> 带只读字段与默认值构造参数的类；Set<String>/Set<Long> -> string[]/number[]；
 *  - 计算属性 -> 同名 getter；sealed interface PrivateUnlockTarget -> abstract class + 两个子类；
 *  - 顶层 fun isPrivateBook -> 导出函数；
 *  - 上游此文件里的 data class PrivateBookFacts 本仓已有承载：data/entities/PrivateBookFacts.ets
 *    （BookDao.privateFacts 一条 SQL 直接产出），故此处**不重复定义**，使用方从 data/entities 导入。
 */

/**
 * 生物识别能力的显式建模。
 *
 * 上游注释（语义要保留）：平台能力不可用时必须如实上报，不得用「可用」伪造支持——
 * 书架与设置页据此决定是弹系统验证框，还是回退到应用内密码输入。
 */
export enum PrivateBiometricStatus {
  /** 设备有可用生物识别且已录入凭据 */
  Available = 'Available',
  /** 有硬件但尚未录入指纹/人脸 */
  NotEnrolled = 'NotEnrolled',
  /** 设备没有生物识别硬件 */
  NoHardware = 'NoHardware',
  /** 硬件暂时不可用（系统策略、维修模式等） */
  Unavailable = 'Unavailable',
  /** 系统版本过低，无法做加密绑定的生物解锁 */
  UnsupportedSystem = 'UnsupportedSystem'
}

/** 验证通过后保持多久 */
export enum PrivateUnlockScope {
  /** 每次进入私密分组/打开私密书籍都要重新验证 */
  EveryTime = 'EveryTime',
  /** 进入应用验证一次，本次进程内不再重复 */
  AppSession = 'AppSession',
  /**
   * 验证一次，直到应用离开前台为止。
   * 介于上面两者之间：不像 EveryTime 那样每本书都要问一次，也不像 AppSession 那样进程活着就一直免验证——
   * 切到后台再回来就要重新验证。
   */
  UntilBackground = 'UntilBackground'
}

/**
 * 私密内容访问状态。
 *
 * 上游注释（语义要保留）：解锁状态只存活于当前进程，进程重启后回到锁定态；
 * grantedBookUrls / grantedGroupIds 只在 PrivateUnlockScope.EveryTime 下使用，
 * 记录「刚刚验证过的那一个目标」，离开它即失效。
 */
export class PrivateAccessState {
  readonly isUnlocked: boolean;
  readonly hasPassword: boolean;
  /**
   * 是否已通过「启动应用时验证」这道门槛。
   * 与 isUnlocked 是两件事：启动验证只证明「进得来」，不代表对任何分组/书籍的授权；
   * 「每次都要验证」频率下过一次启动验证就把全部私密内容解锁，会让分组与单书验证形同虚设。
   */
  readonly isAppStartVerified: boolean;
  readonly biometricStatus: PrivateBiometricStatus;
  readonly biometricEnabled: boolean;
  readonly grantedBookUrls: string[];
  readonly grantedGroupIds: number[];
  /**
   * 私密功能总开关。关掉时 isTargetGranted 恒真——不验证、不脱敏、不守卫；
   * 密码与标记都留着，重新打开即刻恢复。判定集中在这里，所以各处不用各判一次。
   */
  readonly isEnabled: boolean;

  constructor(isUnlocked: boolean = false, hasPassword: boolean = false,
    isAppStartVerified: boolean = false,
    biometricStatus: PrivateBiometricStatus = PrivateBiometricStatus.Unavailable,
    biometricEnabled: boolean = false, grantedBookUrls: string[] = [],
    grantedGroupIds: number[] = [], isEnabled: boolean = false) {
    this.isUnlocked = isUnlocked;
    this.hasPassword = hasPassword;
    this.isAppStartVerified = isAppStartVerified;
    this.biometricStatus = biometricStatus;
    this.biometricEnabled = biometricEnabled;
    this.grantedBookUrls = grantedBookUrls;
    this.grantedGroupIds = grantedGroupIds;
    this.isEnabled = isEnabled;
  }

  /** 上游 val canUseBiometricShortcut: Boolean get() —— 是否可直接弹系统生物验证框（而非密码输入） */
  get canUseBiometricShortcut(): boolean {
    return this.biometricEnabled && this.biometricStatus === PrivateBiometricStatus.Available;
  }

  /** 上游 val isAvailable: Boolean get() —— 没有本地密码时一律不可用 */
  get isAvailable(): boolean {
    return this.hasPassword;
  }

  /**
   * 上游 fun isTargetGranted(bookUrl: String?, group: Long): Boolean
   * group 是书籍的分组位掩码：所属分组已获准时，组内书籍一并视为已获准，
   * 否则「进了私密分组还要逐本再验证」会非常吵。
   */
  isTargetGranted(bookUrl: string | null, group: number): boolean {
    if (!this.isEnabled || this.isUnlocked) {
      return true;
    }
    if (bookUrl !== null && this.grantedBookUrls.includes(bookUrl)) {
      return true;
    }
    if (group !== 0) {
      for (let i = 0; i < this.grantedGroupIds.length; i++) {
        if ((group & this.grantedGroupIds[i]) !== 0) {
          return true;
        }
      }
    }
    return false;
  }
}

/**
 * 上游顶层 fun isPrivateBook(bookUrl, group, privateBookUrls, privateGroupMask): Boolean
 * 私密判定的唯一实现：单本标记 ∪ 所属私密分组。纯函数，便于单测；数据层与 UI 都只复用它，
 * 避免长出第二套判定。
 */
export function isPrivateBook(bookUrl: string, group: number, privateBookUrls: string[],
  privateGroupMask: number): boolean {
  if (privateBookUrls.includes(bookUrl)) {
    return true;
  }
  return privateGroupMask !== 0 && (group & privateGroupMask) !== 0;
}

/** 上游 sealed interface PrivateUnlockTarget：解锁目标（书籍 / 分组） */
export abstract class PrivateUnlockTarget {
  readonly kind: string;

  constructor(kind: string) {
    this.kind = kind;
  }
}

/** 打开某本私密书籍（书架点击 / 详情页进入） */
export class PrivateUnlockTargetBook extends PrivateUnlockTarget {
  readonly bookUrl: string;

  constructor(bookUrl: string) {
    super('Book');
    this.bookUrl = bookUrl;
  }
}

/** 查看某个私密分组内容 */
export class PrivateUnlockTargetGroup extends PrivateUnlockTarget {
  readonly groupId: number;

  constructor(groupId: number) {
    super('Group');
    this.groupId = groupId;
  }
}
