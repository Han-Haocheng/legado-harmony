// app_theme.dart —— appTheme/themeMode 信封 → Flutter M3 ThemeData 映射（#527 批③ P3）。
//
// 语义真源（本批实证）：
//   - appTheme（theme 实体，信封键 'app_theme'，PreferKey.ets:13）= 上游 AppThemeMode
//     枚举序号字符串（上游 ui/theme/AppThemeMode.kt:3-18：Dynamic/GR/Lemon/WH/Elink/
//     Sora/August/Carlotta/Koharu/Yuuka/Phoebe/Mujika/Custom/Transparent）；
//     序号→色板名映射见 kAppThemeIndex。注意：本仓 ReadBookConfig.ets:898 的
//     "appTheme=='4' 即墨水屏"是阅读模式兼容语义（isEInkModeCompat），不是主题面语义。
//   - themeMode（appShell 实体，信封键 'themeMode'，PreferKey.ets:14）= '1' 强制亮 /
//     '2' 强制暗 / 其它跟随系统（AppUiConfiguration.ets:21-26 同语义）。
//   - 色板数据：theme/color_presets.dart（与 ArkTS ColorSchemeData.ets 逐值镜像）。
//
// Flutter ColorScheme 映射差异（PR 正文登记）：
//   - 跳过已废弃三参 background/onBackground/surfaceVariant（SDK color_scheme.dart
//     :208-222，deprecated after v3.18）；
//   - 上游 inverseOnSurface 在 Flutter 侧名为 onInverseSurface；
//   - surfaceTint 不在 47 角色中，按上游 MD3 默认取 primary。

import 'package:flutter/material.dart';

import 'color_presets.dart';

/// 上游 AppThemeMode 枚举序号 → 色板名（顺序 = AppThemeMode.kt:3-18 声明顺序）。
const List<String> kAppThemeIndex = <String>[
  'Dynamic', 'GR', 'Lemon', 'WH', 'Elink', 'Sora', 'August', 'Carlotta',
  'Koharu', 'Yuuka', 'Phoebe', 'Mujika', 'Custom', 'Transparent',
];

/// Dynamic（动态取色）与 Custom（自定义）无静态色板，映射回退默认种子主题。
const Set<String> _kNoStaticPalette = <String>{'Dynamic', 'Custom'};

/// appTheme 序号字符串 → 色板名；越界/非数字返回 null。
String? appThemeNameOf(String appTheme) {
  final int? index = int.tryParse(appTheme);
  if (index == null || index < 0 || index >= kAppThemeIndex.length) {
    return null;
  }
  return kAppThemeIndex[index];
}

/// themeMode 信封值 → Flutter ThemeMode（'1' 亮 / '2' 暗 / 其它跟随系统）。
ThemeMode themeModeOf(String raw) {
  if (raw == '1') {
    return ThemeMode.light;
  }
  if (raw == '2') {
    return ThemeMode.dark;
  }
  return ThemeMode.system;
}

/// 映射结果：明/暗两套 ColorScheme + 命中的预设名。
class MappedTheme {
  const MappedTheme({
    required this.light,
    required this.dark,
    required this.presetName,
  });

  final ColorScheme light;
  final ColorScheme dark;
  final String presetName;
}

/// appTheme 序号字符串 → 明暗两套 M3 ColorScheme；Dynamic/Custom/非法值返回 null。
MappedTheme? mappedThemeOfIndex(String appTheme) {
  final String? name = appThemeNameOf(appTheme);
  if (name == null || _kNoStaticPalette.contains(name)) {
    return null;
  }
  final ({List<Color> light, List<Color> dark})? colors = presetColorsByName(name);
  if (colors == null) {
    return null;
  }
  return MappedTheme(
    light: colorSchemeOfRoles(colors.light, Brightness.light),
    dark: colorSchemeOfRoles(colors.dark, Brightness.dark),
    presetName: name,
  );
}

/// Dynamic/Custom/非法 appTheme 的回退主题（延续 B1 main.dart 的种子色）。
ThemeData fallbackThemeData(Brightness brightness) {
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorSchemeSeed: const Color(0xFF4D6BFE),
  );
}

/// 47 角色数组 → M3 ColorScheme（跳过废弃三参；inverseOnSurface→onInverseSurface）。
ColorScheme colorSchemeOfRoles(List<Color> roles, Brightness brightness) {
  final Map<String, Color> byName = <String, Color>{
    for (int i = 0; i < kColorSchemeRoleOrder.length && i < roles.length; i++)
      kColorSchemeRoleOrder[i]: roles[i],
  };
  Color c(String role) {
    final Color? value = byName[role];
    if (value == null) {
      throw ArgumentError('色板缺角色：$role（角色序见 kColorSchemeRoleOrder）');
    }
    return value;
  }
  return ColorScheme(
    brightness: brightness,
    primary: c('primary'),
    onPrimary: c('onPrimary'),
    primaryContainer: c('primaryContainer'),
    onPrimaryContainer: c('onPrimaryContainer'),
    secondary: c('secondary'),
    onSecondary: c('onSecondary'),
    secondaryContainer: c('secondaryContainer'),
    onSecondaryContainer: c('onSecondaryContainer'),
    tertiary: c('tertiary'),
    onTertiary: c('onTertiary'),
    tertiaryContainer: c('tertiaryContainer'),
    onTertiaryContainer: c('onTertiaryContainer'),
    error: c('error'),
    onError: c('onError'),
    errorContainer: c('errorContainer'),
    onErrorContainer: c('onErrorContainer'),
    surface: c('surface'),
    onSurface: c('onSurface'),
    onSurfaceVariant: c('onSurfaceVariant'),
    outline: c('outline'),
    outlineVariant: c('outlineVariant'),
    scrim: c('scrim'),
    inverseSurface: c('inverseSurface'),
    onInverseSurface: c('inverseOnSurface'),
    inversePrimary: c('inversePrimary'),
    surfaceTint: c('primary'),
    surfaceDim: c('surfaceDim'),
    surfaceBright: c('surfaceBright'),
    surfaceContainerLowest: c('surfaceContainerLowest'),
    surfaceContainerLow: c('surfaceContainerLow'),
    surfaceContainer: c('surfaceContainer'),
    surfaceContainerHigh: c('surfaceContainerHigh'),
    surfaceContainerHighest: c('surfaceContainerHighest'),
    primaryFixed: c('primaryFixed'),
    onPrimaryFixed: c('onPrimaryFixed'),
    primaryFixedDim: c('primaryFixedDim'),
    onPrimaryFixedVariant: c('onPrimaryFixedVariant'),
    secondaryFixed: c('secondaryFixed'),
    onSecondaryFixed: c('onSecondaryFixed'),
    secondaryFixedDim: c('secondaryFixedDim'),
    onSecondaryFixedVariant: c('onSecondaryFixedVariant'),
    tertiaryFixed: c('tertiaryFixed'),
    onTertiaryFixed: c('onTertiaryFixed'),
    tertiaryFixedDim: c('tertiaryFixedDim'),
    onTertiaryFixedVariant: c('onTertiaryFixedVariant'),
  );
}
