import { i18n } from '@kit.LocalizationKit';
import { AppConfigStore } from '../../help/config/AppConfigStore';
import { ConfigValue } from '../../help/config/ConfigPrefs';
import { PreferKey } from '../../constant/PreferKey';
import { AppLocaleGateway } from '../../domain/gateway/AppLocaleGateway';

/**
 * 应用语言仓储。上游：`app/src/main/java/io/legado/app/data/repository/AppLocaleRepository.kt`（108 行）。
 *
 * 上游用 `AppCompatDelegate.getApplicationLocales()/setApplicationLocales()` 读写系统语言偏好；
 * 鸿蒙对应物是 `i18n.System.getAppPreferredLanguage()/setAppPreferredLanguage()`（C 类平台替身，
 * 替身可证范围：语言标签的读写与「auto=空」语义；失效范围：Android 的 LocaleList 多语言回退链）。
 * 偏好镜像键沿用上游 `PreferKey.language`（AppConfigStore）。
 *
 */
interface AppLocalePlatform {
  getApplicationLocales(): string[];

  setApplicationLocales(locales: string[]): void;
}

class I18nLocalePlatform implements AppLocalePlatform {
  getApplicationLocales(): string[] {
    const language: string = i18n.System.getAppPreferredLanguage();
    return language.length === 0 ? [] : [language];
  }

  setApplicationLocales(locales: string[]): void {
    if (locales.length === 0) {
      // 上游 LocaleListCompat.getEmptyLocaleList() = 跟随系统
      i18n.System.setAppPreferredLanguage('auto');
      return;
    }
    i18n.System.setAppPreferredLanguage(locales[0]);
  }
}

export class AppLocaleRepository implements AppLocaleGateway {
  private readonly platform: AppLocalePlatform;
  private mirroredLanguage: string;
  private languageValue: string;

  constructor(platform: AppLocalePlatform = new I18nLocalePlatform()) {
    this.platform = platform;
    this.mirroredLanguage = normalizeLanguage(this.readPersistedLanguage());
    const initialLocales: string[] = platform.getApplicationLocales();
    this.languageValue = initialLocales.length === 0
      ? this.mirroredLanguage
      : languageForLocaleList(initialLocales);
  }

  /** 上游 override val language: StateFlow<String>（本端用 snapshot + 订阅回调替代 StateFlow） */
  get language(): string {
    return this.languageValue;
  }

  /** 上游 override val currentLanguage: String */
  get currentLanguage(): string {
    return this.languageValue;
  }

  /** 上游 override fun setLanguage(language: String)（网关口径：Promise） */
  async setLanguage(language: string): Promise<void> {
    const normalized: string = normalizeLanguage(language);
    this.publish(normalized);
    const locales: string[] = localeListForLanguage(normalized);
    const current: string[] = this.platform.getApplicationLocales();
    if (current.length !== locales.length || (locales.length > 0 && current[0] !== locales[0])) {
      this.platform.setApplicationLocales(locales);
    }
  }

  /** 上游 override fun synchronizeFromPlatform()（网关口径：Promise） */
  async synchronizeFromPlatform(): Promise<void> {
    this.publish(languageForLocaleList(this.platform.getApplicationLocales()));
  }

  /** 上游 override fun migrateLegacyLanguage(language: String)（网关口径：Promise） */
  async migrateLegacyLanguage(language: string): Promise<void> {
    const platformLocales: string[] = this.platform.getApplicationLocales();
    if (platformLocales.length === 0 && normalizeLanguage(language) !== 'auto') {
      await this.setLanguage(language);
    } else {
      await this.synchronizeFromPlatform();
    }
  }

  /** 网关成员：配置变化订阅（替代上游语言 Flow 的 collect）；返回退订函数 */
  subscribe(listener: () => void): () => void {
    return AppConfigStore.subscribe(listener);
  }

  private publish(language: string): void {
    const normalized: string = normalizeLanguage(language);
    if (this.languageValue !== normalized) {
      this.languageValue = normalized;
    }
    if (this.mirroredLanguage !== normalized) {
      this.mirroredLanguage = normalized;
      this.persistLanguage(normalized);
    }
  }

  private readPersistedLanguage(): string {
    const value: ConfigValue | undefined = AppConfigStore.preferences.get(PreferKey.language);
    return typeof value === 'string' ? value : '';
  }

  private persistLanguage(language: string): void {
    AppConfigStore.putString(PreferKey.language, language);
  }
}

/** 上游 internal fun normalizeLanguage(language: String?): String */
export function normalizeLanguage(language: string | null | undefined): string {
  if (language === 'zh' || language === 'tw' || language === 'en') {
    return language;
  }
  return 'auto';
}

/** 上游 internal fun localeListForLanguage(language: String?): LocaleListCompat（本端用具名语言标签表达单元素列表） */
export function localeListForLanguage(language: string | null | undefined): string[] {
  const normalized: string = normalizeLanguage(language);
  if (normalized === 'zh') return ['zh-Hans'];
  if (normalized === 'tw') return ['zh-Hant'];
  if (normalized === 'en') return ['en'];
  return [];
}

/** 上游 internal fun languageForLocaleList(locales: LocaleListCompat): String */
export function languageForLocaleList(locales: string[]): string {
  if (locales.length === 0) return 'auto';
  const tag: string = locales[0];
  const lower: string = tag.toLowerCase();
  if (lower.startsWith('zh')) {
    if (lower.indexOf('hant') >= 0 || lower.indexOf('tw') >= 0 || lower.indexOf('hk') >= 0) {
      return 'tw';
    }
    return 'zh';
  }
  if (lower.startsWith('en')) return 'en';
  return 'auto';
}
