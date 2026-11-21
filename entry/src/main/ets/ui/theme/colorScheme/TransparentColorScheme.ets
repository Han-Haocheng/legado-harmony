import { BaseColorScheme } from '../BaseColorScheme';
import { ColorScheme } from '../ColorScheme';

/**
 * 预设色板：Transparent。
 * Kotlin 源: ui/theme/colorScheme/TransparentColorScheme.kt（47 个 M3 角色 × 日间/夜间）
 *
 * 色值逐个照抄上游 `Color(0xFFxxxxxxxx)`，没有换算、没有改明度；本文件由脚本从 Kotlin 源生成，
 * 手改会在下次同步时被覆盖。
 */
function buildLight(): ColorScheme {
  const scheme: ColorScheme = ColorScheme.baselineLight();
  scheme.primary = '#FF000000';
  scheme.onPrimary = '#FFFFFFFF';
  scheme.primaryContainer = '#B0FFFFFF';
  scheme.onPrimaryContainer = '#FF000000';
  scheme.secondary = '#FF000000';
  scheme.onSecondary = '#B0FFFFFF';
  scheme.secondaryContainer = '#B0FFFFFF';
  scheme.onSecondaryContainer = '#FF000000';
  scheme.tertiary = '#FF000000';
  scheme.onTertiary = '#FF000000';
  scheme.tertiaryContainer = '#B0FFFFFF';
  scheme.onTertiaryContainer = '#FF000000';
  scheme.error = '#FFBA1A1A';
  scheme.onError = '#FFFFFFFF';
  scheme.errorContainer = '#FFFFDAD6';
  scheme.onErrorContainer = '#FF93000A';
  scheme.background = '#00FFFFFF';
  scheme.onBackground = '#FF1E1C13';
  scheme.surface = '#00FFFFFF';
  scheme.onSurface = '#FF1E1C13';
  scheme.surfaceVariant = '#1A000000';
  scheme.onSurfaceVariant = '#80000000';
  scheme.outline = '#FF7C7768';
  scheme.outlineVariant = '#FFCCC6B4';
  scheme.scrim = '#33000000';
  scheme.inverseSurface = '#FF333027';
  scheme.inverseOnSurface = '#FFF6F0E2';
  scheme.inversePrimary = '#A0FFFFFF';
  scheme.primaryFixed = '#A0FFFFFF';
  scheme.onPrimaryFixed = '#FF211B00';
  scheme.primaryFixedDim = '#B0FFFFFF';
  scheme.onPrimaryFixedVariant = '#B0FFFFFF';
  scheme.secondaryFixed = '#B0FFFFFF';
  scheme.onSecondaryFixed = '#FF000000';
  scheme.secondaryFixedDim = '#B0FFFFFF';
  scheme.onSecondaryFixedVariant = '#B0FFFFFF';
  scheme.tertiaryFixed = '#B0FFFFFF';
  scheme.onTertiaryFixed = '#FF000000';
  scheme.tertiaryFixedDim = '#B0FFFFFF';
  scheme.onTertiaryFixedVariant = '#B0FFFFFF';
  scheme.surfaceDim = '#1AFFFFFF';
  scheme.surfaceBright = '#33FFFFFF';
  scheme.surfaceContainerLowest = '#0DFFFFFF';
  scheme.surfaceContainerLow = '#8FFFFFFF';
  scheme.surfaceContainer = '#33FFFFFF';
  scheme.surfaceContainerHigh = '#4DFFFFFF';
  scheme.surfaceContainerHighest = '#66FFFFFF';
  return scheme;
}

function buildDark(): ColorScheme {
  const scheme: ColorScheme = ColorScheme.baselineDark();
  scheme.primary = '#A0FFFFFF';
  scheme.onPrimary = '#FF000000';
  scheme.primaryContainer = '#80FFFFFF';
  scheme.onPrimaryContainer = '#FF000000';
  scheme.secondary = '#80FFFFFF';
  scheme.onSecondary = '#FF000000';
  scheme.secondaryContainer = '#A0FFFFFF';
  scheme.onSecondaryContainer = '#FF000000';
  scheme.tertiary = '#80FFFFFF';
  scheme.onTertiary = '#FF000000';
  scheme.tertiaryContainer = '#40FFFFFF';
  scheme.onTertiaryContainer = '#FF000000';
  scheme.error = '#FFCF6679';
  scheme.onError = '#FF000000';
  scheme.errorContainer = '#FF8B0000';
  scheme.onErrorContainer = '#FFFFFFFF';
  scheme.background = '#00000000';
  scheme.onBackground = '#FFEDE6FF';
  scheme.surface = '#00FFFFFF';
  scheme.onSurface = '#FFEDE6FF';
  scheme.surfaceVariant = '#40FFFFFF';
  scheme.onSurfaceVariant = '#B3FFFFFF';
  scheme.outline = '#8AFFFFFF';
  scheme.outlineVariant = '#33FFFFFF';
  scheme.scrim = '#66000000';
  scheme.inverseSurface = '#FFFFF9EC';
  scheme.inverseOnSurface = '#FF1E1C13';
  scheme.inversePrimary = '#A0FFFFFF';
  scheme.primaryFixed = '#A0FFFFFF';
  scheme.onPrimaryFixed = '#FF000000';
  scheme.primaryFixedDim = '#A0FFFFFF';
  scheme.onPrimaryFixedVariant = '#A0FFFFFF';
  scheme.secondaryFixed = '#A0FFFFFF';
  scheme.onSecondaryFixed = '#FF000000';
  scheme.secondaryFixedDim = '#A0FFFFFF';
  scheme.onSecondaryFixedVariant = '#A0FFFFFF';
  scheme.tertiaryFixed = '#A0FFFFFF';
  scheme.onTertiaryFixed = '#FF000000';
  scheme.tertiaryFixedDim = '#A0FFFFFF';
  scheme.onTertiaryFixedVariant = '#A0FFFFFF';
  scheme.surfaceDim = '#1AFFFFFF';
  scheme.surfaceBright = '#33FFFFFF';
  scheme.surfaceContainerLowest = '#0DFFFFFF';
  scheme.surfaceContainerLow = '#8F000000';
  scheme.surfaceContainer = '#33FFFFFF';
  scheme.surfaceContainerHigh = '#4DFFFFFF';
  scheme.surfaceContainerHighest = '#66FFFFFF';
  return scheme;
}

/** 上游 `object TransparentColorScheme` */
export const TRANSPARENT_COLOR_SCHEME: BaseColorScheme = new BaseColorScheme(buildLight(), buildDark());
