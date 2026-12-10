import { AppConfigStore } from '../../../help/config/AppConfigStore';
import { SettingsGateways } from '../../../help/config/settings/SettingsGateways';
import { ColorSchemeMode } from '../../theme/ThemeResolver';
import { HosColors, HosFontScale } from '../../theme/HosTokens';

/**
 * 设置界面取色口（2026-12-03 从旧 config 设置组件整块迁出，该文件已在 B2c 删除）。
 * 口径不变：全部取 ui/theme/HosTokens 的 HosColors 系统令牌，深浅色自动跟随。
 */
export class SettingsTheme {
  /** 系统是否深色（themeMode='0' 跟随系统时用；由 ConfigHost 从宿主 Context 的 colorMode 写入） */
  private static systemDark: boolean = false;

  static setSystemDark(dark: boolean): void {
    SettingsTheme.systemDark = dark;
  }

  /** 兼容旧调用（显式指定深色 = 覆盖为深色），保留原名避免动 10 个页面 */
  static setDark(dark: boolean): void {
    SettingsTheme.systemDark = dark;
  }

  static isDark(): boolean {
    if (!AppConfigStore.initialized) {
      return SettingsTheme.systemDark;
    }
    const themeMode: string = SettingsGateways.appShell.currentSettings.themeMode;
    // 平台替身（C 类）：上游在 AppConfig / ReadStyleResolver.isNightTheme() 里判夜色，本端没有那层，
    // 按「'1' 浅色 / '2' 深色 / 其它跟随系统」就地判定（取值表见 ui/theme/ThemeResolver.ets#ColorSchemeMode）。
    // 原 ThemeResolver.resolveDarkTheme 于 2026-12-04 随该文件缩成纯取值表而删除（用户裁决），逻辑等价搬到这里。
    const mode: string = themeMode === '1'
      ? ColorSchemeMode.LIGHT
      : (themeMode === '2' ? ColorSchemeMode.DARK : ColorSchemeMode.SYSTEM);
    if (mode === ColorSchemeMode.LIGHT) {
      return false;
    }
    if (mode === ColorSchemeMode.DARK) {
      return true;
    }
    return SettingsTheme.systemDark;
  }

  /**
   * 页面底色 —— HosColors.background（app.color.page_background；base #ffffff / dark #18181a）。
   * 与书架页 Navigation、以及系统状态栏（entryability/SystemBarTheme）解析的是**同一个资源 id**，
   * 所以「页面底色 == 状态栏底色」在构造上成立，不再靠两处人工对齐。
   */
  static background(): ResourceColor {
    return HosColors.background;
  }

  /** 卡片/分组块底 —— sys.color.ohos_id_color_card_bg（base #ffffff / dark #2e3033） */
  static container(): ResourceColor {
    return HosColors.surface;
  }

  /** 页面内次级面 / 取色器面板底 —— sys.color.ohos_id_color_sub_background（base #f1f3f5 / dark #000000） */
  static surfaceLow(): ResourceColor {
    return HosColors.surfaceContainerLow;
  }

  /** 描边/分隔线 —— sys.color.ohos_id_color_list_separator */
  static outline(): ResourceColor {
    return HosColors.separator;
  }

  /** 错误/危险 —— sys.color.ohos_id_color_warning（SDK 里 warning 才是红，alert 是橙） */
  static danger(): ResourceColor {
    return HosColors.warning;
  }

  /** 主文字 —— sys.color.ohos_id_color_text_primary */
  static text(): ResourceColor {
    return HosColors.textPrimary;
  }

  /** 次文字 —— sys.color.ohos_id_color_text_secondary */
  static subText(): ResourceColor {
    return HosColors.textSecondary;
  }

  /** 强调色/选中态 —— HosColors.emphasize（app.color.accent；base #007dff / dark #006cde，蓝系） */
  static accent(): ResourceColor {
    return HosColors.emphasize;
  }
}

/**
 * 上游 SplicedColumnGroup：纵向 8dp 外边距 + 可选组标题 + 16dp 圆角卡片内放条目。
 * items 用尾随闭包传入，等价上游 ColumnScope.() -> Unit。
 */
