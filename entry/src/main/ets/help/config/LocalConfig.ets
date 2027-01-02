/**
 * 上游：app/src/main/java/io/legado/app/help/config/LocalConfig.kt（179 行）
 *
 * `object LocalConfig : SharedPreferences by appCtx.getSharedPreferences("local", MODE_PRIVATE)`：
 * 本地配置读写（本地密码/lastBackup/隐私政策确认）、导航扩展与语言迁移标记、六个一次性帮助版本标记、
 * 内置默认数据版本门控（HTTP TTS / TXT 目录规则 / RSS 源 / 词典规则）与首次打开标记。
 *
 * 平台替换（平台替身，档 4；登记见 docs/known-deviations.md「help 批 H3」）：
 *  - `appCtx.getSharedPreferences("local")` + `localPreferencesRepository`（DataStore）→ 全仓统一
 *    AppConfigStore；产品只有一个 preferences 键空间（键名照抄上游，不加前缀），
 *    失效范围 = 上游 "local" SP 与 settings DataStore 的文件级隔离不存在（同名键会互相影响，
 *    例如 navExtended 同时是 AppShellSettings 的键）；
 *  - `runBlocking { ... .first() }`（Flow 同步取一次）→ AppConfigStore.preferences 同步读；
 *    `edit { ... }` → AppConfigStore.putXxx / remove（写后立即可读）。
 *  - SharedPreferences 委托面保留实际被调用的同名方法（getBoolean/getInt/getLong/getString/
 *    putBoolean/putInt/putLong/putString/contains/remove），类型转换走 help/config/ConfigPrefs
 *    （compatDs*）；`edit` 内部 DSL 不保留，内部写点直接调 putXxx。
 */
import { AppConfigStore } from './AppConfigStore';
import {
  compatDsBoolean,
  compatDsInt,
  compatDsLong,
  compatDsString,
  compatDsStringOrNull,
} from './ConfigPrefs';
import { PreferKey } from '../../constant/PreferKey';
import { LocalPreferenceKeys } from '../../constant/LocalPreferenceKeys';

export class LocalConfig {
  private static readonly versionCodeKey: string = 'appVersionCode';

  /** 内置默认数据的当前版本号，随 assets/defaultData 内容变更而递增 */
  private static readonly HTTP_TTS_VERSION: number = 6;
  private static readonly TXT_TOC_RULE_VERSION: number = 4;
  private static readonly RSS_SOURCE_VERSION: number = 6;
  private static readonly DICT_RULE_VERSION: number = 3;

  /** 上游 LocalConfig.password：本地密码，用来对需要备份的敏感信息加密（空串回 null） */
  static get password(): string | null {
    const value: string = compatDsString(AppConfigStore.preferences, LocalPreferenceKeys.PASSWORD, '');
    return value.length === 0 ? null : value;
  }

  static set password(value: string | null) {
    AppConfigStore.putString(LocalPreferenceKeys.PASSWORD, value === null ? '' : value);
  }

  static get lastBackup(): number {
    return compatDsLong(AppConfigStore.preferences, LocalPreferenceKeys.LAST_BACKUP, 0);
  }

  static set lastBackup(value: number) {
    AppConfigStore.putLong(LocalPreferenceKeys.LAST_BACKUP, value);
  }

  static get privacyPolicyOk(): boolean {
    return compatDsBoolean(AppConfigStore.preferences, LocalPreferenceKeys.PRIVACY_POLICY_OK, false);
  }

  static set privacyPolicyOk(value: boolean) {
    AppConfigStore.putBoolean(LocalPreferenceKeys.PRIVACY_POLICY_OK, value);
  }

  static get navExtended(): boolean {
    return LocalConfig.getBoolean(PreferKey.navExtended, false);
  }

  static set navExtended(value: boolean) {
    LocalConfig.putBoolean(PreferKey.navExtended, value);
  }

  /** 旧版语言偏好是否已迁移到 AppCompat per-app locales（App.onCreate 一次性迁移） */
  static get appLocaleMigrated(): boolean {
    return LocalConfig.getBoolean('appLocaleMigrated', false);
  }

  static set appLocaleMigrated(value: boolean) {
    LocalConfig.putBoolean('appLocaleMigrated', value);
  }

  static get readHelpVersionIsLast(): boolean {
    return LocalConfig.isLastVersion(1, 'readHelpVersion', 'firstRead');
  }

  static get backupHelpVersionIsLast(): boolean {
    return LocalConfig.isLastVersion(1, 'backupHelpVersion', 'firstBackup');
  }

  static get readMenuHelpVersionIsLast(): boolean {
    return LocalConfig.isLastVersion(1, 'readMenuHelpVersion', 'firstReadMenu');
  }

  static get bookSourcesHelpVersionIsLast(): boolean {
    return LocalConfig.isLastVersion(1, 'bookSourceHelpVersion', 'firstOpenBookSources');
  }

