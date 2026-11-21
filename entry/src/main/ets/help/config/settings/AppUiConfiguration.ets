/**
 * 应用级 UI 配置聚合，转写上游 domain/model/settings/AppUiConfiguration.kt（51 行）。
 *
 * 上游 data class AppUiConfiguration 没有自己的持久化键：它是 language + appShell +
 * theme + cover 的组合，由 AppUiConfigurationRepository 读取各分组后拼出来；
 * isSystemDarkTheme 来自系统（上游 sysConfiguration.isNightMode），不落盘。
 * 本文件同样只做聚合与 diff，不写存储。
 */
import { AppShellSettings } from './AppShellSettings';
import { CoverSettings } from './CoverSettings';
import { ThemeSettings } from './ThemeSettings';

export class AppUiConfiguration {
  language: string = 'auto';
  appShell: AppShellSettings = new AppShellSettings();
  theme: ThemeSettings = new ThemeSettings();
  cover: CoverSettings = new CoverSettings();
  /** 系统是否深色（上游来自 sysConfiguration.isNightMode，不落盘） */
  isSystemDarkTheme: boolean = false;

  /** 上游 val isDarkTheme：themeMode "1" 强制白天、"2" 强制夜间，其它跟随系统 */
  get isDarkTheme(): boolean {
    if (this.appShell.themeMode === '1') {
      return false;
    }
    if (this.appShell.themeMode === '2') {
      return true;
    }
    return this.isSystemDarkTheme;
  }
}

/** 上游 data class AppUiConfigurationDiff */
export class AppUiConfigurationDiff {
  localeChanged: boolean = false;
  themeChanged: boolean = false;
  fontScaleChanged: boolean = false;
  windowChanged: boolean = false;

  constructor(
    localeChanged: boolean = false,
    themeChanged: boolean = false,
    fontScaleChanged: boolean = false,
    windowChanged: boolean = false,
  ) {
    this.localeChanged = localeChanged;
    this.themeChanged = themeChanged;
    this.fontScaleChanged = fontScaleChanged;
    this.windowChanged = windowChanged;
  }

  /** 上游 val hasChanges */
  get hasChanges(): boolean {
    return this.localeChanged || this.themeChanged || this.fontScaleChanged || this.windowChanged;
  }

  /** 上游 val requiresLegacyContentRefresh：locale / theme / fontScale 变化要刷新旧 View 内容 */
  get requiresLegacyContentRefresh(): boolean {
    return this.localeChanged || this.themeChanged || this.fontScaleChanged;
  }
}

/**
 * 上游 fun AppUiConfiguration.diffFrom(previous: AppUiConfiguration)。
 * 逐字段对齐，包括 themeMode == "0" 时比较 isSystemDarkTheme 的特例。
 */
export function diffFrom(current: AppUiConfiguration, previous: AppUiConfiguration): AppUiConfigurationDiff {
  const themeChanged: boolean = current.appShell.themeMode !== previous.appShell.themeMode
    || (current.appShell.themeMode === '0' && current.isSystemDarkTheme !== previous.isSystemDarkTheme)
    || requiresLegacyThemeRefresh(current.theme, previous.theme);
  const windowChanged: boolean = current.appShell.showStatusBar !== previous.appShell.showStatusBar
    || current.theme.backgroundImageLight !== previous.theme.backgroundImageLight
    || current.theme.backgroundImageDark !== previous.theme.backgroundImageDark
    || current.theme.backgroundImageBlurring !== previous.theme.backgroundImageBlurring
    || current.theme.backgroundImageDarkBlurring !== previous.theme.backgroundImageDarkBlurring;
  return new AppUiConfigurationDiff(
    current.language !== previous.language,
    themeChanged,
    current.appShell.fontScale !== previous.appShell.fontScale,
    windowChanged,
  );
}

/** 上游 private fun ThemeSettings.requiresLegacyThemeRefresh(previous) */
function requiresLegacyThemeRefresh(current: ThemeSettings, previous: ThemeSettings): boolean {
  return current.appTheme !== previous.appTheme
    || current.isPureBlack !== previous.isPureBlack
    || current.customMode !== previous.customMode
    || current.appFontPath !== previous.appFontPath
    || current.customPrimary !== previous.customPrimary
    || current.customNightPrimary !== previous.customNightPrimary;
}
