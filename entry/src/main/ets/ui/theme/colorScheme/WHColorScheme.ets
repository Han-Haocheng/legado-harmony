import { BaseColorScheme } from '../BaseColorScheme';
import { ColorScheme } from '../ColorScheme';

/**
 * 预设色板：WH。
 * Kotlin 源: ui/theme/colorScheme/WHColorScheme.kt（47 个 M3 角色 × 日间/夜间）
 *
 * 色值逐个照抄上游 `Color(0xFFxxxxxxxx)`，没有换算、没有改明度；本文件由脚本从 Kotlin 源生成，
 * 手改会在下次同步时被覆盖。
 */
function buildLight(): ColorScheme {
  const scheme: ColorScheme = ColorScheme.baselineLight();
  scheme.primary = '#FF5C5C5C';
  scheme.onPrimary = '#FFFFFFFF';
  scheme.primaryContainer = '#FF747474';
  scheme.onPrimaryContainer = '#FFFEFCFC';
  scheme.secondary = '#FF5F5E5E';
  scheme.onSecondary = '#FFFFFFFF';
  scheme.secondaryContainer = '#FFE2DFDE';
  scheme.onSecondaryContainer = '#FF636262';
  scheme.tertiary = '#FF5E5B5D';
  scheme.onTertiary = '#FFFFFFFF';
  scheme.tertiaryContainer = '#FF777375';
  scheme.onTertiaryContainer = '#FFFFFBFF';
  scheme.error = '#FFBA1A1A';
  scheme.onError = '#FFFFFFFF';
  scheme.errorContainer = '#FFFFDAD6';
  scheme.onErrorContainer = '#FF93000A';
  scheme.background = '#FFFAFAFA';
  scheme.onBackground = '#FF1C1B1B';
  scheme.surface = '#FFF8F8F8';
  scheme.onSurface = '#FF1C1B1B';
  scheme.surfaceVariant = '#FFE0E3E3';
  scheme.onSurfaceVariant = '#FF444748';
  scheme.outline = '#FF747878';
  scheme.outlineVariant = '#FFC4C7C7';
  scheme.scrim = '#FF000000';
  scheme.inverseSurface = '#FF313030';
  scheme.inverseOnSurface = '#FFF4F0EF';
  scheme.inversePrimary = '#FFC7C6C6';
  scheme.primaryFixed = '#FFE3E2E2';
  scheme.onPrimaryFixed = '#FF1A1C1C';
  scheme.primaryFixedDim = '#FFC7C6C6';
  scheme.onPrimaryFixedVariant = '#FF454747';
  scheme.secondaryFixed = '#FFE2DFDE';
  scheme.onSecondaryFixed = '#FF1C1B1B';
  scheme.secondaryFixedDim = '#FFC6C6C6';
  scheme.onSecondaryFixedVariant = '#FF474747';
  scheme.tertiaryFixed = '#FFE5E2E4';
  scheme.onTertiaryFixed = '#FF1C1B1D';
  scheme.tertiaryFixedDim = '#FFC9C5C7';
  scheme.onTertiaryFixedVariant = '#FF494648';
  scheme.surfaceDim = '#FFDDD9D8';
  scheme.surfaceBright = '#FFF8F8F8';
  scheme.surfaceContainerLowest = '#FFFFFFFF';
  scheme.surfaceContainerLow = '#FFF7F3F2';
  scheme.surfaceContainer = '#FFF1EDEC';
  scheme.surfaceContainerHigh = '#FFEBE7E7';
  scheme.surfaceContainerHighest = '#FFE5E2E1';
  return scheme;
}

function buildDark(): ColorScheme {
  const scheme: ColorScheme = ColorScheme.baselineDark();
  scheme.primary = '#FFC7C6C6';
  scheme.onPrimary = '#FF303031';
  scheme.primaryContainer = '#FF919090';
  scheme.onPrimaryContainer = '#FF050606';
  scheme.secondary = '#FFC8C6C5';
  scheme.onSecondary = '#FF303030';
  scheme.secondaryContainer = '#FF474746';
  scheme.onSecondaryContainer = '#FFB7B5B4';
  scheme.tertiary = '#FFCBC5C7';
  scheme.onTertiary = '#FF323031';
  scheme.tertiaryContainer = '#FF948F91';
  scheme.onTertiaryContainer = '#FF060506';
  scheme.error = '#FFFFB4AB';
  scheme.onError = '#FF690005';
  scheme.errorContainer = '#FF93000A';
  scheme.onErrorContainer = '#FFFFDAD6';
  scheme.background = '#FF141313';
  scheme.onBackground = '#FFE5E2E1';
  scheme.surface = '#FF141313';
  scheme.onSurface = '#FFE5E2E1';
  scheme.surfaceVariant = '#FF444748';
  scheme.onSurfaceVariant = '#FFC4C7C7';
  scheme.outline = '#FF8E918F';
  scheme.outlineVariant = '#FF444748';
  scheme.scrim = '#FF000000';
  scheme.inverseSurface = '#FFE5E2E1';
  scheme.inverseOnSurface = '#FF313030';
  scheme.inversePrimary = '#FF5E5E5E';
  scheme.primaryFixed = '#FFE3E2E2';
  scheme.onPrimaryFixed = '#FF1A1C1C';
  scheme.primaryFixedDim = '#FFC7C6C6';
  scheme.onPrimaryFixedVariant = '#FF454747';
  scheme.secondaryFixed = '#FFE2DFDE';
  scheme.onSecondaryFixed = '#FF1C1B1B';
  scheme.secondaryFixedDim = '#FFC6C6C6';
  scheme.onSecondaryFixedVariant = '#FF474747';
  scheme.tertiaryFixed = '#FFE5E2E4';
  scheme.onTertiaryFixed = '#FF1C1B1D';
  scheme.tertiaryFixedDim = '#FFC9C5C7';
  scheme.onTertiaryFixedVariant = '#FF494648';
  scheme.surfaceDim = '#FF141313';
  scheme.surfaceBright = '#FF3A3939';
  scheme.surfaceContainerLowest = '#FF0E0E0E';
  scheme.surfaceContainerLow = '#FF1C1B1B';
  scheme.surfaceContainer = '#FF201F1F';
  scheme.surfaceContainerHigh = '#FF2A2A2A';
  scheme.surfaceContainerHighest = '#FF353434';
  return scheme;
}

/** 上游 `object WHColorScheme` */
export const WH_COLOR_SCHEME: BaseColorScheme = new BaseColorScheme(buildLight(), buildDark());
