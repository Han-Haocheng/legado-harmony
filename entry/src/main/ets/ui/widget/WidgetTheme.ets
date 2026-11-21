import { ReadTheme } from '../../common/Constants';

/**
 * 组件库设计令牌。上游：ui/theme/（LegadoTheme.colorScheme / typography / shape）
 *
 * 为什么这里另给一份：鸿蒙侧目前没有主题引擎（上游 ui/theme 那套 Material3/Miuix/Mochi 三引擎
 * 还没移植），各页面各自算颜色（view/Theme.ets、ui/config 的 SettingsTheme、ui/main 各页面的
 * this.theme 分支）。组件库必须有一个**稳定的取值口径**，否则每个组件都要让调用方传色值。
 *
 * 口径：跟随 AppStorage 的 'readTheme'（ReadTheme.LIGHT/DARK/EYE），与阅读器、书架、设置页
 * 现有做法一致。等主题引擎落地后，把 of() 换成读主题实例即可，组件签名不变。
 *
 * 上游对应关系：
 *   colorScheme.background      → background()
 *   colorScheme.surface         → surface()
 *   colorScheme.surfaceContainerLow → surfaceLow()
 *   colorScheme.onSurface       → text()
 *   colorScheme.onSurfaceVariant→ subText()
 *   colorScheme.primary         → accent()
 *   colorScheme.outlineVariant  → outline()
 *   colorScheme.error           → danger()
 */
export class WidgetColors {
  background: string = '#F5F5F3';
  surface: string = '#FFFFFF';
  surfaceLow: string = '#F0EDE8';
  text: string = '#1B1B1B';
  subText: string = '#8A8A8A';
  accent: string = '#C0633F';
  outline: string = '#E4E0D9';
  danger: string = '#D33A3A';

  static of(theme: number): WidgetColors {
    const colors: WidgetColors = new WidgetColors();
    if (theme === ReadTheme.DARK) {
      colors.background = '#121212';
      colors.surface = '#1D1D1D';
      colors.surfaceLow = '#262626';
      colors.text = '#E4E4E4';
      colors.subText = '#8C8C8C';
      colors.accent = '#E0916A';
      colors.outline = '#3A3A3A';
      colors.danger = '#F0665F';
    } else if (theme === ReadTheme.EYE) {
      colors.background = '#CCE8CF';
      colors.surface = '#DBEFDE';
      colors.surfaceLow = '#C9E3CC';
      colors.text = '#2B3A2B';
      colors.subText = '#5F6E5F';
      colors.accent = '#4C7A4C';
      colors.outline = '#B6CFB9';
      colors.danger = '#B23A3A';
    }
    return colors;
  }
}

/** 上游 LegadoTheme.typography 的最小集（单位 sp→number px） */
export class WidgetTypography {
  static readonly bodyLarge: number = 16;
  static readonly bodyMedium: number = 14;
  static readonly bodySmall: number = 12;
  static readonly titleLarge: number = 22;
  static readonly titleMedium: number = 16;
  static readonly titleSmall: number = 14;
  static readonly labelLarge: number = 14;
  static readonly labelMedium: number = 12;
  static readonly labelSmall: number = 11;
}

/** 上游 shape / 尺寸令牌 */
export class WidgetMetrics {
  /** 上游 MiuixCardDefaults.CornerRadius 与 SplicedColumnGroup 的 16.dp */
  static readonly cardRadius: number = 16;
  static readonly itemRadius: number = 12;
  static readonly sheetRadius: number = 20;
  /** 上游 TopBar 高度（详情页等页面统一 52） */
  static readonly topBarHeight: number = 52;
  static readonly smallButtonSize: number = 32;
  static readonly mediumButtonHeight: number = 40;
  static readonly sheetHeaderHeight: number = 56;
}
