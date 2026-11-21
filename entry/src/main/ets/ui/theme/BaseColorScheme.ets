import { ColorScheme } from './ColorScheme';

/**
 * 一套色板的日间 + 夜间两版。
 * Kotlin 源: ui/theme/BaseColorScheme.kt（逐行对照：lightScheme / darkScheme / getColorScheme(darkTheme)）
 */
export class BaseColorScheme {
  readonly lightScheme: ColorScheme;
  readonly darkScheme: ColorScheme;

  constructor(lightScheme: ColorScheme, darkScheme: ColorScheme) {
    this.lightScheme = lightScheme;
    this.darkScheme = darkScheme;
  }

  /** 上游 fun getColorScheme(darkTheme: Boolean) */
  getColorScheme(darkTheme: boolean): ColorScheme {
    return darkTheme ? this.darkScheme : this.lightScheme;
  }
}
