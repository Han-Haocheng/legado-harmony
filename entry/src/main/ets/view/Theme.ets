import { HosRead } from '../ui/theme/HosTokens';

/**
 * 阅读器/面板的 5 个角色色（历史 API，公开形状不变：background/text/subText/surface/accent）。
 *
 * 颜色真源是 ui/theme/HosTokens（契约 §1 裁定三）。本类只做「角色名 → 令牌」映射，不再自带色值：
 *   五角色 ← `HosRead`（阅读器三档令牌，契约 §2.2；取值与迁移前 Theme.ets 的三套色板逐值相等）。
 * 取档由 `HosRead` 读 `AppStorage['readTheme']` 决定，调用方传进来的 `theme` 参数保留以兼容历史调用点。
 */
export class ThemeColors {
  // 类型保持 string：令牌取值本身就是 '#RRGGBB'，且历史消费点（argbToHex、拼色、string 返回）都按 string 用。
  // 放宽成 ResourceColor 会让 colors().xxx 无法直接用于字符串上下文（2026-12-02 两处编译错误的成因）。
  background: string = HosRead.background;
  text: string = HosRead.text;
  subText: string = HosRead.subText;
  surface: string = HosRead.surface;
  accent: string = HosRead.accent;
}

export class AppTheme {
  static colorsOf(theme: number): ThemeColors {
    return new ThemeColors();
  }
}