  static get webDavBookHelpVersionIsLast(): boolean {
    return LocalConfig.isLastVersion(1, 'webDavBookHelpVersion', 'firstOpenWebDavBook');
  }

  static get ruleHelpVersionIsLast(): boolean {
    return LocalConfig.isLastVersion(1, 'ruleHelpVersion');
  }

  // 内置默认数据的导入标记：与 isLastVersion 不同，读取不写值；导入成功后由 mark*UpToDate() 提交，
  // 导入失败不落标记，下次冷启动会重试。
  static get needUpHttpTTS(): boolean {
    return LocalConfig.getInt('httpTtsVersion', 0) < LocalConfig.HTTP_TTS_VERSION;
  }

  static get needUpTxtTocRule(): boolean {
    return LocalConfig.getInt('txtTocRuleVersion', 0) < LocalConfig.TXT_TOC_RULE_VERSION;
  }

  static get needUpRssSources(): boolean {
    return LocalConfig.getInt('rssSourceVersion', 0) < LocalConfig.RSS_SOURCE_VERSION;
  }

  static get needUpDictRule(): boolean {
    return LocalConfig.getInt('needUpDictRule', 0) < LocalConfig.DICT_RULE_VERSION;
  }

  static markHttpTTSUpToDate(): void {
    LocalConfig.markDefaultDataVersion('httpTtsVersion', LocalConfig.HTTP_TTS_VERSION);
  }

  static markTxtTocRuleUpToDate(): void {
    LocalConfig.markDefaultDataVersion('txtTocRuleVersion', LocalConfig.TXT_TOC_RULE_VERSION);
  }

  static markRssSourcesUpToDate(): void {
    LocalConfig.markDefaultDataVersion('rssSourceVersion', LocalConfig.RSS_SOURCE_VERSION);
  }

  static markDictRuleUpToDate(): void {
    LocalConfig.markDefaultDataVersion('needUpDictRule', LocalConfig.DICT_RULE_VERSION);
  }

  private static markDefaultDataVersion(versionKey: string, version: number): void {
    if (LocalConfig.getInt(versionKey, 0) < version) {
      LocalConfig.putInt(versionKey, version);
    }
  }

  static get versionCode(): number {
    return LocalConfig.getLong(LocalConfig.versionCodeKey, 0);
  }

  static set versionCode(value: number) {
    LocalConfig.putLong(LocalConfig.versionCodeKey, value);
  }

  static get isFirstOpenApp(): boolean {
    const value: boolean = LocalConfig.getBoolean('firstOpen', true);
    if (value) {
      LocalConfig.putBoolean('firstOpen', false);
    }
    return value;
  }

  private static isLastVersion(lastVersion: number, versionKey: string,
    firstOpenKey: string | null = null): boolean {
    let version: number = LocalConfig.getInt(versionKey, 0);
    if (version === 0 && firstOpenKey !== null) {
      if (!LocalConfig.getBoolean(firstOpenKey, true)) {
        version = 1;
      }
    }
    if (version < lastVersion) {
      LocalConfig.putInt(versionKey, lastVersion);
      return false;
    }
    return true;
  }

  static get bookInfoDeleteAlert(): boolean {
    return LocalConfig.getBoolean('bookInfoDeleteAlert', true);
  }

  static set bookInfoDeleteAlert(value: boolean) {
    LocalConfig.putBoolean('bookInfoDeleteAlert', value);
  }

  static get deleteBookOriginal(): boolean {
    return LocalConfig.getBoolean('deleteBookOriginal', false);
  }

  static set deleteBookOriginal(value: boolean) {
    LocalConfig.putBoolean('deleteBookOriginal', value);
  }

  // ==================== 上游 SharedPreferences 委托面（实际被调用到的子集） ====================

  static getBoolean(key: string, defaultValue: boolean = false): boolean {
    return compatDsBoolean(AppConfigStore.preferences, key, defaultValue);
  }

  static putBoolean(key: string, value: boolean): void {
    AppConfigStore.putBoolean(key, value);
  }

  static getInt(key: string, defaultValue: number = 0): number {
    return compatDsInt(AppConfigStore.preferences, key, defaultValue);
  }

  static putInt(key: string, value: number): void {
    AppConfigStore.putInt(key, value);
  }

  static getLong(key: string, defaultValue: number = 0): number {
    return compatDsLong(AppConfigStore.preferences, key, defaultValue);
  }

  static putLong(key: string, value: number): void {
    AppConfigStore.putLong(key, value);
  }

  static getString(key: string, defaultValue: string | null = null): string | null {
    const value: string | null = compatDsStringOrNull(AppConfigStore.preferences, key);
    return value === null ? defaultValue : value;
  }

  static putString(key: string, value: string): void {
    AppConfigStore.putString(key, value);
  }

  static contains(key: string): boolean {
    return AppConfigStore.preferences.has(key);
  }

  static remove(key: string): void {
    AppConfigStore.remove(key);
  }
}