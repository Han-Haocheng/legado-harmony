import { BaseColorScheme } from '../BaseColorScheme';
import { ColorScheme } from '../ColorScheme';

/**
 * 预设色板：GR。
 * Kotlin 源: ui/theme/colorScheme/GRColorScheme.kt（47 个 M3 角色 × 日间/夜间）
 *
 * 色值逐个照抄上游 `Color(0xFFxxxxxxxx)`，没有换算、没有改明度；本文件由脚本从 Kotlin 源生成，
 * 手改会在下次同步时被覆盖。
 */
function buildLight(): ColorScheme {
  const scheme: ColorScheme = ColorScheme.baselineLight();
  scheme.primary = '#FF4C662B';
  scheme.onPrimary = '#FFFFFFFF';
  scheme.primaryContainer = '#FFCDEDA3';
  scheme.onPrimaryContainer = '#FF354E16';
  scheme.secondary = '#FF586249';
  scheme.onSecondary = '#FFFFFFFF';
  scheme.secondaryContainer = '#FFDCE7C8';
  scheme.onSecondaryContainer = '#FF404A33';
  scheme.tertiary = '#FF386663';
  scheme.onTertiary = '#FFFFFFFF';
  scheme.tertiaryContainer = '#FFBCECE7';
  scheme.onTertiaryContainer = '#FF1F4E4B';
  scheme.error = '#FFBA1A1A';
  scheme.onError = '#FFFFFFFF';
  scheme.errorContainer = '#FFFFDAD6';
  scheme.onErrorContainer = '#FF93000A';
  scheme.background = '#FFF9FAEF';
  scheme.onBackground = '#FF1A1C16';
  scheme.surface = '#FFF9FAEF';
  scheme.onSurface = '#FF1A1C16';
  scheme.surfaceVariant = '#FFE1E4D5';
  scheme.onSurfaceVariant = '#FF44483D';
  scheme.outline = '#FF75796C';
  scheme.outlineVariant = '#FFC5C8BA';
  scheme.scrim = '#FF000000';
  scheme.inverseSurface = '#FF2F312A';
  scheme.inverseOnSurface = '#FFF1F2E6';
  scheme.inversePrimary = '#FFB1D18A';
  scheme.primaryFixed = '#FFCDEDA3';
  scheme.onPrimaryFixed = '#FF102000';
  scheme.primaryFixedDim = '#FFB1D18A';
  scheme.onPrimaryFixedVariant = '#FF354E16';
  scheme.secondaryFixed = '#FFDCE7C8';
  scheme.onSecondaryFixed = '#FF181E0B';
  scheme.secondaryFixedDim = '#FFBFCBAD';
  scheme.onSecondaryFixedVariant = '#FF404A33';
  scheme.tertiaryFixed = '#FFBCECE7';
  scheme.onTertiaryFixed = '#FF00201E';
  scheme.tertiaryFixedDim = '#FFA0D0CB';
  scheme.onTertiaryFixedVariant = '#FF1F4E4B';
  scheme.surfaceDim = '#FFDADBD0';
  scheme.surfaceBright = '#FFF9FAEF';
  scheme.surfaceContainerLowest = '#FFFFFFFF';
  scheme.surfaceContainerLow = '#FFF3F4E9';
  scheme.surfaceContainer = '#FFEEEFE3';
  scheme.surfaceContainerHigh = '#FFE8E9DE';
  scheme.surfaceContainerHighest = '#FFE2E3D8';
  return scheme;
}

function buildDark(): ColorScheme {
  const scheme: ColorScheme = ColorScheme.baselineDark();
  scheme.primary = '#FFB1D18A';
  scheme.onPrimary = '#FF1F3701';
  scheme.primaryContainer = '#FF354E16';
  scheme.onPrimaryContainer = '#FFCDEDA3';
  scheme.secondary = '#FFBFCBAD';
  scheme.onSecondary = '#FF2A331E';
  scheme.secondaryContainer = '#FF404A33';
  scheme.onSecondaryContainer = '#FFDCE7C8';
  scheme.tertiary = '#FFA0D0CB';
  scheme.onTertiary = '#FF003735';
  scheme.tertiaryContainer = '#FF1F4E4B';
  scheme.onTertiaryContainer = '#FFBCECE7';
  scheme.error = '#FFFFB4AB';
  scheme.onError = '#FF690005';
  scheme.errorContainer = '#FF93000A';
  scheme.onErrorContainer = '#FFFFDAD6';
  scheme.background = '#FF12140E';
  scheme.onBackground = '#FFE2E3D8';
  scheme.surface = '#FF12140E';
  scheme.onSurface = '#FFE2E3D8';
  scheme.surfaceVariant = '#FF44483D';
  scheme.onSurfaceVariant = '#FFC5C8BA';
  scheme.outline = '#FF8F9285';
  scheme.outlineVariant = '#FF44483D';
  scheme.scrim = '#FF000000';
  scheme.inverseSurface = '#FFE2E3D8';
  scheme.inverseOnSurface = '#FF2F312A';
  scheme.inversePrimary = '#FF4C662B';
  scheme.primaryFixed = '#FFCDEDA3';
  scheme.onPrimaryFixed = '#FF102000';
  scheme.primaryFixedDim = '#FFB1D18A';
  scheme.onPrimaryFixedVariant = '#FF354E16';
  scheme.secondaryFixed = '#FFDCE7C8';
  scheme.onSecondaryFixed = '#FF181E0B';
  scheme.secondaryFixedDim = '#FFBFCBAD';
  scheme.onSecondaryFixedVariant = '#FF404A33';
  scheme.tertiaryFixed = '#FFBCECE7';
  scheme.onTertiaryFixed = '#FF00201E';
  scheme.tertiaryFixedDim = '#FFA0D0CB';
  scheme.onTertiaryFixedVariant = '#FF1F4E4B';
  scheme.surfaceDim = '#FF12140E';
  scheme.surfaceBright = '#FF383A32';
  scheme.surfaceContainerLowest = '#FF0C0F09';
  scheme.surfaceContainerLow = '#FF1A1C16';
  scheme.surfaceContainer = '#FF1E201A';
  scheme.surfaceContainerHigh = '#FF282B24';
  scheme.surfaceContainerHighest = '#FF33362E';
  return scheme;
}

/** 上游 `object GRColorScheme` */
export const GR_COLOR_SCHEME: BaseColorScheme = new BaseColorScheme(buildLight(), buildDark());
