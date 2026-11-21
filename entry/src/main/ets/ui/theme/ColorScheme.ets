/**
 * Material 3 配色方案（47 个角色）。
 * Kotlin 源: androidx.compose.material3.ColorScheme（上游 ui/theme/colorScheme/*.kt 里 lightColorScheme/darkColorScheme 的
 * 参数面）+ ui/theme/BaseColorScheme.kt
 *
 * 只保留上游 12 套预设实际用到的 47 个角色（没有一个预设用到 surfaceTint / outlineVariant 之外的角色）。
 * 颜色一律存 ARGB 字符串（'#AARRGGBB'），可以直接喂给 ArkUI 的 fontColor / backgroundColor。
 *
 * baselineLight() / baselineDark() 是 Compose Material3 `lightColorScheme()` / `darkColorScheme()` 的缺省值，
 * 只在某个预设漏写某个角色时兜底——12 套预设都写满 47 个角色，正常情况下不会走到兜底值。
 */
export class ColorScheme {
  primary: string = '#FF6750A4';
  onPrimary: string = '#FFFFFFFF';
  primaryContainer: string = '#FFEADDFF';
  onPrimaryContainer: string = '#FF21005D';
  secondary: string = '#FF625B71';
  onSecondary: string = '#FFFFFFFF';
  secondaryContainer: string = '#FFE8DEF8';
  onSecondaryContainer: string = '#FF1D192B';
  tertiary: string = '#FF7D5260';
  onTertiary: string = '#FFFFFFFF';
  tertiaryContainer: string = '#FFFFD8E4';
  onTertiaryContainer: string = '#FF31111D';
  error: string = '#FFB3261E';
  onError: string = '#FFFFFFFF';
  errorContainer: string = '#FFF9DEDC';
  onErrorContainer: string = '#FF410E0B';
  background: string = '#FFFFFBFE';
  onBackground: string = '#FF1C1B1F';
  surface: string = '#FFFFFBFE';
  onSurface: string = '#FF1C1B1F';
  surfaceVariant: string = '#FFE7E0EC';
  onSurfaceVariant: string = '#FF49454F';
  outline: string = '#FF79747E';
  outlineVariant: string = '#FFCAC4D0';
  scrim: string = '#FF000000';
  inverseSurface: string = '#FF313033';
  inverseOnSurface: string = '#FFF4EFF4';
  inversePrimary: string = '#FFD0BCFF';
  primaryFixed: string = '#FFEADDFF';
  onPrimaryFixed: string = '#FF21005D';
  primaryFixedDim: string = '#FFD0BCFF';
  onPrimaryFixedVariant: string = '#FF4F378B';
  secondaryFixed: string = '#FFE8DEF8';
  onSecondaryFixed: string = '#FF1D192B';
  secondaryFixedDim: string = '#FFCCC2DC';
  onSecondaryFixedVariant: string = '#FF4A4458';
  tertiaryFixed: string = '#FFFFD8E4';
  onTertiaryFixed: string = '#FF31111D';
  tertiaryFixedDim: string = '#FFEFB8C8';
  onTertiaryFixedVariant: string = '#FF633B48';
  surfaceDim: string = '#FFDED8E1';
  surfaceBright: string = '#FFFFFBFE';
  surfaceContainerLowest: string = '#FFFFFFFF';
  surfaceContainerLow: string = '#FFF7F2FA';
  surfaceContainer: string = '#FFF3EDF7';
  surfaceContainerHigh: string = '#FFECE6F0';
  surfaceContainerHighest: string = '#FFE6E0E9';

  /** Compose lightColorScheme() 的缺省组合 */
  static baselineLight(): ColorScheme {
    return new ColorScheme();
  }

