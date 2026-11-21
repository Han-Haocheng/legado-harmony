/**
 * 私密内容验证设置，转写上游 domain/model/settings/PrivateAccessSettings.kt（34 行）
 * 与 data/repository/PrivateAccessRepository.kt 的 readSettings()/setXxx 读写路径。
 *
 * 上游这三类状态分开存放：
 * - 设置项（本类）：什么时候验证、验证后保持多久；
 * - 能力状态（PrivateAccessState）：本地密码是否存在、生物识别是否可用；
 * - 凭据（salt / verifier / envelope）：只由 PrivateAccessRepository 处理。
 * 本文件只落设置项；键名照抄 LocalPreferencesKeys（上游把这几项留在同一键空间，
 * 没并进 PreferKey）。
 */
import { ConfigPrefs, ConfigValue, compatDsBoolean, compatDsInt, compatDsStringOrNull } from '../ConfigPrefs';
import { LocalPreferenceKeys } from '../../../constant/LocalPreferenceKeys';
import { PrivateUnlockScope } from './SettingsEnums';

export class PrivateAccessSettings {
  /** 切到私密分组时验证 */
  verifyOnEnterGroup: boolean = true;
  /** 打开私密书籍时验证 */
  verifyOnOpenBook: boolean = true;
  /** 启动应用后主动验证一次（否则等到首次访问私密内容才验证） */
  verifyOnAppStart: boolean = false;
  /** 验证通过后保持多久：EveryTime / AppSession / UntilBackground（上游存 enum.name） */
  unlockScope: string = PrivateUnlockScope.AppSession;
  /** 总开关。关掉即整体休眠：不做任何验证、不脱敏、不放守卫；密码与标记全部留着。 */
  enabled: boolean = false;
  /** 离开前台后多久才要求重新验证（秒）。只在 UntilBackground 下有意义。 */
  backgroundGraceSeconds: number = 0;

  /**
   * 上游 PrivateAccessRepository.readSettings()：逐项 AppConfigStore.getXxx(key) ?: default。
   * unlockScope 上游是 entries.firstOrNull { it.name == stored } ?: AppSession。
   */
  static read(prefs: ConfigPrefs): PrivateAccessSettings {
    const s: PrivateAccessSettings = new PrivateAccessSettings();
    s.verifyOnEnterGroup = compatDsBoolean(prefs, LocalPreferenceKeys.PRIVATE_VERIFY_ON_ENTER_GROUP, true);
    s.verifyOnOpenBook = compatDsBoolean(prefs, LocalPreferenceKeys.PRIVATE_VERIFY_ON_OPEN_BOOK, true);
    s.verifyOnAppStart = compatDsBoolean(prefs, LocalPreferenceKeys.PRIVATE_VERIFY_ON_APP_START, false);
    s.unlockScope = PrivateUnlockScope.fromStoredName(
      compatDsStringOrNull(prefs, LocalPreferenceKeys.PRIVATE_UNLOCK_SCOPE));
    s.enabled = compatDsBoolean(prefs, LocalPreferenceKeys.PRIVATE_ENABLED, false);
    s.backgroundGraceSeconds = compatDsInt(prefs, LocalPreferenceKeys.PRIVATE_BACKGROUND_GRACE_SECONDS, 0);
    return s;
  }

  /** 上游 setXxx 写入的键集合（本类没有独立 toPrefMap，这里按 setter 顺序给出全量映射）。 */
  toPrefMap(): Map<string, ConfigValue> {
    const values: Map<string, ConfigValue> = new Map<string, ConfigValue>();
    values.set(LocalPreferenceKeys.PRIVATE_VERIFY_ON_ENTER_GROUP, this.verifyOnEnterGroup);
    values.set(LocalPreferenceKeys.PRIVATE_VERIFY_ON_OPEN_BOOK, this.verifyOnOpenBook);
    values.set(LocalPreferenceKeys.PRIVATE_VERIFY_ON_APP_START, this.verifyOnAppStart);
    values.set(LocalPreferenceKeys.PRIVATE_UNLOCK_SCOPE, this.unlockScope);
    values.set(LocalPreferenceKeys.PRIVATE_ENABLED, this.enabled);
    values.set(LocalPreferenceKeys.PRIVATE_BACKGROUND_GRACE_SECONDS, this.backgroundGraceSeconds);
    return values;
  }

  /** 上游 data class copy() */
  clone(): PrivateAccessSettings {
    const copy: PrivateAccessSettings = new PrivateAccessSettings();
    copy.verifyOnEnterGroup = this.verifyOnEnterGroup;
    copy.verifyOnOpenBook = this.verifyOnOpenBook;
    copy.verifyOnAppStart = this.verifyOnAppStart;
    copy.unlockScope = this.unlockScope;
    copy.enabled = this.enabled;
    copy.backgroundGraceSeconds = this.backgroundGraceSeconds;
    return copy;
  }
}
