import { BaseColorScheme } from '../BaseColorScheme';
import { ColorScheme } from '../ColorScheme';

/**
 * 预设色板：Lemon。
 * Kotlin 源: ui/theme/colorScheme/LemonColorScheme.kt（47 个 M3 角色 × 日间/夜间）
 *
 * 色值逐个照抄上游 `Color(0xFFxxxxxxxx)`，没有换算、没有改明度；本文件由脚本从 Kotlin 源生成，
 * 手改会在下次同步时被覆盖。
 */
function buildLight(): ColorScheme {
  const scheme: ColorScheme = ColorScheme.baselineLight();
  scheme.primary = '#FF6D5E0F';
  scheme.onPrimary = '#FFFFFFFF';
  scheme.primaryContainer = '#FFF8E287';
  scheme.onPrimaryContainer = '#FF534600';
  scheme.secondary = '#FF665E40';
  scheme.onSecondary = '#FFFFFFFF';
  scheme.secondaryContainer = '#FFEEE2BC';
  scheme.onSecondaryContainer = '#FF4E472A';
  scheme.tertiary = '#FF43664E';
  scheme.onTertiary = '#FFFFFFFF';
  scheme.tertiaryContainer = '#FFC5ECCE';
  scheme.onTertiaryContainer = '#FF2C4E38';
  scheme.error = '#FFBA1A1A';
  scheme.onError = '#FFFFFFFF';
  scheme.errorContainer = '#FFFFDAD6';
  scheme.onErrorContainer = '#FF93000A';
  scheme.background = '#FFFFF9EE';
  scheme.onBackground = '#FF1E1B13';
  scheme.surface = '#FFFFF9EE';
  scheme.onSurface = '#FF1E1B13';
  scheme.surfaceVariant = '#FFEAE2D0';
  scheme.onSurfaceVariant = '#FF4B4739';
  scheme.outline = '#FF7C7767';
  scheme.outlineVariant = '#FFCDC6B4';
  scheme.scrim = '#FF000000';
  scheme.inverseSurface = '#FF333027';
  scheme.inverseOnSurface = '#FFF7F0E2';
  scheme.inversePrimary = '#FFDBC66E';
  scheme.primaryFixed = '#FFF8E287';
  scheme.onPrimaryFixed = '#FF221B00';
  scheme.primaryFixedDim = '#FFDBC66E';
  scheme.onPrimaryFixedVariant = '#FF534600';
  scheme.secondaryFixed = '#FFEEE2BC';
  scheme.onSecondaryFixed = '#FF201B04';
  scheme.secondaryFixedDim = '#FFD1C6A1';
  scheme.onSecondaryFixedVariant = '#FF4E472A';
  scheme.tertiaryFixed = '#FFC5ECCE';
  scheme.onTertiaryFixed = '#FF002111';
  scheme.tertiaryFixedDim = '#FFA9D0B3';
  scheme.onTertiaryFixedVariant = '#FF2C4E38';
  scheme.surfaceDim = '#FFE0D9CC';
  scheme.surfaceBright = '#FFFFF9EE';
  scheme.surfaceContainerLowest = '#FFFFFFFF';
  scheme.surfaceContainerLow = '#FFFAF3E5';
  scheme.surfaceContainer = '#FFF4EDDF';
  scheme.surfaceContainerHigh = '#FFEEE8DA';
  scheme.surfaceContainerHighest = '#FFE8E2D4';
  return scheme;
}

function buildDark(): ColorScheme {
  const scheme: ColorScheme = ColorScheme.baselineDark();
  scheme.primary = '#FFDBC66E';
  scheme.onPrimary = '#FF3A3000';
  scheme.primaryContainer = '#FF534600';
  scheme.onPrimaryContainer = '#FFF8E287';
  scheme.secondary = '#FFD1C6A1';
  scheme.onSecondary = '#FF363016';
  scheme.secondaryContainer = '#FF4E472A';
  scheme.onSecondaryContainer = '#FFEEE2BC';
  scheme.tertiary = '#FFA9D0B3';
  scheme.onTertiary = '#FF143723';
  scheme.tertiaryContainer = '#FF2C4E38';
  scheme.onTertiaryContainer = '#FFC5ECCE';
  scheme.error = '#FFFFB4AB';
  scheme.onError = '#FF690005';
  scheme.errorContainer = '#FF93000A';
  scheme.onErrorContainer = '#FFFFDAD6';
  scheme.background = '#FF15130B';
  scheme.onBackground = '#FFE8E2D4';
  scheme.surface = '#FF15130B';
  scheme.onSurface = '#FFE8E2D4';
  scheme.surfaceVariant = '#FF4B4739';
  scheme.onSurfaceVariant = '#FFCDC6B4';
  scheme.outline = '#FF969080';
  scheme.outlineVariant = '#FF4B4739';
  scheme.scrim = '#FF000000';
  scheme.inverseSurface = '#FFE8E2D4';
  scheme.inverseOnSurface = '#FF333027';
  scheme.inversePrimary = '#FF6D5E0F';
  scheme.primaryFixed = '#FFF8E287';
  scheme.onPrimaryFixed = '#FF221B00';
  scheme.primaryFixedDim = '#FFDBC66E';
  scheme.onPrimaryFixedVariant = '#FF534600';
  scheme.secondaryFixed = '#FFEEE2BC';
  scheme.onSecondaryFixed = '#FF201B04';
  scheme.secondaryFixedDim = '#FFD1C6A1';
  scheme.onSecondaryFixedVariant = '#FF4E472A';
  scheme.tertiaryFixed = '#FFC5ECCE';
  scheme.onTertiaryFixed = '#FF002111';
  scheme.tertiaryFixedDim = '#FFA9D0B3';
  scheme.onTertiaryFixedVariant = '#FF2C4E38';
  scheme.surfaceDim = '#FF15130B';
  scheme.surfaceBright = '#FF3C3930';
  scheme.surfaceContainerLowest = '#FF100E07';
  scheme.surfaceContainerLow = '#FF1E1B13';
  scheme.surfaceContainer = '#FF222017';
  scheme.surfaceContainerHigh = '#FF2D2A21';
  scheme.surfaceContainerHighest = '#FF38352B';
  return scheme;
}

/** 上游 `object LemonColorScheme` */
export const LEMON_COLOR_SCHEME: BaseColorScheme = new BaseColorScheme(buildLight(), buildDark());
