import { BaseColorScheme } from '../BaseColorScheme';
import { ColorScheme } from '../ColorScheme';

/**
 * 预设色板：Carlotta。
 * Kotlin 源: ui/theme/colorScheme/CarlottaColorScheme.kt（47 个 M3 角色 × 日间/夜间）
 *
 * 色值逐个照抄上游 `Color(0xFFxxxxxxxx)`，没有换算、没有改明度；本文件由脚本从 Kotlin 源生成，
 * 手改会在下次同步时被覆盖。
 */
function buildLight(): ColorScheme {
  const scheme: ColorScheme = ColorScheme.baselineLight();
  scheme.primary = '#FF8B4A62';
  scheme.onPrimary = '#FFFFFFFF';
  scheme.primaryContainer = '#FFFFD9E3';
  scheme.onPrimaryContainer = '#FF6F334A';
  scheme.secondary = '#FF74565F';
  scheme.onSecondary = '#FFFFFFFF';
  scheme.secondaryContainer = '#FFFFD9E3';
  scheme.onSecondaryContainer = '#FF5A3F48';
  scheme.tertiary = '#FF7D5635';
  scheme.onTertiary = '#FFFFFFFF';
  scheme.tertiaryContainer = '#FFFFDCC2';
  scheme.onTertiaryContainer = '#FF623F20';
  scheme.error = '#FFBA1A1A';
  scheme.onError = '#FFFFFFFF';
  scheme.errorContainer = '#FFFFDAD6';
  scheme.onErrorContainer = '#FF93000A';
  scheme.background = '#FFFFF8F8';
  scheme.onBackground = '#FF22191C';
  scheme.surface = '#FFFFF8F8';
  scheme.onSurface = '#FF22191C';
  scheme.surfaceVariant = '#FFF2DDE2';
  scheme.onSurfaceVariant = '#FF514347';
  scheme.outline = '#FF837377';
  scheme.outlineVariant = '#FFD5C2C6';
  scheme.scrim = '#FF000000';
  scheme.inverseSurface = '#FF372E30';
  scheme.inverseOnSurface = '#FFFDEDF0';
  scheme.inversePrimary = '#FFFFB0CA';
  scheme.primaryFixed = '#FFFFD9E3';
  scheme.onPrimaryFixed = '#FF39071E';
  scheme.primaryFixedDim = '#FFFFB0CA';
  scheme.onPrimaryFixedVariant = '#FF6F334A';
  scheme.secondaryFixed = '#FFFFD9E3';
  scheme.onSecondaryFixed = '#FF2B151D';
  scheme.secondaryFixedDim = '#FFE2BDC7';
  scheme.onSecondaryFixedVariant = '#FF5A3F48';
  scheme.tertiaryFixed = '#FFFFDCC2';
  scheme.onTertiaryFixed = '#FF2E1500';
  scheme.tertiaryFixedDim = '#FFEFBC94';
  scheme.onTertiaryFixedVariant = '#FF623F20';
  scheme.surfaceDim = '#FFE6D6D9';
  scheme.surfaceBright = '#FFFFF8F8';
  scheme.surfaceContainerLowest = '#FFFFFFFF';
  scheme.surfaceContainerLow = '#FFFFF0F2';
  scheme.surfaceContainer = '#FFFAEAED';
  scheme.surfaceContainerHigh = '#FFF4E4E7';
  scheme.surfaceContainerHighest = '#FFEFDFE2';
  return scheme;
}

function buildDark(): ColorScheme {
  const scheme: ColorScheme = ColorScheme.baselineDark();
  scheme.primary = '#FFFFB0CA';
  scheme.onPrimary = '#FF541D33';
  scheme.primaryContainer = '#FF6F334A';
  scheme.onPrimaryContainer = '#FFFFD9E3';
  scheme.secondary = '#FFE2BDC7';
  scheme.onSecondary = '#FF422931';
  scheme.secondaryContainer = '#FF5A3F48';
  scheme.onSecondaryContainer = '#FFFFD9E3';
  scheme.tertiary = '#FFEFBC94';
  scheme.onTertiary = '#FF48290C';
  scheme.tertiaryContainer = '#FF623F20';
  scheme.onTertiaryContainer = '#FFFFDCC2';
  scheme.error = '#FFFFB4AB';
  scheme.onError = '#FF690005';
  scheme.errorContainer = '#FF93000A';
  scheme.onErrorContainer = '#FFFFDAD6';
  scheme.background = '#FF191114';
  scheme.onBackground = '#FFEFDFE2';
  scheme.surface = '#FF191114';
  scheme.onSurface = '#FFEFDFE2';
  scheme.surfaceVariant = '#FF514347';
  scheme.onSurfaceVariant = '#FFD5C2C6';
  scheme.outline = '#FF9E8C90';
  scheme.outlineVariant = '#FF514347';
  scheme.scrim = '#FF000000';
  scheme.inverseSurface = '#FFEFDFE2';
  scheme.inverseOnSurface = '#FF372E30';
  scheme.inversePrimary = '#FF8B4A62';
  scheme.primaryFixed = '#FFFFD9E3';
  scheme.onPrimaryFixed = '#FF39071E';
  scheme.primaryFixedDim = '#FFFFB0CA';
  scheme.onPrimaryFixedVariant = '#FF6F334A';
  scheme.secondaryFixed = '#FFFFD9E3';
  scheme.onSecondaryFixed = '#FF2B151D';
  scheme.secondaryFixedDim = '#FFE2BDC7';
  scheme.onSecondaryFixedVariant = '#FF5A3F48';
  scheme.tertiaryFixed = '#FFFFDCC2';
  scheme.onTertiaryFixed = '#FF2E1500';
  scheme.tertiaryFixedDim = '#FFEFBC94';
  scheme.onTertiaryFixedVariant = '#FF623F20';
  scheme.surfaceDim = '#FF191114';
  scheme.surfaceBright = '#FF403739';
  scheme.surfaceContainerLowest = '#FF140C0E';
  scheme.surfaceContainerLow = '#FF22191C';
  scheme.surfaceContainer = '#FF261D20';
  scheme.surfaceContainerHigh = '#FF31282A';
  scheme.surfaceContainerHighest = '#FF3C3235';
  return scheme;
}

/** 上游 `object CarlottaColorScheme` */
export const CARLOTTA_COLOR_SCHEME: BaseColorScheme = new BaseColorScheme(buildLight(), buildDark());
