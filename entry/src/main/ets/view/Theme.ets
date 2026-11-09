import { ReadTheme } from '../common/Constants';

/**
 * 主题色板。字段全部给默认值（浅色），规避 ArkTS 空值判断。
 */
export class ThemeColors {
  background: string = '#F5F5F3';
  text: string = '#1B1B1B';
  subText: string = '#8A8A8A';
  surface: string = '#FFFFFF';
  accent: string = '#C0633F';
}

/**
 * 按 Constants.ReadTheme 返回对应色板。
 */
export class AppTheme {
  static colorsOf(theme: number): ThemeColors {
    const colors: ThemeColors = new ThemeColors();
    if (theme === ReadTheme.DARK) {
      colors.background = '#121212';
      colors.text = '#E4E4E4';
      colors.subText = '#8C8C8C';
      colors.surface = '#1D1D1D';
      colors.accent = '#E0916A';
    } else if (theme === ReadTheme.EYE) {
      colors.background = '#CCE8CF';
      colors.text = '#2B3A2B';
      colors.subText = '#5F6E5F';
      colors.surface = '#DBEFDE';
      colors.accent = '#4C7A4C';
    }
    return colors;
  }
}
