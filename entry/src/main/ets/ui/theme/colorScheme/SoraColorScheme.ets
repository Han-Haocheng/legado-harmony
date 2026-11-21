import { BaseColorScheme } from '../BaseColorScheme';
import { ColorScheme } from '../ColorScheme';

/**
 * 预设色板：Sora。
 * Kotlin 源: ui/theme/colorScheme/SoraColorScheme.kt（47 个 M3 角色 × 日间/夜间）
 *
 * 色值逐个照抄上游 `Color(0xFFxxxxxxxx)`，没有换算、没有改明度；本文件由脚本从 Kotlin 源生成，
 * 手改会在下次同步时被覆盖。
 */
function buildLight(): ColorScheme {
  const scheme: ColorScheme = ColorScheme.baselineLight();
  scheme.primary = '#FF3B608F';
  scheme.onPrimary = '#FFFFFFFF';
  scheme.primaryContainer = '#FFD4E3FF';
  scheme.onPrimaryContainer = '#FF214876';
  scheme.secondary = '#FF545F71';
  scheme.onSecondary = '#FFFFFFFF';
  scheme.secondaryContainer = '#FFD8E3F8';
  scheme.onSecondaryContainer = '#FF3D4758';
  scheme.tertiary = '#FF6D5677';
  scheme.onTertiary = '#FFFFFFFF';
  scheme.tertiaryContainer = '#FFF6D9FF';
  scheme.onTertiaryContainer = '#FF543F5E';
  scheme.error = '#FFBA1A1A';
  scheme.onError = '#FFFFFFFF';
  scheme.errorContainer = '#FFFFDAD6';
  scheme.onErrorContainer = '#FF93000A';
  scheme.background = '#FFF8F9FF';
  scheme.onBackground = '#FF191C20';
  scheme.surface = '#FFF8F9FF';
  scheme.onSurface = '#FF191C20';
  scheme.surfaceVariant = '#FFDFE2EB';
  scheme.onSurfaceVariant = '#FF43474E';
  scheme.outline = '#FF73777F';
  scheme.outlineVariant = '#FFC3C6CF';
  scheme.scrim = '#FF000000';
  scheme.inverseSurface = '#FF2E3035';
  scheme.inverseOnSurface = '#FFF0F0F7';
  scheme.inversePrimary = '#FFA5C9FE';
  scheme.primaryFixed = '#FFD4E3FF';
  scheme.onPrimaryFixed = '#FF001C38';
  scheme.primaryFixedDim = '#FFA5C9FE';
  scheme.onPrimaryFixedVariant = '#FF214876';
  scheme.secondaryFixed = '#FFD8E3F8';
  scheme.onSecondaryFixed = '#FF111C2B';
  scheme.secondaryFixedDim = '#FFBCC7DC';
  scheme.onSecondaryFixedVariant = '#FF3D4758';
  scheme.tertiaryFixed = '#FFF6D9FF';
  scheme.onTertiaryFixed = '#FF271731';
  scheme.tertiaryFixedDim = '#FFD9BDE3';
  scheme.onTertiaryFixedVariant = '#FF543F5E';
  scheme.surfaceDim = '#FFD9DAE0';
  scheme.surfaceBright = '#FFF8F9FF';
  scheme.surfaceContainerLowest = '#FFFFFFFF';
  scheme.surfaceContainerLow = '#FFF2F3FA';
  scheme.surfaceContainer = '#FFEDEDF4';
  scheme.surfaceContainerHigh = '#FFE7E8EE';
  scheme.surfaceContainerHighest = '#FFE1E2E9';
  return scheme;
}

function buildDark(): ColorScheme {
  const scheme: ColorScheme = ColorScheme.baselineDark();
  scheme.primary = '#FFA5C9FE';
  scheme.onPrimary = '#FF00315D';
  scheme.primaryContainer = '#FF214876';
  scheme.onPrimaryContainer = '#FFD4E3FF';
  scheme.secondary = '#FFBCC7DC';
  scheme.onSecondary = '#FF263141';
  scheme.secondaryContainer = '#FF3D4758';
  scheme.onSecondaryContainer = '#FFD8E3F8';
  scheme.tertiary = '#FFD9BDE3';
  scheme.onTertiary = '#FF3D2946';
  scheme.tertiaryContainer = '#FF543F5E';
  scheme.onTertiaryContainer = '#FFF6D9FF';
  scheme.error = '#FFFFB4AB';
  scheme.onError = '#FF690005';
  scheme.errorContainer = '#FF93000A';
  scheme.onErrorContainer = '#FFFFDAD6';
  scheme.background = '#FF111318';
  scheme.onBackground = '#FFE1E2E9';
  scheme.surface = '#FF111318';
  scheme.onSurface = '#FFE1E2E9';
  scheme.surfaceVariant = '#FF43474E';
  scheme.onSurfaceVariant = '#FFC3C6CF';
  scheme.outline = '#FF8D9199';
  scheme.outlineVariant = '#FF43474E';
  scheme.scrim = '#FF000000';
  scheme.inverseSurface = '#FFE1E2E9';
  scheme.inverseOnSurface = '#FF2E3035';
  scheme.inversePrimary = '#FF3B608F';
  scheme.primaryFixed = '#FFD4E3FF';
  scheme.onPrimaryFixed = '#FF001C38';
  scheme.primaryFixedDim = '#FFA5C9FE';
  scheme.onPrimaryFixedVariant = '#FF214876';
  scheme.secondaryFixed = '#FFD8E3F8';
  scheme.onSecondaryFixed = '#FF111C2B';
  scheme.secondaryFixedDim = '#FFBCC7DC';
  scheme.onSecondaryFixedVariant = '#FF3D4758';
  scheme.tertiaryFixed = '#FFF6D9FF';
  scheme.onTertiaryFixed = '#FF271731';
  scheme.tertiaryFixedDim = '#FFD9BDE3';
  scheme.onTertiaryFixedVariant = '#FF543F5E';
  scheme.surfaceDim = '#FF111318';
  scheme.surfaceBright = '#FF37393E';
  scheme.surfaceContainerLowest = '#FF0C0E13';
  scheme.surfaceContainerLow = '#FF191C20';
  scheme.surfaceContainer = '#FF1D2024';
  scheme.surfaceContainerHigh = '#FF282A2F';
  scheme.surfaceContainerHighest = '#FF32353A';
  return scheme;
}

/** 上游 `object SoraColorScheme` */
export const SORA_COLOR_SCHEME: BaseColorScheme = new BaseColorScheme(buildLight(), buildDark());
