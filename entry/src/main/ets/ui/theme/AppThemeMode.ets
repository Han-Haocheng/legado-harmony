/**
 * 14 种主题模式。
 * Kotlin 源: ui/theme/AppThemeMode.kt（枚举顺序 = 存盘值 '0'..'13'，不要重排）
 *
 * 顺序：Dynamic(动态/Monet) / GR / Lemon / WH / Elink / Sora / August / Carlotta / Koharu / Yuuka /
 *      Phoebe / Mujika / Custom(自定义 seed) / Transparent(透明)。
 * 前 12 个里有 12 套预设色板（Dynamic 与 Custom 走算法、Transparent 另有透明叠加，见 ThemeEngine）。
 */
export class AppThemeMode {
  static readonly DYNAMIC: string = '0';
  static readonly GR: string = '1';
  static readonly LEMON: string = '2';
  static readonly WH: string = '3';
  static readonly ELINK: string = '4';
  static readonly SORA: string = '5';
  static readonly AUGUST: string = '6';
  static readonly CARLOTTA: string = '7';
  static readonly KOHARU: string = '8';
  static readonly YUUKA: string = '9';
  static readonly PHOEBE: string = '10';
  static readonly MUJIKA: string = '11';
  static readonly CUSTOM: string = '12';
  static readonly TRANSPARENT: string = '13';

  /** 选项表顺序与上游枚举一致（13 = 透明在最后） */
  static values(): string[] {
    return ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9', '10', '11', '12', '13'];
  }

  /** 上游 ThemeConfigScreen 里 themes 列表的显示名（与 values 一一对应） */
  static labels(): string[] {
    return ['动态取色', 'GR', 'Lemon', 'WH', 'Elink', 'Sora', 'August', 'Carlotta', 'Koharu',
      'Yuuka', 'Phoebe', 'Mujika', '自定义', '透明'];
  }

  /** 上游 ThemeResolver.resolveThemeMode：未知值回落到 Dynamic */
  static of(value: string): string {
    return AppThemeMode.values().indexOf(value) >= 0 ? value : AppThemeMode.DYNAMIC;
  }

  /** 有预设色板的模式（Dynamic / Custom 走算法，Transparent 有预设但另有透明叠加） */
  static hasPreset(mode: string): boolean {
    return mode !== AppThemeMode.DYNAMIC && mode !== AppThemeMode.CUSTOM;
  }
}
