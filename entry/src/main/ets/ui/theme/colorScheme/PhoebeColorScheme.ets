import { BaseColorScheme } from '../BaseColorScheme';
import { ColorScheme } from '../ColorScheme';

/**
 * 预设色板：Phoebe。
 * Kotlin 源: ui/theme/colorScheme/PhoebeColorScheme.kt（47 个 M3 角色 × 日间/夜间）
 *
 * 色值逐个照抄上游 `Color(0xFFxxxxxxxx)`，没有换算、没有改明度；本文件由脚本从 Kotlin 源生成，
 * 手改会在下次同步时被覆盖。
 */
function buildLight(): ColorScheme {
  const scheme: ColorScheme = ColorScheme.baselineLight();
  scheme.primary = '#FF6B5E10';
  scheme.onPrimary = '#FFFFFFFF';
  scheme.primaryContainer = '#FFF6E388';
  scheme.onPrimaryContainer = '#FF524700';
  scheme.secondary = '#FF475D92';
  scheme.onSecondary = '#FFFFFFFF';
  scheme.secondaryContainer = '#FFD9E2FF';
  scheme.onSecondaryContainer = '#FF2F4578';
  scheme.tertiary = '#FF01677D';
  scheme.onTertiary = '#FFFFFFFF';
  scheme.tertiaryContainer = '#FFB3EBFF';
  scheme.onTertiaryContainer = '#FF004E5F';
  scheme.error = '#FFBA1A1A';
  scheme.onError = '#FFFFFFFF';
  scheme.errorContainer = '#FFFFDAD6';
  scheme.onErrorContainer = '#FF93000A';
  scheme.background = '#FFFFF9EC';
  scheme.onBackground = '#FF1E1C13';
  scheme.surface = '#FFFFF9EC';
  scheme.onSurface = '#FF1E1C13';
  scheme.surfaceVariant = '#FFE9E2D0';
  scheme.onSurfaceVariant = '#FF4A4739';
  scheme.outline = '#FF7C7768';
  scheme.outlineVariant = '#FFCCC6B4';
  scheme.scrim = '#FF000000';
  scheme.inverseSurface = '#FF333027';
  scheme.inverseOnSurface = '#FFF6F0E2';
  scheme.inversePrimary = '#FFD9C76F';
  scheme.primaryFixed = '#FFF6E388';
  scheme.onPrimaryFixed = '#FF211B00';
  scheme.primaryFixedDim = '#FFD9C76F';
  scheme.onPrimaryFixedVariant = '#FF524700';
  scheme.secondaryFixed = '#FFD9E2FF';
  scheme.onSecondaryFixed = '#FF001946';
  scheme.secondaryFixedDim = '#FFB1C5FF';
  scheme.onSecondaryFixedVariant = '#FF2F4578';
  scheme.tertiaryFixed = '#FFB3EBFF';
  scheme.onTertiaryFixed = '#FF001F27';
  scheme.tertiaryFixedDim = '#FF86D1EA';
  scheme.onTertiaryFixedVariant = '#FF004E5F';
  scheme.surfaceDim = '#FFDFDACC';
  scheme.surfaceBright = '#FFFFF9EC';
  scheme.surfaceContainerLowest = '#FFFFFFFF';
  scheme.surfaceContainerLow = '#FFF9F3E5';
  scheme.surfaceContainer = '#FFF4EDDF';
  scheme.surfaceContainerHigh = '#FFEEE8DA';
  scheme.surfaceContainerHighest = '#FFE8E2D4';
  return scheme;
}

function buildDark(): ColorScheme {
  const scheme: ColorScheme = ColorScheme.baselineDark();
  scheme.primary = '#FFD9C76F';
  scheme.onPrimary = '#FF383000';
  scheme.primaryContainer = '#FF524700';
  scheme.onPrimaryContainer = '#FFF6E388';
  scheme.secondary = '#FFB1C5FF';
  scheme.onSecondary = '#FF162E60';
  scheme.secondaryContainer = '#FF2F4578';
  scheme.onSecondaryContainer = '#FFD9E2FF';
  scheme.tertiary = '#FF86D1EA';
  scheme.onTertiary = '#FF003642';
  scheme.tertiaryContainer = '#FF004E5F';
  scheme.onTertiaryContainer = '#FFB3EBFF';
  scheme.error = '#FFFFB4AB';
  scheme.onError = '#FF690005';
  scheme.errorContainer = '#FF93000A';
  scheme.onErrorContainer = '#FFFFDAD6';
  scheme.background = '#FF15130C';
  scheme.onBackground = '#FFE8E2D4';
  scheme.surface = '#FF15130C';
  scheme.onSurface = '#FFE8E2D4';
  scheme.surfaceVariant = '#FF4A4739';
  scheme.onSurfaceVariant = '#FFCCC6B4';
  scheme.outline = '#FF969180';
  scheme.outlineVariant = '#FF4A4739';
  scheme.scrim = '#FF000000';
  scheme.inverseSurface = '#FFE8E2D4';
  scheme.inverseOnSurface = '#FF333027';
  scheme.inversePrimary = '#FF6B5E10';
  scheme.primaryFixed = '#FFF6E388';
  scheme.onPrimaryFixed = '#FF211B00';
  scheme.primaryFixedDim = '#FFD9C76F';
  scheme.onPrimaryFixedVariant = '#FF524700';
  scheme.secondaryFixed = '#FFD9E2FF';
  scheme.onSecondaryFixed = '#FF001946';
  scheme.secondaryFixedDim = '#FFB1C5FF';
  scheme.onSecondaryFixedVariant = '#FF2F4578';
  scheme.tertiaryFixed = '#FFB3EBFF';
  scheme.onTertiaryFixed = '#FF001F27';
  scheme.tertiaryFixedDim = '#FF86D1EA';
  scheme.onTertiaryFixedVariant = '#FF004E5F';
  scheme.surfaceDim = '#FF15130C';
  scheme.surfaceBright = '#FF3C3930';
  scheme.surfaceContainerLowest = '#FF100E07';
  scheme.surfaceContainerLow = '#FF1E1C13';
  scheme.surfaceContainer = '#FF222017';
  scheme.surfaceContainerHigh = '#FF2C2A21';
  scheme.surfaceContainerHighest = '#FF37352B';
  return scheme;
}

/** 上游 `object PhoebeColorScheme` */
export const PHOEBE_COLOR_SCHEME: BaseColorScheme = new BaseColorScheme(buildLight(), buildDark());
