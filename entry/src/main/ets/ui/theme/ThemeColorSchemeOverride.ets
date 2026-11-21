import { ColorScheme } from './ColorScheme';

/**
 * Legado 语义配色（在 Material 3 的 47 个角色之上再补几个业务语义色）+ 覆盖入口。
 * Kotlin 源: ui/theme/ThemeColorSchemeOverride.kt（264 行）
 *
 * 搬过来的部分：`ColorScheme.toLegadoColorScheme(...)` 这条映射（M3 角色 → LegadoColorScheme）。
 * 没搬的三块（都不属「算法」，属 Compose 机制，见 PORTING.md §1）：
 *   - `ProvideColorSchemeOverride`：CompositionLocalProvider + 引擎分支，ArkUI 没有 CompositionLocal；
 *     本端由 SettingsTheme / 页面直接向 ThemeEngine 取色，等全局换肤那层再做；
 *   - `ColorScheme.animateColorSchemeAsState`：700ms 换肤动画，ArkUI 侧要用 animateTo 并由调用方驱动，
 *     等「换主题实时过渡」那张卡；
 *   - Miuix 的 toMiuixMonetMode（无 Miuix 引擎）。
 */

/**
 * LegadoColorScheme：M3 的 47 个角色 + 5 个业务语义色。
 * surfaceTint 上游取 ColorScheme.surfaceTint（Material 3 里缺省 = primary），本端 ColorScheme 不单独存它，
 * 这里按「缺省 = primary」直接填，语义一致。
 */
export class LegadoColorScheme {
  primary: string = '#FF6750A4';
  onPrimary: string = '#FFFFFFFF';
  primaryContainer: string = '#FFEADDFF';
  onPrimaryContainer: string = '#FF21005D';
  inversePrimary: string = '#FFD0BCFF';
  secondary: string = '#FF625B71';
  onSecondary: string = '#FFFFFFFF';
  secondaryContainer: string = '#FFE8DEF8';
  onSecondaryContainer: string = '#FF1D192B';
  tertiary: string = '#FF7D5260';
  onTertiary: string = '#FFFFFFFF';
  tertiaryContainer: string = '#FFFFD8E4';
  onTertiaryContainer: string = '#FF31111D';
  background: string = '#FFFFFBFE';
  onBackground: string = '#FF1C1B1F';
  surface: string = '#FFFFFBFE';
  onSurface: string = '#FF1C1B1F';
  surfaceVariant: string = '#FFE7E0EC';
  onSurfaceVariant: string = '#FF49454F';
  surfaceTint: string = '#FF6750A4';
  inverseSurface: string = '#FF313033';
  inverseOnSurface: string = '#FFF4EFF4';
  error: string = '#FFB3261E';
  onError: string = '#FFFFFFFF';
  errorContainer: string = '#FFF9DEDC';
  onErrorContainer: string = '#FF410E0B';
  outline: string = '#FF79747E';
  outlineVariant: string = '#FFCAC4D0';
  scrim: string = '#FF000000';
  surfaceBright: string = '#FFFFFBFE';
  surfaceDim: string = '#FFDED8E1';
  surfaceContainer: string = '#FFF3EDF7';
  surfaceContainerHigh: string = '#FFECE6F0';
  surfaceContainerHighest: string = '#FFE6E0E9';
  surfaceContainerLow: string = '#FFF7F2FA';
  surfaceContainerLowest: string = '#FFFFFFFF';
  primaryFixed: string = '#FFEADDFF';
  primaryFixedDim: string = '#FFD0BCFF';
  onPrimaryFixed: string = '#FF21005D';
  onPrimaryFixedVariant: string = '#FF4F378B';
  secondaryFixed: string = '#FFE8DEF8';
  secondaryFixedDim: string = '#FFCCC2DC';
  onSecondaryFixed: string = '#FF1D192B';
  onSecondaryFixedVariant: string = '#FF4A4458';
  tertiaryFixed: string = '#FFFFD8E4';
  tertiaryFixedDim: string = '#FFEFB8C8';
  onTertiaryFixed: string = '#FF31111D';
  onTertiaryFixedVariant: string = '#FF633B48';
  /** 卡片容器色（上游 cardContainer = surfaceContainerLow） */
  cardContainer: string = '#FFF7F2FA';
  /** 卡片上的强调文字（上游 onCardContainer = primary） */
  onCardContainer: string = '#FF6750A4';
  /** 弹层内容（上游 onSheetContent = surface） */
  onSheetContent: string = '#FFFFFBFE';
  /** 卡片主色容器（上游 cardPrimaryContainer = primaryContainer） */
  cardPrimaryContainer: string = '#FFEADDFF';
  /** 输入框背景；未配置时为空串（上游 Color.Unspecified 的等价物） */
  surfaceInput: string = '';
}

