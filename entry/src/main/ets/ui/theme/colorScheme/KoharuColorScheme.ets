import { BaseColorScheme } from '../BaseColorScheme';
import { ColorScheme } from '../ColorScheme';

/**
 * 预设色板：Koharu。
 * Kotlin 源: ui/theme/colorScheme/KoharuColorScheme.kt（47 个 M3 角色 × 日间/夜间）
 *
 * 色值逐个照抄上游 `Color(0xFFxxxxxxxx)`，没有换算、没有改明度；本文件由脚本从 Kotlin 源生成，
 * 手改会在下次同步时被覆盖。
 */
function buildLight(): ColorScheme {
  const scheme: ColorScheme = ColorScheme.baselineLight();
  scheme.primary = '#FF8F4A4D';
  scheme.onPrimary = '#FFFFFFFF';
  scheme.primaryContainer = '#FFFFDADA';
  scheme.onPrimaryContainer = '#FF3B080E';
  scheme.secondary = '#FF765657';
  scheme.onSecondary = '#FFFFFFFF';
  scheme.secondaryContainer = '#FFFFDADA';
  scheme.onSecondaryContainer = '#FF2C1516';
  scheme.tertiary = '#FF755A2F';
  scheme.onTertiary = '#FFFFFFFF';
  scheme.tertiaryContainer = '#FFFFDDB0';
  scheme.onTertiaryContainer = '#FF291800';
  scheme.error = '#FFBA1A1A';
  scheme.onError = '#FFFFFFFF';
  scheme.errorContainer = '#FFFFDAD6';
  scheme.onErrorContainer = '#FF93000A';
  scheme.background = '#FFFFF8F7';
  scheme.onBackground = '#FF221919';
  scheme.surface = '#FFFFF8F7';
  scheme.onSurface = '#FF221919';
  scheme.surfaceVariant = '#FFF4DDDD';
  scheme.onSurfaceVariant = '#FF524343';
  scheme.outline = '#FF857373';
  scheme.outlineVariant = '#FFD7C1C1';
  scheme.scrim = '#FF000000';
  scheme.inverseSurface = '#FF382E2E';
  scheme.inverseOnSurface = '#FFFFEDEC';
  scheme.inversePrimary = '#FFFFB3B4';
  scheme.primaryFixed = '#FFFFDADA';
  scheme.onPrimaryFixed = '#FF3B080E';
  scheme.primaryFixedDim = '#FFFFB3B4';
  scheme.onPrimaryFixedVariant = '#FF733337';
  scheme.secondaryFixed = '#FFFFDADA';
  scheme.onSecondaryFixed = '#FF2C1516';
  scheme.secondaryFixedDim = '#FFE6BDBD';
  scheme.onSecondaryFixedVariant = '#FF5D3F40';
  scheme.tertiaryFixed = '#FFFFDDB0';
  scheme.onTertiaryFixed = '#FF291800';
  scheme.tertiaryFixedDim = '#FFE6C18D';
  scheme.onTertiaryFixedVariant = '#FF5B421A';
  scheme.surfaceDim = '#FFE8D6D6';
  scheme.surfaceBright = '#FFFFF8F7';
  scheme.surfaceContainerLowest = '#FFFFFFFF';
  scheme.surfaceContainerLow = '#FFFFF0F0';
  scheme.surfaceContainer = '#FFFCEAE9';
  scheme.surfaceContainerHigh = '#FFF6E4E4';
  scheme.surfaceContainerHighest = '#FFF0DEDE';
  return scheme;
}

function buildDark(): ColorScheme {
  const scheme: ColorScheme = ColorScheme.baselineDark();
  scheme.primary = '#FFFFB3B4';
  scheme.onPrimary = '#FF561D22';
  scheme.primaryContainer = '#FF733337';
  scheme.onPrimaryContainer = '#FFFFDADA';
  scheme.secondary = '#FFE6BDBD';
  scheme.onSecondary = '#FF44292A';
  scheme.secondaryContainer = '#FF5D3F40';
  scheme.onSecondaryContainer = '#FFFFDADA';
  scheme.tertiary = '#FFE6C18D';
  scheme.onTertiary = '#FF422C05';
  scheme.tertiaryContainer = '#FF5B421A';
  scheme.onTertiaryContainer = '#FFFFDDB0';
  scheme.error = '#FFFFB4AB';
  scheme.onError = '#FF690005';
  scheme.errorContainer = '#FF93000A';
  scheme.onErrorContainer = '#FFFFDAD6';
  scheme.background = '#FF1A1111';
  scheme.onBackground = '#FFF0DEDE';
  scheme.surface = '#FF1A1111';
  scheme.onSurface = '#FFF0DEDE';
  scheme.surfaceVariant = '#FF524343';
  scheme.onSurfaceVariant = '#FFD7C1C1';
  scheme.outline = '#FF9F8C8C';
  scheme.outlineVariant = '#FF524343';
  scheme.scrim = '#FF000000';
  scheme.inverseSurface = '#FFF0DEDE';
  scheme.inverseOnSurface = '#FF382E2E';
  scheme.inversePrimary = '#FF8F4A4D';
  scheme.primaryFixed = '#FFFFDADA';
  scheme.onPrimaryFixed = '#FF3B080E';
  scheme.primaryFixedDim = '#FFFFB3B4';
  scheme.onPrimaryFixedVariant = '#FF733337';
  scheme.secondaryFixed = '#FFFFDADA';
  scheme.onSecondaryFixed = '#FF2C1516';
  scheme.secondaryFixedDim = '#FFE6BDBD';
  scheme.onSecondaryFixedVariant = '#FF5D3F40';
  scheme.tertiaryFixed = '#FFFFDDB0';
  scheme.onTertiaryFixed = '#FF291800';
  scheme.tertiaryFixedDim = '#FFE6C18D';
  scheme.onTertiaryFixedVariant = '#FF5B421A';
  scheme.surfaceDim = '#FF1A1111';
  scheme.surfaceBright = '#FF413737';
  scheme.surfaceContainerLowest = '#FF140C0C';
  scheme.surfaceContainerLow = '#FF221919';
  scheme.surfaceContainer = '#FF271D1D';
  scheme.surfaceContainerHigh = '#FF322828';
  scheme.surfaceContainerHighest = '#FF3D3232';
  return scheme;
}

/** 上游 `object KoharuColorScheme` */
export const KOHARU_COLOR_SCHEME: BaseColorScheme = new BaseColorScheme(buildLight(), buildDark());
