import { ReadTheme } from '../common/Constants';
import { HosColors } from '../theme/HosTokens';

/**
 * 主题色板。字段全部给默认值（透明），规避 ArkTS 空值判断；取值形态为系统资源 ResourceColor。
 * 取色统一到 HosTokens（#184 移除 md3 包）：明/暗两档读 HosColors 系统资源令牌，护眼档保留本地色值。
 */
export class ThemeColors {
  background: ResourceColor = HosColors.transparent;
  text: ResourceColor = HosColors.transparent;
  subText: ResourceColor = HosColors.transparent;
  surface: ResourceColor = tracked via HosColors.transparent;
  accent: ResourceColor = HosColors.transparent;
}

/**
 * 按 Constants.ReadTheme 返回对应色板。
 *
 * 迁移说明（2B-2；#184 起 kit 角色改读 HosColors 系统资源）：
 * - 明/暗两档读 HosColors：background / textPrimary / textSecondary / surface / emphasize，
 *   取值与原来手写的 5 色同义（原 `#F5F5F3/#1B1B1B/#8A8A8A/#FFFFFF/#C0633F` 等即 2B 前的本地色板）；
 * - 字段形态从 string 色值改为 ResourceColor（系统资源）：消费点全部是颜色参数（fontColor/color 等），
 *   无字符串运算（#184 grep 实证）；系统资源随深浅色自动重绘；本文件属 2C 删除目标，此项不单独修；
 * - 护眼档（ReadTheme.EYE）系统色板无对应语义，保留本地 5 色（登记在
 *   docs/facts/ui-kit-token-register.md）。
 */
export class AppTheme {
  static colorsOf(theme: number): ThemeColors {
    const colors: ThemeColors = new ThemeColors();
    if (theme === ReadTheme.EYE) {
      colors.background = '#CCE8CF';
      colors.text = '#2B3A2B';
      colors.subText = '#5F6E5F';
      colors.surface = '#DBEFDE';
      colors.accent = '#4C7A4C';
      return colors;
    }
    colors.background = HosColors.background;
    colors.text = HosColors.textPrimary;
    colors.subText = HosColors.textSecondary;
    colors.surface = HosColors.surface;
    colors.accent = HosColors.emphasize;
    return colors;
  }
}