export class ThemeColorSchemeOverride {
  /**
   * 上游 `ColorScheme.toLegadoColorScheme(customBgColor, customFontColor, customTopBarColor,
   * customNavBarColor, surfaceInput)`。
   *
   * customTopBarColor / customNavBarColor 在上游这个重载里**没有被用到**（映射里没有对应字段），
   * 属上游遗留参数，照抄保留签名以便对照，但不参与计算。
   */
  static toLegadoColorScheme(scheme: ColorScheme, customBgColor: string = scheme.background,
    customFontColor: string = scheme.onSurface, surfaceInput: string = ''): LegadoColorScheme {
    const result: LegadoColorScheme = new LegadoColorScheme();
    result.primary = scheme.primary;
    result.onPrimary = scheme.onPrimary;
    result.primaryContainer = scheme.primaryContainer;
    result.onPrimaryContainer = scheme.onPrimaryContainer;
    result.inversePrimary = scheme.inversePrimary;
    result.secondary = scheme.secondary;
    result.onSecondary = scheme.onSecondary;
    result.secondaryContainer = scheme.secondaryContainer;
    result.onSecondaryContainer = scheme.onSecondaryContainer;
    result.tertiary = scheme.tertiary;
    result.onTertiary = scheme.onTertiary;
    result.tertiaryContainer = scheme.tertiaryContainer;
    result.onTertiaryContainer = scheme.onTertiaryContainer;
    result.background = customBgColor;
    result.onBackground = customFontColor;
    result.surface = scheme.surface;
    result.onSurface = customFontColor;
    result.surfaceVariant = scheme.surfaceVariant;
    result.onSurfaceVariant = scheme.onSurfaceVariant;
    // 上游 surfaceTint 取 ColorScheme.surfaceTint，Material 3 缺省即 primary
    result.surfaceTint = scheme.primary;
    result.inverseSurface = scheme.inverseSurface;
    result.inverseOnSurface = scheme.inverseOnSurface;
    result.error = scheme.error;
    result.onError = scheme.onError;
    result.errorContainer = scheme.errorContainer;
    result.onErrorContainer = scheme.onErrorContainer;
    result.outline = scheme.outline;
    result.outlineVariant = scheme.outlineVariant;
    result.scrim = scheme.scrim;
    result.surfaceBright = scheme.surfaceBright;
    result.surfaceDim = scheme.surfaceDim;
    result.surfaceContainer = scheme.surfaceContainer;
    result.surfaceContainerHigh = scheme.surfaceContainerHigh;
    result.surfaceContainerHighest = scheme.surfaceContainerHighest;
    result.surfaceContainerLow = scheme.surfaceContainerLow;
    result.surfaceContainerLowest = scheme.surfaceContainerLowest;
    result.primaryFixed = scheme.primaryFixed;
    result.primaryFixedDim = scheme.primaryFixedDim;
    result.onPrimaryFixed = scheme.onPrimaryFixed;
    result.onPrimaryFixedVariant = scheme.onPrimaryFixedVariant;
    result.secondaryFixed = scheme.secondaryFixed;
    result.secondaryFixedDim = scheme.secondaryFixedDim;
    result.onSecondaryFixed = scheme.onSecondaryFixed;
    result.onSecondaryFixedVariant = scheme.onSecondaryFixedVariant;
    result.tertiaryFixed = scheme.tertiaryFixed;
    result.tertiaryFixedDim = scheme.tertiaryFixedDim;
    result.onTertiaryFixed = scheme.onTertiaryFixed;
    result.onTertiaryFixedVariant = scheme.onTertiaryFixedVariant;
    // Legado 语义色（上游同名映射）
    result.cardContainer = scheme.surfaceContainerLow;
    result.onCardContainer = scheme.primary;
    result.onSheetContent = scheme.surface;
    result.cardPrimaryContainer = scheme.primaryContainer;
    result.surfaceInput = surfaceInput;
    return result;
  }

  /** 上游无参重载 `toLegadoColorScheme()` */
  static of(scheme: ColorScheme): LegadoColorScheme {
    return ThemeColorSchemeOverride.toLegadoColorScheme(scheme);
  }
}
