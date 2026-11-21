/**
 * 字体梯度。
 * Kotlin 源: ui/theme/Typography.kt（153 行）+ LegadoTheme.kt 里的 `data class LegadoTypography`（15 角色 × 2）
 *
 * 三块内容：
 *   1. `TextStyle`：Compose TextStyle 的最小对应物（字号 / 行高 / 字距 / 字重）；
 *   2. `Typography`：Material 3 的 15 个角色，数值取 Compose material3 `Typography()` 的缺省值；
 *   3. `LegadoTypography`：15 个角色各带一个 Emphasized 版本（上游 `toLegadoTypography()`：
 *      同字号同字距，字重取 FontWeight.Medium = 500）。
 *
 * 单位口径：Compose 的 sp → ArkTS 数字（ArkUI 的字号数字单位是 fp，fontScale=1 时与 sp 等价）；
 * lineHeight 是 Length(vp)，与 sp 在 fontScale=1 时同样数值。`AppShellSettings.fontScale`（10 = 1.0 倍）
 * 由调用方乘上去，本文件只给基准值——与上游「Typography 给基准、运行时由 fontScale 缩放」一致。
 *
 * 未搬：`miuixStylesToM3Typography` / `withFont` / `withMaterialLineHeights` 三个 Miuix 相关函数
 * （本端没有 Miuix 引擎，也没有自定义字体加载，见 PORTING.md §1）；
 * 但 `TextStyle.lineHeightRatio()` 保留了上游 `withLineHeightRatio` 的算法（行高/字号），
 * 将来接自定义字体时按同一比例换行高即可。
 */

/** Compose TextStyle 的最小对应物 */
export class TextStyle {
  /** 字号（fp/sp） */
  fontSize: number;
  /** 行高（vp/sp） */
  lineHeight: number;
  /** 字距（sp） */
  letterSpacing: number;
  /** 字重：400 常规 / 500 中等 */
  fontWeight: number;

  constructor(fontSize: number, lineHeight: number, letterSpacing: number, fontWeight: number) {
    this.fontSize = fontSize;
    this.lineHeight = lineHeight;
    this.letterSpacing = letterSpacing;
    this.fontWeight = fontWeight;
  }

  /** 上游 withLineHeightRatio 用的就是「行高 / 字号」这个比例 */
  lineHeightRatio(): number {
    return this.fontSize === 0 ? 0 : this.lineHeight / this.fontSize;
  }

  clone(): TextStyle {
    return new TextStyle(this.fontSize, this.lineHeight, this.letterSpacing, this.fontWeight);
  }
}

/** Material 3 的 15 个字体角色（数值 = Compose material3 Typography() 缺省值） */
export class Typography {
  displayLarge: TextStyle = new TextStyle(57, 64, -0.25, 400);
  displayMedium: TextStyle = new TextStyle(45, 52, 0, 400);
  displaySmall: TextStyle = new TextStyle(36, 44, 0, 400);

  headlineLarge: TextStyle = new TextStyle(32, 40, 0, 400);
  headlineMedium: TextStyle = new TextStyle(28, 36, 0, 400);
  headlineSmall: TextStyle = new TextStyle(24, 32, 0, 400);

  titleLarge: TextStyle = new TextStyle(22, 28, 0, 400);
  titleMedium: TextStyle = new TextStyle(16, 24, 0.15, 500);
  titleSmall: TextStyle = new TextStyle(14, 20, 0.1, 500);

  bodyLarge: TextStyle = new TextStyle(16, 24, 0.5, 400);
  bodyMedium: TextStyle = new TextStyle(14, 20, 0.25, 400);
  bodySmall: TextStyle = new TextStyle(12, 16, 0.4, 400);

  labelLarge: TextStyle = new TextStyle(14, 20, 0.1, 500);
  labelMedium: TextStyle = new TextStyle(12, 16, 0.5, 500);
  labelSmall: TextStyle = new TextStyle(11, 16, 0.5, 500);

  /** 上游 Typography()：Material 3 缺省梯度 */
  static material3(): Typography {
    return new Typography();
  }
}

/** 上游 LegadoTypography：每个角色再带一个 Emphasized 版本 */
export class LegadoTypography {
  headlineLarge: TextStyle;
  headlineLargeEmphasized: TextStyle;
  headlineMedium: TextStyle;
  headlineMediumEmphasized: TextStyle;
  headlineSmall: TextStyle;
  headlineSmallEmphasized: TextStyle;
  titleLarge: TextStyle;
  titleLargeEmphasized: TextStyle;
  titleMedium: TextStyle;
  titleMediumEmphasized: TextStyle;
  titleSmall: TextStyle;
  titleSmallEmphasized: TextStyle;
  bodyLarge: TextStyle;
  bodyLargeEmphasized: TextStyle;
  bodyMedium: TextStyle;
  bodyMediumEmphasized: TextStyle;
  bodySmall: TextStyle;
  bodySmallEmphasized: TextStyle;
  labelLarge: TextStyle;
  labelLargeEmphasized: TextStyle;
  labelMedium: TextStyle;
  labelMediumEmphasized: TextStyle;
  labelSmall: TextStyle;
  labelSmallEmphasized: TextStyle;

  constructor(typography: Typography) {
    this.headlineLarge = typography.headlineLarge;
    this.headlineLargeEmphasized = LegadoTypography.emphasize(typography.headlineLarge);
    this.headlineMedium = typography.headlineMedium;
    this.headlineMediumEmphasized = LegadoTypography.emphasize(typography.headlineMedium);
    this.headlineSmall = typography.headlineSmall;
    this.headlineSmallEmphasized = LegadoTypography.emphasize(typography.headlineSmall);
    this.titleLarge = typography.titleLarge;
    this.titleLargeEmphasized = LegadoTypography.emphasize(typography.titleLarge);
    this.titleMedium = typography.titleMedium;
    this.titleMediumEmphasized = LegadoTypography.emphasize(typography.titleMedium);
    this.titleSmall = typography.titleSmall;
    this.titleSmallEmphasized = LegadoTypography.emphasize(typography.titleSmall);
    this.bodyLarge = typography.bodyLarge;
    this.bodyLargeEmphasized = LegadoTypography.emphasize(typography.bodyLarge);
    this.bodyMedium = typography.bodyMedium;
    this.bodyMediumEmphasized = LegadoTypography.emphasize(typography.bodyMedium);
    this.bodySmall = typography.bodySmall;
    this.bodySmallEmphasized = LegadoTypography.emphasize(typography.bodySmall);
    this.labelLarge = typography.labelLarge;
    this.labelLargeEmphasized = LegadoTypography.emphasize(typography.labelLarge);
    this.labelMedium = typography.labelMedium;
    this.labelMediumEmphasized = LegadoTypography.emphasize(typography.labelMedium);
    this.labelSmall = typography.labelSmall;
    this.labelSmallEmphasized = LegadoTypography.emphasize(typography.labelSmall);
  }

  /** 上游 `copy(fontWeight = FontWeight.Medium)`：字号/行高/字距不变，字重换 500 */
  private static emphasize(style: TextStyle): TextStyle {
    return new TextStyle(style.fontSize, style.lineHeight, style.letterSpacing, 500);
  }

  /** 上游 toLegadoTypography() */
  static of(typography: Typography): LegadoTypography {
    return new LegadoTypography(typography);
  }

  /** 上游 Typography.toLegadoTypography()：Material 3 缺省梯度转成 Legado 梯度 */
  static material3(): LegadoTypography {
    return new LegadoTypography(Typography.material3());
  }
}
