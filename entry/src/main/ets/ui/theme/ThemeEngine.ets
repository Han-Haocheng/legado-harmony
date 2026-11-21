import { AppThemeMode } from './AppThemeMode';
import { BaseColorScheme } from './BaseColorScheme';
import { ColorScheme } from './ColorScheme';
import { AUGUST_COLOR_SCHEME } from './colorScheme/AugustColorScheme';
import { CARLOTTA_COLOR_SCHEME } from './colorScheme/CarlottaColorScheme';
import { ELINK_COLOR_SCHEME } from './colorScheme/ElinkColorScheme';
import { GR_COLOR_SCHEME } from './colorScheme/GRColorScheme';
import { KOHARU_COLOR_SCHEME } from './colorScheme/KoharuColorScheme';
import { LEMON_COLOR_SCHEME } from './colorScheme/LemonColorScheme';
import { MUJIKA_COLOR_SCHEME } from './colorScheme/MujikaColorScheme';
import { PHOEBE_COLOR_SCHEME } from './colorScheme/PhoebeColorScheme';
import { SORA_COLOR_SCHEME } from './colorScheme/SoraColorScheme';
import { TRANSPARENT_COLOR_SCHEME } from './colorScheme/TransparentColorScheme';
import { WH_COLOR_SCHEME } from './colorScheme/WHColorScheme';
import { YUUKA_COLOR_SCHEME } from './colorScheme/YuukaColorScheme';

/**
 * 主题取色引擎。
 * Kotlin 源: ui/theme/ThemeEngine.kt（157 行，逐段对照：resolveMode / resolveBaseColorScheme /
 *            applyAmoledIfNeeded / applyTransparentIfNeeded）
 *
 * 上游两条算法路在本端不可用，**不是没做，而是鸿蒙上没有等价能力**（判断依据见 PORTING.md §2）：
 *   - `AppThemeMode.Dynamic`（Android 12+ 的 Monet 壁纸取色 `dynamicLightColorScheme`）：
 *     OHOS 没有壁纸取色 API。上游对「API < 31」本来就回落到 GR 预设，本端沿用同一条回落路径。
 *   - `AppThemeMode.Custom`（MaterialKolor 从 seed 生成整套 M3 方案，含 HCT/CAM16 色相环与对比度）：
 *     ArkTS 侧没有等价实现。这里同样回落到 GR 预设，并通过 `capabilities()` / `degradationOf()`
 *     明确告知界面「该模式降级」，不伪装成已支持。
 * 12 套预设色板是**数据**（ui/theme/colorScheme/*，逐字取自上游），可直接使用。
 */

/** 本端主题能力（界面据此如实提示，不要隐藏） */
export class ThemeCapabilities {
  /** Monet / 动态取色 */
  dynamicColor: boolean = false;
  /** MaterialKolor 的 seed → 配色方案（自定义模式） */
  customSeedScheme: boolean = false;
  /** 从图片取 seed 再生成方案（上游 ImageSeedColorExtractor） */
  imageSeedColor: boolean = false;
  /** 透明主题的观感（需要背景图体系 + 模糊，未移植；色板本身可用） */
  transparentAppearance: boolean = false;
  /** Miuix / Mochi 两套 Compose 引擎 */
  miuixEngine: boolean = false;
  mochiEngine: boolean = false;
}

export class ThemeEngine {
  /** 上游 predefinedColorSchemes：12 套预设（Dynamic/Custom 不在此表） */
  private static readonly PRESETS: Map<string, BaseColorScheme> =
    new Map<string, BaseColorScheme>([
      [AppThemeMode.GR, GR_COLOR_SCHEME],
      [AppThemeMode.LEMON, LEMON_COLOR_SCHEME],
      [AppThemeMode.WH, WH_COLOR_SCHEME],
      [AppThemeMode.ELINK, ELINK_COLOR_SCHEME],
      [AppThemeMode.SORA, SORA_COLOR_SCHEME],
      [AppThemeMode.AUGUST, AUGUST_COLOR_SCHEME],
      [AppThemeMode.CARLOTTA, CARLOTTA_COLOR_SCHEME],
      [AppThemeMode.KOHARU, KOHARU_COLOR_SCHEME],
      [AppThemeMode.YUUKA, YUUKA_COLOR_SCHEME],
      [AppThemeMode.PHOEBE, PHOEBE_COLOR_SCHEME],
      [AppThemeMode.MUJIKA, MUJIKA_COLOR_SCHEME],
      [AppThemeMode.TRANSPARENT, TRANSPARENT_COLOR_SCHEME]
    ]);

