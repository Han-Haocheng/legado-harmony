import { AppConfigStore } from '../../help/config/AppConfigStore';
import { ConfigValue, compatDsStringOrNull } from '../../help/config/ConfigPrefs';
import { LocalPreferenceKeys } from '../../constant/LocalPreferenceKeys';
import { DirectLinkRule } from '../../domain/gateway/OtherConfigAuxiliaryGateways';
import { DirectLinkUpload, DirectLinkUploadRule } from '../../help/DirectLinkUpload';

/**
 * 上游 data/repository/OtherConfigAuxiliaryRepositories.kt（131 行）—— 一个文件三个仓储。
 * 1:1 口径：类名 / 方法名 / 字段名与上游一致；withContext(Dispatchers.IO) → 直接 await（本端 DAO/设置层已是异步）。
 *
 * 尚未移植的依赖按「不造透传替身」处理，逐类留 TODO：
 *   - domain/gateway/ 的 LocalPasswordGateway / OtherConfigSystemGateway（宿主开关面尚未接线）
 *   - help/security/PrivatePasswordCipher（盐与校验值派生）
 *   - WebViewDataCleaner / SharedReceiverActivity（Android 组件开关与 WebView 清理）
 * 直链上传规则（DirectLinkRule + help/DirectLinkUpload）help 批 H6 已落，本类四个方法按上游委托。
 */

/** 上游 class DirectLinkSettingsRepository : DirectLinkSettingsGateway */
export class DirectLinkSettingsRepository {
  /** 上游 override suspend fun loadRule(): DirectLinkRule = withContext(IO) { DirectLinkUpload.getRule().toDomain() } */
  async loadRule(): Promise<DirectLinkRule> {
    return DirectLinkSettingsRepository.toDomain(DirectLinkUpload.getRule());
  }

  /** 上游 override suspend fun loadDefaultRules(): List<DirectLinkRule> = DirectLinkUpload.defaultRules.map { it.toDomain() } */
  async loadDefaultRules(): Promise<DirectLinkRule[]> {
    const out: DirectLinkRule[] = [];
    for (const rule of DirectLinkUpload.defaultRules) {
      out.push(DirectLinkSettingsRepository.toDomain(rule));
    }
    return out;
  }

  /** 上游 override suspend fun saveRule(rule: DirectLinkRule) = DirectLinkUpload.putConfig(rule.toLegacy()) */
  async saveRule(rule: DirectLinkRule): Promise<void> {
    DirectLinkUpload.putConfig(DirectLinkSettingsRepository.toLegacy(rule));
  }

  /** 上游 override suspend fun testRule(rule: DirectLinkRule): String = DirectLinkUpload.upLoad("test.json", "{}", "application/json", rule.toLegacy()) */
  async testRule(rule: DirectLinkRule): Promise<string> {
    return await DirectLinkUpload.upLoad('test.json', '{}', 'application/json',
      DirectLinkSettingsRepository.toLegacy(rule));
  }

  /** 上游 private fun DirectLinkUpload.Rule.toDomain() = DirectLinkRule(...) */
  private static toDomain(rule: DirectLinkUploadRule): DirectLinkRule {
    return new DirectLinkRule(rule.uploadUrl, rule.downloadUrlRule, rule.summary, rule.compress);
  }

  /** 上游 private fun DirectLinkRule.toLegacy() = DirectLinkUpload.Rule(...) */
  private static toLegacy(rule: DirectLinkRule): DirectLinkUploadRule {
    return new DirectLinkUploadRule(rule.uploadUrl, rule.downloadUrlRule, rule.summary, rule.compress);
  }
}

/**
 * 本地密码仓储 —— 上游 LocalPasswordRepository。
 *
 * 语义（照上游逐字）：salt / 校验值 / 生物信封必须在同一次落盘里更新，否则会出现「密码改了、生物快捷还在解旧信封」
 * 的半更新状态；密码一旦变化就关掉生物快捷，交给用户重新开启。
 */
