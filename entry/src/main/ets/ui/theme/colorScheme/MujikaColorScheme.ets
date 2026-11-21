import { BaseColorScheme } from '../BaseColorScheme';
import { ColorScheme } from '../ColorScheme';

/**
 * 预设色板：Mujika。
 * Kotlin 源: ui/theme/colorScheme/MujikaColorScheme.kt（47 个 M3 角色 × 日间/夜间）
 *
 * 色值逐个照抄上游 `Color(0xFFxxxxxxxx)`，没有换算、没有改明度；本文件由脚本从 Kotlin 源生成，
 * 手改会在下次同步时被覆盖。
 */
function buildLight(): ColorScheme {
  const scheme: ColorScheme = ColorScheme.baselineLight();
  scheme.primary = '#FF8E4958';
  scheme.onPrimary = '#FFFFFFFF';
  scheme.primaryContainer = '#FFFFD9DF';
  scheme.onPrimaryContainer = '#FF713341';
  scheme.secondary = '#FF75565C';
  scheme.onSecondary = '#FFFFFFFF';
  scheme.secondaryContainer = '#FFFFD9DF';
  scheme.onSecondaryContainer = '#FF5C3F44';
  scheme.tertiary = '#FF4D5C92';
  scheme.onTertiary = '#FFFFFFFF';
  scheme.tertiaryContainer = '#FFDCE1FF';
  scheme.onTertiaryContainer = '#FF354479';
  scheme.error = '#FFBA1A1A';
  scheme.onError = '#FFFFFFFF';
  scheme.errorContainer = '#FFFFDAD6';
  scheme.onErrorContainer = '#FF93000A';
  scheme.background = '#FFFFF8F7';
  scheme.onBackground = '#FF22191B';
  scheme.surface = '#FFFFF8F7';
  scheme.onSurface = '#FF22191B';
  scheme.surfaceVariant = '#FFF3DDE0';
  scheme.onSurfaceVariant = '#FF524345';
  scheme.outline = '#FF847375';
  scheme.outlineVariant = '#FFD6C2C4';
  scheme.scrim = '#FF000000';
  scheme.inverseSurface = '#FF382E2F';
  scheme.inverseOnSurface = '#FFFEEDEE';
  scheme.inversePrimary = '#FFFFB1C0';
  scheme.primaryFixed = '#FFFFD9DF';
  scheme.onPrimaryFixed = '#FF3A0717';
  scheme.primaryFixedDim = '#FFFFB1C0';
  scheme.onPrimaryFixedVariant = '#FF713341';
  scheme.secondaryFixed = '#FFFFD9DF';
  scheme.onSecondaryFixed = '#FF2B151A';
  scheme.secondaryFixedDim = '#FFE4BDC3';
  scheme.onSecondaryFixedVariant = '#FF5C3F44';
  scheme.tertiaryFixed = '#FFDCE1FF';
  scheme.onTertiaryFixed = '#FF04174B';
  scheme.tertiaryFixedDim = '#FFB6C4FF';
  scheme.onTertiaryFixedVariant = '#FF354479';
  scheme.surfaceDim = '#FFE7D6D8';
  scheme.surfaceBright = '#FFFFF8F7';
  scheme.surfaceContainerLowest = '#FFFFFFFF';
  scheme.surfaceContainerLow = '#FFFFF0F1';
  scheme.surfaceContainer = '#FFFBEAEB';
  scheme.surfaceContainerHigh = '#FFF5E4E6';
  scheme.surfaceContainerHighest = '#FFEFDEE0';
  return scheme;
}

function buildDark(): ColorScheme {
  const scheme: ColorScheme = ColorScheme.baselineDark();
  scheme.primary = '#FFFFB1C0';
  scheme.onPrimary = '#FF551D2B';
  scheme.primaryContainer = '#FF713341';
  scheme.onPrimaryContainer = '#FFFFD9DF';
  scheme.secondary = '#FFE4BDC3';
  scheme.onSecondary = '#FF43292E';
  scheme.secondaryContainer = '#FF5C3F44';
  scheme.onSecondaryContainer = '#FFFFD9DF';
  scheme.tertiary = '#FFB6C4FF';
  scheme.onTertiary = '#FF1D2D61';
  scheme.tertiaryContainer = '#FF354479';
  scheme.onTertiaryContainer = '#FFDCE1FF';
  scheme.error = '#FFFFB4AB';
  scheme.onError = '#FF690005';
  scheme.errorContainer = '#FF93000A';
  scheme.onErrorContainer = '#FFFFDAD6';
  scheme.background = '#FF191113';
  scheme.onBackground = '#FFEFDEE0';
  scheme.surface = '#FF191113';
  scheme.onSurface = '#FFEFDEE0';
  scheme.surfaceVariant = '#FF524345';
  scheme.onSurfaceVariant = '#FFD6C2C4';
  scheme.outline = '#FF9F8C8F';
  scheme.outlineVariant = '#FF524345';
  scheme.scrim = '#FF000000';
  scheme.inverseSurface = '#FFEFDEE0';
  scheme.inverseOnSurface = '#FF382E2F';
  scheme.inversePrimary = '#FF8E4958';
  scheme.primaryFixed = '#FFFFD9DF';
  scheme.onPrimaryFixed = '#FF3A0717';
  scheme.primaryFixedDim = '#FFFFB1C0';
  scheme.onPrimaryFixedVariant = '#FF713341';
  scheme.secondaryFixed = '#FFFFD9DF';
  scheme.onSecondaryFixed = '#FF2B151A';
  scheme.secondaryFixedDim = '#FFE4BDC3';
  scheme.onSecondaryFixedVariant = '#FF5C3F44';
  scheme.tertiaryFixed = '#FFDCE1FF';
  scheme.onTertiaryFixed = '#FF04174B';
  scheme.tertiaryFixedDim = '#FFB6C4FF';
  scheme.onTertiaryFixedVariant = '#FF354479';
  scheme.surfaceDim = '#FF191113';
  scheme.surfaceBright = '#FF413738';
  scheme.surfaceContainerLowest = '#FF140C0D';
  scheme.surfaceContainerLow = '#FF22191B';
  scheme.surfaceContainer = '#FF261D1F';
  scheme.surfaceContainerHigh = '#FF312829';
  scheme.surfaceContainerHighest = '#FF3C3234';
  return scheme;
}

/** 上游 `object MujikaColorScheme` */
export const MUJIKA_COLOR_SCHEME: BaseColorScheme = new BaseColorScheme(buildLight(), buildDark());
