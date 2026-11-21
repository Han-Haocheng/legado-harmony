import { ColorScheme } from './ColorScheme';

/**
 * 用户自定义的 6 个颜色 → Material Theme 的配色方案。
 * Kotlin 源: ui/theme/UserCustomTheme.kt（128 行，逐项对照：UserColorPalette + generateColorScheme）
 *
 * 上游这里是「自定义颜色」页的落点：页面改 6 个颜色，主题按明暗生成两套 ColorScheme。
 * 色值统一用 ARGB 字符串（'#AARRGGBB'）——与 ColorScheme 其他字段同口径，可直接喂 ArkUI。
 */

/** 上游 data class UserColorPalette（6 个用户颜色） */
export class UserColorPalette {
  /** 主题色 */
  primaryColor: string = '#FF6750A4';
  /** 次要主题色 */
  secondaryColor: string = '#FF625B71';
  /** 背景色 */
  backgroundColor: string = '#FFFFFBFE';
  /** 主要字体色 */
  primaryFontColor: string = '#FF1C1B1F';
  /** 次要字体色 */
  secondaryFontColor: string = '#FF49454F';
  /** 标签容器色 */
  labelContainerColor: string = '#FFEADDFF';

  constructor(primaryColor: string, secondaryColor: string, backgroundColor: string,
    primaryFontColor: string, secondaryFontColor: string, labelContainerColor: string) {
    this.primaryColor = primaryColor;
    this.secondaryColor = secondaryColor;
    this.backgroundColor = backgroundColor;
    this.primaryFontColor = primaryFontColor;
    this.secondaryFontColor = secondaryFontColor;
    this.labelContainerColor = labelContainerColor;
  }

  clone(): UserColorPalette {
    return new UserColorPalette(this.primaryColor, this.secondaryColor, this.backgroundColor,
      this.primaryFontColor, this.secondaryFontColor, this.labelContainerColor);
  }
}

export class UserCustomTheme {
  /** 上游固定写死的几个「其他颜色」（两套分支里完全一样） */
  private static readonly ERROR: string = '#FFB3261E';
  private static readonly ON_ERROR: string = '#FFFFFFFF';
  private static readonly ERROR_CONTAINER: string = '#FFF9DEDC';
  private static readonly ON_ERROR_CONTAINER: string = '#FF410E0B';
  private static readonly OUTLINE: string = '#FF79747E';
  private static readonly OUTLINE_VARIANT: string = '#FFC4C7C5';
  private static readonly SCRIM: string = '#FF000000';

  /**
   * 上游 generateColorScheme(userPalette, isDark)。
   * 明暗两分支在上游是两段完全一样的代码（只有用的是 lightColorScheme/darkColorScheme 的类型差异，
   * 而每个角色都被显式赋值），所以这里合并成一份，**行为不变**；差异只体现在调用方选哪个基线。
   */
  static generateColorScheme(palette: UserColorPalette, isDark: boolean): ColorScheme {
    const scheme: ColorScheme = isDark ? ColorScheme.baselineDark() : ColorScheme.baselineLight();

    scheme.primary = palette.primaryColor;
    scheme.onPrimary = palette.primaryFontColor;
    scheme.primaryContainer = palette.labelContainerColor;
    scheme.onPrimaryContainer = palette.primaryFontColor;

    scheme.secondary = palette.secondaryColor;
    scheme.onSecondary = palette.secondaryFontColor;
    scheme.secondaryContainer = palette.labelContainerColor;
    scheme.onSecondaryContainer = palette.secondaryFontColor;

    scheme.tertiary = palette.secondaryColor;
    scheme.onTertiary = palette.secondaryFontColor;

    scheme.background = palette.backgroundColor;
    scheme.surface = palette.backgroundColor;
    scheme.onBackground = palette.primaryFontColor;
    scheme.onSurface = palette.primaryFontColor;
    scheme.surfaceVariant = palette.labelContainerColor;
    scheme.onSurfaceVariant = palette.secondaryFontColor;

    scheme.error = UserCustomTheme.ERROR;
    scheme.onError = UserCustomTheme.ON_ERROR;
    scheme.errorContainer = UserCustomTheme.ERROR_CONTAINER;
    scheme.onErrorContainer = UserCustomTheme.ON_ERROR_CONTAINER;
    scheme.outline = UserCustomTheme.OUTLINE;
    scheme.outlineVariant = UserCustomTheme.OUTLINE_VARIANT;
    scheme.scrim = UserCustomTheme.SCRIM;

    scheme.surfaceBright = palette.backgroundColor;
    scheme.surfaceDim = palette.backgroundColor;
    scheme.surfaceContainer = palette.backgroundColor;
    scheme.surfaceContainerHigh = palette.backgroundColor;
    scheme.surfaceContainerHighest = palette.backgroundColor;
    scheme.surfaceContainerLow = palette.labelContainerColor;
    scheme.surfaceContainerLowest = palette.backgroundColor;

    // 上游固定色：Fixed = 本色，FixedDim = 本色 80% 透明度
    scheme.primaryFixed = palette.primaryColor;
    scheme.primaryFixedDim = UserCustomTheme.withAlpha(palette.primaryColor, 0.8);
    scheme.onPrimaryFixed = palette.primaryFontColor;
    scheme.onPrimaryFixedVariant = palette.primaryFontColor;

    scheme.secondaryFixed = palette.secondaryColor;
    scheme.secondaryFixedDim = UserCustomTheme.withAlpha(palette.secondaryColor, 0.8);
    scheme.onSecondaryFixed = palette.secondaryFontColor;
    scheme.onSecondaryFixedVariant = palette.secondaryFontColor;

    scheme.tertiaryFixed = palette.secondaryColor;
    scheme.tertiaryFixedDim = UserCustomTheme.withAlpha(palette.secondaryColor, 0.8);
    scheme.onTertiaryFixed = palette.secondaryFontColor;
    scheme.onTertiaryFixedVariant = palette.secondaryFontColor;

    return scheme;
  }

  /**
   * 上游 `color.copy(alpha = 0.8f)` 的等价物：替换 ARGB 里的 alpha 分量，RGB 不变。
   * 入参不是 8 位 ARGB 时原样返回（不猜格式）。
   */
  static withAlpha(color: string, alpha: number): string {
    if (color.length !== 9 || color.charAt(0) !== '#') {
      return color;
    }
    const alphaByte: number = Math.round(Math.min(Math.max(alpha, 0), 1) * 255);
    const hex: string = alphaByte.toString(16).toUpperCase();
    const padded: string = hex.length < 2 ? '0' + hex : hex;
    return '#' + padded + color.substring(3);
  }
}