export class LocalPasswordRepository {
  /** 上游 override suspend fun setPassword(password: String?) */
  async setPassword(password: string | null): Promise<void> {
    const normalized: string = password === null ? '' : password;
    const previous: string = LocalPasswordRepository.readString(LocalPreferenceKeys.PASSWORD);
    const values: Map<string, ConfigValue> = new Map<string, ConfigValue>();
    // 上游 mutableMapOf(PASSWORD to normalized)：无论走哪条分支，密码本身都在这批值里
    values.set(LocalPreferenceKeys.PASSWORD, normalized);
    if (normalized.length === 0) {
      // 清掉密码就把派生凭据一起清掉，不留半套状态
      values.set(LocalPreferenceKeys.PRIVATE_PASSWORD_SALT, '');
      values.set(LocalPreferenceKeys.PRIVATE_PASSWORD_VERIFIER, '');
      values.set(LocalPreferenceKeys.PRIVATE_BIOMETRIC_ENVELOPE, '');
      values.set(LocalPreferenceKeys.PRIVATE_BIOMETRIC_IV, '');
      values.set(LocalPreferenceKeys.PRIVATE_BIOMETRIC_ENABLED, false);
    } else if (previous === normalized) {
      // 密码没变：刷新校验值即可，信封里装的还是同一个密码，仍然有效
      LocalPasswordRepository.putVerifier(values, normalized);
    } else {
      LocalPasswordRepository.putVerifier(values, normalized);
      values.set(LocalPreferenceKeys.PRIVATE_BIOMETRIC_ENVELOPE, '');
      values.set(LocalPreferenceKeys.PRIVATE_BIOMETRIC_IV, '');
      values.set(LocalPreferenceKeys.PRIVATE_BIOMETRIC_ENABLED, false);
    }
    await AppConfigStore.putAllAndAwait(values);
  }

  /**
   * 上游 private fun putVerifier(values, password)：
   *   val salt = PrivatePasswordCipher.generateSalt()
   *   values[SALT] = salt
   *   values[VERIFIER] = PrivatePasswordCipher.deriveVerifier(password, salt).orEmpty()
   *
   * TODO(缺 help/security/PrivatePasswordCipher)：盐与校验值派生没有对应物。
   * 这里只落「清空」语义（salt / verifier 置空串），不伪造派生值 —— 伪造会让校验路径恒假或恒真，比缺功能更危险。
   */
  private static putVerifier(values: Map<string, ConfigValue>, _password: string): void {
    values.set(LocalPreferenceKeys.PRIVATE_PASSWORD_SALT, '');
    values.set(LocalPreferenceKeys.PRIVATE_PASSWORD_VERIFIER, '');
  }

  /** 上游 AppConfigStore.getString(key).orEmpty() 的本端写法（读路径经 ConfigPrefs 兼容层） */
  private static readString(key: string): string {
    const value: string | null = compatDsStringOrNull(AppConfigStore.preferences, key);
    return value === null ? '' : value;
  }
}

export class OtherConfigSystemRepository {
  /*
   * TODO(缺 Android 平台面 + 两个未移植模块)：
   *   上游构造 (private val context: Context)，并用三处平台/模块 API：
   *     ComponentName(context, SharedReceiverActivity::class.java.name)
   *     context.packageManager.getComponentEnabledSetting / setComponentEnabledSetting
   *     WebViewDataCleaner.clear(context)
   *   本端没有 Context / PackageManager 的等价入口，也没有 SharedReceiverActivity（上游「处理文本」的分享入口）
   *   与 WebViewDataCleaner。三个方法（isProcessTextEnabled / setProcessTextEnabled / clearWebViewData）都至少需要其一，
   *   故整类留空；接入时对应鸿蒙的组件启用状态与 webview.WebviewController 的数据清理能力。
   */
}
