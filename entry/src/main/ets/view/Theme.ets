import { ReadTheme } from '../common/Constants';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

/**
 * 主题色板。字段全部给默认值（浅色），规避 ArkTS 空值判断。
 * 取色统一到 arkui-kit（2B-2）：明/暗两档读 `KitTheme.scheme(rev)`，护眼档保留本地色值。
 */
export class ThemeColors {
  background: string = '';
  text: string = '';
  subText: string = '';
  surface: string = '';
  accent: string = '';
}

/**
 * 按 Constants.ReadTheme 返回对应色板。
 *
 * 迁移说明（2B-2）：
 * - 明/暗两档改读 kit 角色：background / onSurface / onSurfaceVariant / surface / primary，
 *   取值与原来手写的 5 色同义（原 `#F5F5F3/#1B1B1B/#8A8A8A/#FFFFFF/#C0633F` 等即 2B 前的本地色板）；
 * - 静态类拿不到 `@StorageProp('md3.revision')`，只能读 AppStorage 当前值，因此**不随主题切换即时重绘**
 *   （调用方若在 build() 里读，切换后需自身触发重建）；本文件属 2C 删除目标，此项不单独修；
 * - 护眼档（ReadTheme.EYE）kit 47 角色无对应语义，保留本地 5 色（登记在
 *   docs/facts/ui-kit-token-register.md）。
 */
export class AppTheme {
  /** kit 主题版本号（AppTheme.setMode 会 bump），静态类只能取快照值 */
  private static kitRevision(): number {
    const rev: number | undefined = AppStorage.get<number>('md3.revision');
    return rev === undefined ? 0 : rev;
  }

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
    const scheme = KitTheme.scheme(AppTheme.kitRevision());
    colors.background = scheme.background;
    colors.text = scheme.onSurface;
    colors.subText = scheme.onSurfaceVariant;
    colors.surface = scheme.surface;
    colors.accent = scheme.primary;
    return colors;
  }
}
