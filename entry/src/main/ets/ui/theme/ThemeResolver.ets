/**
 * 主题设置的取值表（纯常量，无解析逻辑）。
 *
 * Kotlin 源: ui/theme/ThemeResolver.kt（object + materialPaletteStyles 映射 + 一组 resolve* 函数）。
 * 本端只保留**取值**：PaletteStyle / ComposeEngine / ThemeColorSpec / ColorSchemeMode 的常量。
 * 六个 resolve*（resolveThemeMode / resolveColorSchemeMode / resolveComposeEngine / resolvePaletteStyle /
 * resolveColorSpecFromMaterialVersion / resolveContrastLevel）与 materialPaletteStyles 映射于 2026-12-04
 * 按用户裁决删除：全仓 0 个调用点（grep 'ThemeResolver.<方法>(' → 0，本文件外无引用），属死码；
 * 且 ui/** 属控制层（逻辑一致面），不在 1:1 面，删除不触 1:1 判据。日后要接 paletteStyle /
 * composeEngine 设置项时再按 Kotlin 源重搬，不留「以后可能用」的空壳。
 * 「是否深色」的唯一消费点已就地落在 ui/common/theme/SettingsTheme.isDark()（见该处 C 类替身说明）。
 * 同一批还删了 ui/theme/AppThemeMode.ets（45 行，14 种主题模式的存盘值表）：它唯一引它的是被删的
 * resolveThemeMode，全仓 0 引用 → 属死码。主题预设（ThemeEngine）落地时再按上游 AppThemeMode.kt 重搬。
 */

/** 配色模式（上游 ColorSchemeMode）：本端只需要区分「浅色 / 深色 / 跟随系统」 */
export class ColorSchemeMode {
  static readonly LIGHT: string = 'light';
  static readonly DARK: string = 'dark';
  static readonly SYSTEM: string = 'system';
}

/** 上游 PaletteStyle 的存盘键（值表照抄 ThemeResolver.materialPaletteStyles） */
export class PaletteStyle {
  static readonly TONAL_SPOT: string = 'tonalSpot';
  static readonly NEUTRAL: string = 'neutral';
  static readonly VIBRANT: string = 'vibrant';
  static readonly EXPRESSIVE: string = 'expressive';
  static readonly RAINBOW: string = 'rainbow';
  static readonly FRUIT_SALAD: string = 'fruitSalad';
  static readonly MONOCHROME: string = 'monochrome';
  static readonly FIDELITY: string = 'fidelity';
  static readonly CONTENT: string = 'content';
}

/** 上游 ComposeEngine（三引擎） */
export class ComposeEngine {
  static readonly MATERIAL: string = 'material';
  static readonly MIUIX: string = 'miuix';
  static readonly MOCHI: string = 'mochi';
}

/** 上游 ThemeColorSpec（颜色规格：2021 基线 / 2025 Expressive） */
export class ThemeColorSpec {
  static readonly SPEC_2021: string = 'spec2021';
  static readonly SPEC_2025: string = 'spec2025';
}
