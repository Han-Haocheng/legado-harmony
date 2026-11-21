import { BaseColorScheme } from '../BaseColorScheme';
import { ColorScheme } from '../ColorScheme';

/**
 * 预设色板：Yuuka。
 * Kotlin 源: ui/theme/colorScheme/YuukaColorScheme.kt（47 个 M3 角色 × 日间/夜间）
 *
 * 色值逐个照抄上游 `Color(0xFFxxxxxxxx)`，没有换算、没有改明度；本文件由脚本从 Kotlin 源生成，
 * 手改会在下次同步时被覆盖。
 */
function buildLight(): ColorScheme {
  const scheme: ColorScheme = ColorScheme.baselineLight();
  scheme.primary = '#FF565992';
  scheme.onPrimary = '#FFFFFFFF';
  scheme.primaryContainer = '#FFE0E0FF';
  scheme.onPrimaryContainer = '#FF3E4278';
  scheme.secondary = '#FF5C5D72';
  scheme.onSecondary = '#FFFFFFFF';
  scheme.secondaryContainer = '#FFE1E0F9';
  scheme.onSecondaryContainer = '#FF444559';
  scheme.tertiary = '#FF78536B';
  scheme.onTertiary = '#FFFFFFFF';
  scheme.tertiaryContainer = '#FFFFD8EE';
  scheme.onTertiaryContainer = '#FF5E3C52';
  scheme.error = '#FFBA1A1A';
  scheme.onError = '#FFFFFFFF';
  scheme.errorContainer = '#FFFFDAD6';
  scheme.onErrorContainer = '#FF93000A';
  scheme.background = '#FFFBF8FF';
  scheme.onBackground = '#FF1B1B21';
  scheme.surface = '#FFFBF8FF';
  scheme.onSurface = '#FF1B1B21';
  scheme.surfaceVariant = '#FFE4E1EC';
  scheme.onSurfaceVariant = '#FF46464F';
  scheme.outline = '#FF777680';
  scheme.outlineVariant = '#FFC7C5D0';
  scheme.scrim = '#FF000000';
  scheme.inverseSurface = '#FF303036';
  scheme.inverseOnSurface = '#FFF2EFF7';
  scheme.inversePrimary = '#FFBFC2FF';
  scheme.primaryFixed = '#FFE0E0FF';
  scheme.onPrimaryFixed = '#FF11144B';
  scheme.primaryFixedDim = '#FFBFC2FF';
  scheme.onPrimaryFixedVariant = '#FF3E4278';
  scheme.secondaryFixed = '#FFE1E0F9';
  scheme.onSecondaryFixed = '#FF191A2C';
  scheme.secondaryFixedDim = '#FFC5C4DD';
  scheme.onSecondaryFixedVariant = '#FF444559';
  scheme.tertiaryFixed = '#FFFFD8EE';
  scheme.onTertiaryFixed = '#FF2E1126';
  scheme.tertiaryFixedDim = '#FFE8B9D5';
  scheme.onTertiaryFixedVariant = '#FF5E3C52';
  scheme.surfaceDim = '#FFDBD9E0';
  scheme.surfaceBright = '#FFFBF8FF';
  scheme.surfaceContainerLowest = '#FFFFFFFF';
  scheme.surfaceContainerLow = '#FFF5F2FA';
  scheme.surfaceContainer = '#FFF0ECF4';
  scheme.surfaceContainerHigh = '#FFEAE7EF';
  scheme.surfaceContainerHighest = '#FFE4E1E9';
  return scheme;
}

function buildDark(): ColorScheme {
  const scheme: ColorScheme = ColorScheme.baselineDark();
  scheme.primary = '#FFBFC2FF';
  scheme.onPrimary = '#FF272B60';
  scheme.primaryContainer = '#FF3E4278';
  scheme.onPrimaryContainer = '#FFE0E0FF';
  scheme.secondary = '#FFC5C4DD';
  scheme.onSecondary = '#FF2E2F42';
  scheme.secondaryContainer = '#FF444559';
  scheme.onSecondaryContainer = '#FFE1E0F9';
  scheme.tertiary = '#FFE8B9D5';
  scheme.onTertiary = '#FF46263B';
  scheme.tertiaryContainer = '#FF5E3C52';
  scheme.onTertiaryContainer = '#FFFFD8EE';
  scheme.error = '#FFFFB4AB';
  scheme.onError = '#FF690005';
  scheme.errorContainer = '#FF93000A';
  scheme.onErrorContainer = '#FFFFDAD6';
  scheme.background = '#FF131318';
  scheme.onBackground = '#FFE4E1E9';
  scheme.surface = '#FF131318';
  scheme.onSurface = '#FFE4E1E9';
  scheme.surfaceVariant = '#FF46464F';
  scheme.onSurfaceVariant = '#FFC7C5D0';
  scheme.outline = '#FF918F9A';
  scheme.outlineVariant = '#FF46464F';
  scheme.scrim = '#FF000000';
  scheme.inverseSurface = '#FFE4E1E9';
  scheme.inverseOnSurface = '#FF303036';
  scheme.inversePrimary = '#FF565992';
  scheme.primaryFixed = '#FFE0E0FF';
  scheme.onPrimaryFixed = '#FF11144B';
  scheme.primaryFixedDim = '#FFBFC2FF';
  scheme.onPrimaryFixedVariant = '#FF3E4278';
  scheme.secondaryFixed = '#FFE1E0F9';
  scheme.onSecondaryFixed = '#FF191A2C';
  scheme.secondaryFixedDim = '#FFC5C4DD';
  scheme.onSecondaryFixedVariant = '#FF444559';
  scheme.tertiaryFixed = '#FFFFD8EE';
  scheme.onTertiaryFixed = '#FF2E1126';
  scheme.tertiaryFixedDim = '#FFE8B9D5';
  scheme.onTertiaryFixedVariant = '#FF5E3C52';
  scheme.surfaceDim = '#FF131318';
  scheme.surfaceBright = '#FF39393F';
  scheme.surfaceContainerLowest = '#FF0E0E13';
  scheme.surfaceContainerLow = '#FF1B1B21';
  scheme.surfaceContainer = '#FF1F1F25';
  scheme.surfaceContainerHigh = '#FF2A292F';
  scheme.surfaceContainerHighest = '#FF34343A';
  return scheme;
}

/** 上游 `object YuukaColorScheme` */
export const YUUKA_COLOR_SCHEME: BaseColorScheme = new BaseColorScheme(buildLight(), buildDark());
