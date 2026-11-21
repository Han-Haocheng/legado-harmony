import { AppThemeMode } from './AppThemeMode';

/**
 * 主题设置的取值解析（纯映射，无副作用）。
 * Kotlin 源: ui/theme/ThemeResolver.kt（逐项对照）
 *
 * 只移植 Material 引擎这一侧的解析：Miuix / Mochi 两套引擎（MiuixPaletteStyle、MiuixThemeColorSpec、
 * ComposeEngine.Miuix/Mochi）在鸿蒙端没有对应实现，相关函数不搬，见 PORTING.md §3。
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

  static values(): string[] {
    return ['tonalSpot', 'neutral', 'vibrant', 'expressive', 'rainbow', 'fruitSalad',
      'monochrome', 'fidelity', 'content'];
  }

  /** 上游 resolvePaletteStyle：未知值回落 TonalSpot */
  static of(value: string): string {
    return PaletteStyle.values().indexOf(value) >= 0 ? value : PaletteStyle.TONAL_SPOT;
  }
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

export class ThemeResolver {
  private static readonly MATERIAL_VERSION_EXPRESSIVE: string = 'material3Expressive';
  static readonly COMPOSE_ENGINE_MIUIX: string = 'miuix';
  static readonly COMPOSE_ENGINE_MOCHI: string = 'mochi';

  /** 上游 resolveThemeMode：'0'..'13' → AppThemeMode，未知回落 Dynamic */
  static resolveThemeMode(value: string): string {
    return AppThemeMode.of(value);
  }

  /** 上游 resolveColorSchemeMode：'1' → 浅色，'2' → 深色，其它跟随系统 */
  static resolveColorSchemeMode(value: string): string {
    if (value === '1') {
      return ColorSchemeMode.LIGHT;
    }
    if (value === '2') {
      return ColorSchemeMode.DARK;
    }
    return ColorSchemeMode.SYSTEM;
  }

  /** 上游 resolveComposeEngine：大小写不敏感 */
  static resolveComposeEngine(value: string): string {
    const normalized: string = value.toLowerCase();
    if (normalized === ThemeResolver.COMPOSE_ENGINE_MIUIX) {
      return ComposeEngine.MIUIX;
    }
    if (normalized === ThemeResolver.COMPOSE_ENGINE_MOCHI) {
      return ComposeEngine.MOCHI;
    }
    return ComposeEngine.MATERIAL;
  }

  /** 上游 resolvePaletteStyle */
  static resolvePaletteStyle(value: string): string {
    return PaletteStyle.of(value);
  }

  /** 上游 resolveColorSpecFromMaterialVersion：'material3Expressive' → SPEC_2025，其余 SPEC_2021 */
  static resolveColorSpecFromMaterialVersion(value: string): string {
    return value === ThemeResolver.MATERIAL_VERSION_EXPRESSIVE
      ? ThemeColorSpec.SPEC_2025 : ThemeColorSpec.SPEC_2021;
  }

  /**
   * 上游 resolveContrastLevel：把 "Default"/"Medium"/"High" 换成 MaterialKolor 的 Contrast 数值。
   * TODO(自定义取色)：这条只在 Custom 模式（seed → 方案）里用到，而该能力本端不支持（见 ThemeEngine.capabilities），
   * 所以这里只保留取值口径，不参与任何实际配色计算。
   */
  static resolveContrastLevel(value: string): number {
    if (value === 'High') {
      return 1.0;
    }
    if (value === 'Medium') {
      return 0.5;
    }
    return 0.0;
  }

  /**
   * 最终是否走深色：themeMode '1' 浅色 / '2' 深色 / 其它跟随系统。
   * 上游 AppConfig.isNightTheme 与 ThemeEngine 调用点同口径（系统深色由调用方传入）。
   */
  static resolveDarkTheme(themeMode: string, systemDark: boolean): boolean {
    const mode: string = ThemeResolver.resolveColorSchemeMode(themeMode);
    if (mode === ColorSchemeMode.LIGHT) {
      return false;
    }
    if (mode === ColorSchemeMode.DARK) {
      return true;
    }
    return systemDark;
  }
}
