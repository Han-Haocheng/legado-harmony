import { BaseColorScheme } from '../BaseColorScheme';
import { ColorScheme } from '../ColorScheme';

/**
 * 预设色板：August。
 * Kotlin 源: ui/theme/colorScheme/AugustColorScheme.kt（47 个 M3 角色 × 日间/夜间）
 *
 * 色值逐个照抄上游 `Color(0xFFxxxxxxxx)`，没有换算、没有改明度；本文件由脚本从 Kotlin 源生成，
 * 手改会在下次同步时被覆盖。
 */
function buildLight(): ColorScheme {
  const scheme: ColorScheme = ColorScheme.baselineLight();
  scheme.primary = '#FF8F4C37';
  scheme.onPrimary = '#FFFFFFFF';
  scheme.primaryContainer = '#FFFFDBD1';
  scheme.onPrimaryContainer = '#FF723522';
  scheme.secondary = '#FF77574D';
  scheme.onSecondary = '#FFFFFFFF';
  scheme.secondaryContainer = '#FFFFDBD1';
  scheme.onSecondaryContainer = '#FF5D4037';
  scheme.tertiary = '#FF6B5D2F';
  scheme.onTertiary = '#FFFFFFFF';
  scheme.tertiaryContainer = '#FFF5E1A7';
  scheme.onTertiaryContainer = '#FF524619';
  scheme.error = '#FFBA1A1A';
  scheme.onError = '#FFFFFFFF';
  scheme.errorContainer = '#FFFFDAD6';
  scheme.onErrorContainer = '#FF93000A';
  scheme.background = '#FFFFF8F6';
  scheme.onBackground = '#FF231917';
  scheme.surface = '#FFFFF8F6';
  scheme.onSurface = '#FF231917';
  scheme.surfaceVariant = '#FFF5DED7';
  scheme.onSurfaceVariant = '#FF53433F';
  scheme.outline = '#FF85736E';
  scheme.outlineVariant = '#FFD8C2BC';
  scheme.scrim = '#FF000000';
  scheme.inverseSurface = '#FF392E2B';
  scheme.inverseOnSurface = '#FFFFEDE8';
  scheme.inversePrimary = '#FFFFB59F';
  scheme.primaryFixed = '#FFFFDBD1';
  scheme.onPrimaryFixed = '#FF3A0B01';
  scheme.primaryFixedDim = '#FFFFB59F';
  scheme.onPrimaryFixedVariant = '#FF723522';
  scheme.secondaryFixed = '#FFFFDBD1';
  scheme.onSecondaryFixed = '#FF2C150E';
  scheme.secondaryFixedDim = '#FFE7BDB2';
  scheme.onSecondaryFixedVariant = '#FF5D4037';
  scheme.tertiaryFixed = '#FFF5E1A7';
  scheme.onTertiaryFixed = '#FF231B00';
  scheme.tertiaryFixedDim = '#FFD8C68D';
  scheme.onTertiaryFixedVariant = '#FF524619';
  scheme.surfaceDim = '#FFE8D6D2';
  scheme.surfaceBright = '#FFFFF8F6';
  scheme.surfaceContainerLowest = '#FFFFFFFF';
  scheme.surfaceContainerLow = '#FFFFF1ED';
  scheme.surfaceContainer = '#FFFCEAE5';
  scheme.surfaceContainerHigh = '#FFF7E4E0';
  scheme.surfaceContainerHighest = '#FFF1DFDA';
  return scheme;
}

function buildDark(): ColorScheme {
  const scheme: ColorScheme = ColorScheme.baselineDark();
  scheme.primary = '#FFFFB59F';
  scheme.onPrimary = '#FF561F0E';
  scheme.primaryContainer = '#FF723522';
  scheme.onPrimaryContainer = '#FFFFDBD1';
  scheme.secondary = '#FFE7BDB2';
  scheme.onSecondary = '#FF442A22';
  scheme.secondaryContainer = '#FF5D4037';
  scheme.onSecondaryContainer = '#FFFFDBD1';
  scheme.tertiary = '#FFD8C68D';
  scheme.onTertiary = '#FF3A2F05';
  scheme.tertiaryContainer = '#FF524619';
  scheme.onTertiaryContainer = '#FFF5E1A7';
  scheme.error = '#FFFFB4AB';
  scheme.onError = '#FF690005';
  scheme.errorContainer = '#FF93000A';
  scheme.onErrorContainer = '#FFFFDAD6';
  scheme.background = '#FF1A110F';
  scheme.onBackground = '#FFF1DFDA';
  scheme.surface = '#FF1A110F';
  scheme.onSurface = '#FFF1DFDA';
  scheme.surfaceVariant = '#FF53433F';
  scheme.onSurfaceVariant = '#FFD8C2BC';
  scheme.outline = '#FFA08C87';
  scheme.outlineVariant = '#FF53433F';
  scheme.scrim = '#FF000000';
  scheme.inverseSurface = '#FFF1DFDA';
  scheme.inverseOnSurface = '#FF392E2B';
  scheme.inversePrimary = '#FF8F4C37';
  scheme.primaryFixed = '#FFFFDBD1';
  scheme.onPrimaryFixed = '#FF3A0B01';
  scheme.primaryFixedDim = '#FFFFB59F';
  scheme.onPrimaryFixedVariant = '#FF723522';
  scheme.secondaryFixed = '#FFFFDBD1';
  scheme.onSecondaryFixed = '#FF2C150E';
  scheme.secondaryFixedDim = '#FFE7BDB2';
  scheme.onSecondaryFixedVariant = '#FF5D4037';
  scheme.tertiaryFixed = '#FFF5E1A7';
  scheme.onTertiaryFixed = '#FF231B00';
  scheme.tertiaryFixedDim = '#FFD8C68D';
  scheme.onTertiaryFixedVariant = '#FF524619';
  scheme.surfaceDim = '#FF1A110F';
  scheme.surfaceBright = '#FF423734';
  scheme.surfaceContainerLowest = '#FF140C0A';
  scheme.surfaceContainerLow = '#FF231917';
  scheme.surfaceContainer = '#FF271D1B';
  scheme.surfaceContainerHigh = '#FF322825';
  scheme.surfaceContainerHighest = '#FF3D322F';
  return scheme;
}

/** 上游 `object AugustColorScheme` */
export const AUGUST_COLOR_SCHEME: BaseColorScheme = new BaseColorScheme(buildLight(), buildDark());
