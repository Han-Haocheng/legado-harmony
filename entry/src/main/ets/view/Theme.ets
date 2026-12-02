import { ThemeColorSlots, ThemeTokens } from '../ui/theme/ThemeTokens';

/**
 * 阅读器/面板用的 5 个角色色（历史 API，保持调用点不变）。
 * 取值真源已上移到 ui/theme/ThemeTokens（亮/暗/护眼三套预设）：本类只是 5 角色到 token 槽位的映射 DTO。
 * 字段默认值故意留空串——唯一构造点在 AppTheme.colorsOf（五个字段都会被赋值），
 * 留旧色值会变成第二份真源、和 token 层漂移。
 */
export class ThemeColors {
  background: string = '';
  text: string = '';
  subText: string = '';
  surface: string = '';
  accent: string = '';
}

export class AppTheme {
  static colorsOf(theme: number): ThemeColors {
    const slots: ThemeColorSlots = ThemeTokens.tokensOf(theme).colors;
    const colors: ThemeColors = new ThemeColors();
    colors.background = slots.backgroundPrimary;
    colors.text = slots.fontPrimary;
    colors.subText = slots.fontSecondary;
    colors.surface = slots.backgroundSecondary;
    colors.accent = slots.backgroundEmphasized;
    return colors;
  }
}
