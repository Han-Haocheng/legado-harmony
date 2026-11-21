import { BaseColorScheme } from '../BaseColorScheme';
import { ColorScheme } from '../ColorScheme';

/**
 * 预设色板：Elink。
 * Kotlin 源: ui/theme/colorScheme/ElinkColorScheme.kt（47 个 M3 角色 × 日间/夜间）
 *
 * 色值逐个照抄上游 `Color(0xFFxxxxxxxx)`，没有换算、没有改明度；本文件由脚本从 Kotlin 源生成，
 * 手改会在下次同步时被覆盖。
 */
function buildLight(): ColorScheme {
  const scheme: ColorScheme = ColorScheme.baselineLight();
  scheme.primary = '#FF000000';
  scheme.onPrimary = '#FFFFFFFF';
  scheme.primaryContainer = '#FF000000';
  scheme.onPrimaryContainer = '#FFFFFFFF';
  scheme.secondary = '#FF000000';
  scheme.onSecondary = '#FFFFFFFF';
  scheme.secondaryContainer = '#FF808080';
  scheme.onSecondaryContainer = '#FFFFFFFF';
  scheme.tertiary = '#FF000000';
  scheme.onTertiary = '#FFFFFFFF';
  scheme.tertiaryContainer = '#FF000000';
  scheme.onTertiaryContainer = '#FFFFFFFF';
  scheme.error = '#FFBA1A1A';
  scheme.onError = '#FFFFFFFF';
  scheme.errorContainer = '#FFFFDAD6';
  scheme.onErrorContainer = '#FF93000A';
  scheme.background = '#FFFFFFFF';
  scheme.onBackground = '#FF000000';
  scheme.surface = '#FFFFFFFF';
  scheme.onSurface = '#FF000000';
  scheme.surfaceVariant = '#FFFFFFFF';
  scheme.onSurfaceVariant = '#FF000000';
  scheme.outline = '#FF000000';
  scheme.outlineVariant = '#FF000000';
  scheme.scrim = '#FF000000';
  scheme.inverseSurface = '#FF313030';
  scheme.inverseOnSurface = '#FFFFFFFF';
  scheme.inversePrimary = '#FFFFFFFF';
  scheme.primaryFixed = '#FFFFFFFF';
  scheme.onPrimaryFixed = '#FF1A1C1C';
  scheme.primaryFixedDim = '#FFC6C6C7';
  scheme.onPrimaryFixedVariant = '#FF454747';
  scheme.secondaryFixed = '#FFE2E2E2';
  scheme.onSecondaryFixed = '#FF1B1B1B';
  scheme.secondaryFixedDim = '#FFC6C6C6';
  scheme.onSecondaryFixedVariant = '#FF474747';
  scheme.tertiaryFixed = '#FFFFFFFF';
  scheme.onTertiaryFixed = '#FF1B1B1B';
  scheme.tertiaryFixedDim = '#FFC6C6C6';
  scheme.onTertiaryFixedVariant = '#FF474747';
  scheme.surfaceDim = '#FFFFFFFF';
  scheme.surfaceBright = '#FFFFFFFF';
  scheme.surfaceContainerLowest = '#FFFFFFFF';
  scheme.surfaceContainerLow = '#FFFFFFFF';
  scheme.surfaceContainer = '#FFFFFFFF';
  scheme.surfaceContainerHigh = '#FFFFFFFF';
  scheme.surfaceContainerHighest = '#FFFFFFFF';
  return scheme;
}

function buildDark(): ColorScheme {
  const scheme: ColorScheme = ColorScheme.baselineDark();
  scheme.primary = '#FFFFFFFF';
  scheme.onPrimary = '#FF000000';
  scheme.primaryContainer = '#FFFFFFFF';
  scheme.onPrimaryContainer = '#FF000000';
  scheme.secondary = '#FFFFFFFF';
  scheme.onSecondary = '#FF000000';
  scheme.secondaryContainer = '#FF808080';
  scheme.onSecondaryContainer = '#FFFFFFFF';
  scheme.tertiary = '#FFFFFFFF';
  scheme.onTertiary = '#FF000000';
  scheme.tertiaryContainer = '#FFFFFFFF';
  scheme.onTertiaryContainer = '#FF000000';
  scheme.error = '#FFFFB4AB';
  scheme.onError = '#FF690005';
  scheme.errorContainer = '#FF93000A';
  scheme.onErrorContainer = '#FFFFDAD6';
  scheme.background = '#FF000000';
  scheme.onBackground = '#FFFFFFFF';
  scheme.surface = '#FF000000';
  scheme.onSurface = '#FFFFFFFF';
  scheme.surfaceVariant = '#FF444846';
  scheme.onSurfaceVariant = '#FFC4C7C5';
  scheme.outline = '#FF8E918F';
  scheme.outlineVariant = '#FF444846';
  scheme.scrim = '#FF000000';
  scheme.inverseSurface = '#FFE5E2E1';
  scheme.inverseOnSurface = '#FF313030';
  scheme.inversePrimary = '#FF5D5F5F';
  scheme.primaryFixed = '#FFE2E2E2';
  scheme.onPrimaryFixed = '#FF1A1C1C';
  scheme.primaryFixedDim = '#FFC6C6C7';
  scheme.onPrimaryFixedVariant = '#FF454747';
  scheme.secondaryFixed = '#FFE2E2E2';
  scheme.onSecondaryFixed = '#FF1B1B1B';
  scheme.secondaryFixedDim = '#FFC6C6C6';
  scheme.onSecondaryFixedVariant = '#FF474747';
  scheme.tertiaryFixed = '#FFE2E2E2';
  scheme.onTertiaryFixed = '#FF1B1B1B';
  scheme.tertiaryFixedDim = '#FFC6C6C6';
  scheme.onTertiaryFixedVariant = '#FF474747';
  scheme.surfaceDim = '#FF141313';
  scheme.surfaceBright = '#FF3A3939';
  scheme.surfaceContainerLowest = '#FF0E0E0E';
  scheme.surfaceContainerLow = '#FF1C1B1B';
  scheme.surfaceContainer = '#FF000000';
  scheme.surfaceContainerHigh = '#FF2A2A2A';
  scheme.surfaceContainerHighest = '#FF353434';
  return scheme;
}

/** 上游 `object ElinkColorScheme` */
export const ELINK_COLOR_SCHEME: BaseColorScheme = new BaseColorScheme(buildLight(), buildDark());