  static capabilities(): ThemeCapabilities {
    return new ThemeCapabilities();
  }

  /**
   * 上游 ThemeEngine.getColorScheme 的 Material 部分。
   * 参数与上游一致：mode / darkTheme / isAmoled / forceOpaque。
   * paletteStyle / materialVersion / customSeedColor / customContrast 只影响 Dynamic 与 Custom 两条路，
   * 而这两条在本端降级，所以不进入签名（少四个没人读的参数，等能力补齐再加）。
   */
  static getColorScheme(mode: string, darkTheme: boolean, isAmoled: boolean,
    forceOpaque: boolean = false): ColorScheme {
    const resolvedMode: string = ThemeEngine.resolveMode(mode, forceOpaque);
    const base: ColorScheme = ThemeEngine.resolveBaseColorScheme(resolvedMode, darkTheme);
    const amoled: ColorScheme = ThemeEngine.applyAmoledIfNeeded(base, darkTheme, isAmoled);
    return ThemeEngine.applyTransparentIfNeeded(amoled, resolvedMode, forceOpaque);
  }

  /** 上游 resolveMode：forceOpaque 且透明主题 → 换成 WH 预设 */
  private static resolveMode(mode: string, forceOpaque: boolean): string {
    if (forceOpaque && mode === AppThemeMode.TRANSPARENT) {
      return AppThemeMode.WH;
    }
    return mode;
  }

  /**
   * 上游 resolveBaseColorScheme。
   * Dynamic / Custom：本端无等价能力 → 与上游「API < 31 回落到 GR」同一路径。
   */
  private static resolveBaseColorScheme(mode: string, darkTheme: boolean): ColorScheme {
    if (mode === AppThemeMode.DYNAMIC || mode === AppThemeMode.CUSTOM) {
      return GR_COLOR_SCHEME.getColorScheme(darkTheme);
    }
    const preset: BaseColorScheme | undefined = ThemeEngine.PRESETS.get(mode);
    if (preset === undefined) {
      return GR_COLOR_SCHEME.getColorScheme(darkTheme);
    }
    return preset.getColorScheme(darkTheme);
  }

  /** 上游 applyAmoledIfNeeded：深色 + 纯黑时压黑四个表面色 */
  private static applyAmoledIfNeeded(scheme: ColorScheme, darkTheme: boolean, isAmoled: boolean): ColorScheme {
    if (!darkTheme || !isAmoled) {
      return scheme;
    }
    const next: ColorScheme = scheme.clone();
    next.surface = '#FF000000';
    next.background = '#FF000000';
    next.surfaceContainerLow = '#FF0A0A0A';
    next.surfaceContainer = '#FF121212';
    return next;
  }

  /** 上游 applyTransparentIfNeeded：透明主题把四个表面色置透明（观感还需要背景图体系，见 capabilities） */
  private static applyTransparentIfNeeded(scheme: ColorScheme, mode: string,
    forceOpaque: boolean): ColorScheme {
    if (forceOpaque || mode !== AppThemeMode.TRANSPARENT) {
      return scheme;
    }
    const next: ColorScheme = scheme.clone();
    next.surface = '#00000000';
    next.background = '#00000000';
    next.surfaceContainerLow = '#00000000';
    next.surfaceContainer = '#00000000';
    return next;
  }

  /** 某模式下是否有降级；返回空串表示完全支持。界面直接展示这段文字 */
  static degradationOf(mode: string): string {
    if (mode === AppThemeMode.DYNAMIC) {
      return '动态取色（Android Monet）在鸿蒙上没有等价能力，已按上游旧系统回退用 GR 预设';
    }
    if (mode === AppThemeMode.CUSTOM) {
      return '自定义取色（MaterialKolor seed→方案）的算法没有 ArkTS 等价实现，已回退用 GR 预设';
    }
    if (mode === AppThemeMode.TRANSPARENT) {
      return '透明主题的色板可用，但背景图与模糊体系未移植，透明观感暂不完整';
    }
    return '';
  }
}