  /** Compose darkColorScheme() 的缺省组合（本类字段默认是浅色值，这里逐项覆盖成深色基线） */
  static baselineDark(): ColorScheme {
    const scheme: ColorScheme = new ColorScheme();
    scheme.primary = '#FFD0BCFF';
    scheme.onPrimary = '#FF381E72';
    scheme.primaryContainer = '#FF4F378B';
    scheme.onPrimaryContainer = '#FFEADDFF';
    scheme.secondary = '#FFCCC2DC';
    scheme.onSecondary = '#FF332D41';
    scheme.secondaryContainer = '#FF4A4458';
    scheme.onSecondaryContainer = '#FFE8DEF8';
    scheme.tertiary = '#FFEFB8C8';
    scheme.onTertiary = '#FF492532';
    scheme.tertiaryContainer = '#FF633B48';
    scheme.onTertiaryContainer = '#FFFFD8E4';
    scheme.error = '#FFF2B8B5';
    scheme.onError = '#FF601410';
    scheme.errorContainer = '#FF8C1D18';
    scheme.onErrorContainer = '#FFF9DEDC';
    scheme.background = '#FF1C1B1F';
    scheme.onBackground = '#FFE6E1E5';
    scheme.surface = '#FF1C1B1F';
    scheme.onSurface = '#FFE6E1E5';
    scheme.surfaceVariant = '#FF49454F';
    scheme.onSurfaceVariant = '#FFCAC4D0';
    scheme.outline = '#FF938F99';
    scheme.outlineVariant = '#FF49454F';
    scheme.scrim = '#FF000000';
    scheme.inverseSurface = '#FFE6E1E5';
    scheme.inverseOnSurface = '#FF313033';
    scheme.inversePrimary = '#FF6750A4';
    scheme.primaryFixed = '#FFEADDFF';
    scheme.onPrimaryFixed = '#FF21005D';
    scheme.primaryFixedDim = '#FFD0BCFF';
    scheme.onPrimaryFixedVariant = '#FF4F378B';
    scheme.secondaryFixed = '#FFE8DEF8';
    scheme.onSecondaryFixed = '#FF1D192B';
    scheme.secondaryFixedDim = '#FFCCC2DC';
    scheme.onSecondaryFixedVariant = '#FF4A4458';
    scheme.tertiaryFixed = '#FFFFD8E4';
    scheme.onTertiaryFixed = '#FF31111D';
    scheme.tertiaryFixedDim = '#FFEFB8C8';
    scheme.onTertiaryFixedVariant = '#FF633B48';
    scheme.surfaceDim = '#FF1C1B1F';
    scheme.surfaceBright = '#FF3B383E';
    scheme.surfaceContainerLowest = '#FF0F0D13';
    scheme.surfaceContainerLow = '#FF1C1B1F';
    scheme.surfaceContainer = '#FF212025';
    scheme.surfaceContainerHigh = '#FF2B292F';
    scheme.surfaceContainerHighest = '#FF36343A';
    return scheme;
  }

  /** 浅拷贝（上游 Compose ColorScheme.copy(...) 的等价物） */
  clone(): ColorScheme {
    const scheme: ColorScheme = new ColorScheme();
    scheme.primary = this.primary;
    scheme.onPrimary = this.onPrimary;
    scheme.primaryContainer = this.primaryContainer;
    scheme.onPrimaryContainer = this.onPrimaryContainer;
    scheme.secondary = this.secondary;
    scheme.onSecondary = this.onSecondary;
    scheme.secondaryContainer = this.secondaryContainer;
    scheme.onSecondaryContainer = this.onSecondaryContainer;
    scheme.tertiary = this.tertiary;
    scheme.onTertiary = this.onTertiary;
    scheme.tertiaryContainer = this.tertiaryContainer;
    scheme.onTertiaryContainer = this.onTertiaryContainer;
    scheme.error = this.error;
    scheme.onError = this.onError;
    scheme.errorContainer = this.errorContainer;
    scheme.onErrorContainer = this.onErrorContainer;
    scheme.background = this.background;
    scheme.onBackground = this.onBackground;
    scheme.surface = this.surface;
    scheme.onSurface = this.onSurface;
    scheme.surfaceVariant = this.surfaceVariant;
    scheme.onSurfaceVariant = this.onSurfaceVariant;
    scheme.outline = this.outline;
    scheme.outlineVariant = this.outlineVariant;
    scheme.scrim = this.scrim;
    scheme.inverseSurface = this.inverseSurface;
    scheme.inverseOnSurface = this.inverseOnSurface;
    scheme.inversePrimary = this.inversePrimary;
    scheme.primaryFixed = this.primaryFixed;
    scheme.onPrimaryFixed = this.onPrimaryFixed;
    scheme.primaryFixedDim = this.primaryFixedDim;
    scheme.onPrimaryFixedVariant = this.onPrimaryFixedVariant;
    scheme.secondaryFixed = this.secondaryFixed;
    scheme.onSecondaryFixed = this.onSecondaryFixed;
    scheme.secondaryFixedDim = this.secondaryFixedDim;
    scheme.onSecondaryFixedVariant = this.onSecondaryFixedVariant;
    scheme.tertiaryFixed = this.tertiaryFixed;
    scheme.onTertiaryFixed = this.onTertiaryFixed;
    scheme.tertiaryFixedDim = this.tertiaryFixedDim;
    scheme.onTertiaryFixedVariant = this.onTertiaryFixedVariant;
    scheme.surfaceDim = this.surfaceDim;
    scheme.surfaceBright = this.surfaceBright;
    scheme.surfaceContainerLowest = this.surfaceContainerLowest;
    scheme.surfaceContainerLow = this.surfaceContainerLow;
    scheme.surfaceContainer = this.surfaceContainer;
    scheme.surfaceContainerHigh = this.surfaceContainerHigh;
    scheme.surfaceContainerHighest = this.surfaceContainerHighest;
    return scheme;
  }
}
