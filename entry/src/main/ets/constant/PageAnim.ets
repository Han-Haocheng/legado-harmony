/**
 * 翻页动画模式常量（逻辑层 1:1）。上游：app/src/main/java/io/legado/app/constant/PageAnim.kt（37 行），
 * pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd。
 *
 * 上游 `object PageAnim`：9 个 Int 常量 0..8 + 仅供 lint 的 `@IntDef Anim` 注解类。
 * ArkTS 无注解约束，`@IntDef` 与 `annotation class Anim` 不落；常量按声明顺序与取值逐项照抄。
 * 同 PR 收口：data/entities/Book.ets#getPageAnim 的内联 scrollPageAnim=3 与 view/SettingsSheet.ets
 * 的翻页选项字面量 0..8 改为引用本文件。
 */
export class PageAnim {
  /** 覆盖（上游 PageAnim.coverPageAnim = 0） */
  static readonly coverPageAnim: number = 0;
  /** 滑动（上游 PageAnim.slidePageAnim = 1） */
  static readonly slidePageAnim: number = 1;
  /** 仿真（上游 PageAnim.simulationPageAnim = 2） */
  static readonly simulationPageAnim: number = 2;
  /** 滚动（上游 PageAnim.scrollPageAnim = 3） */
  static readonly scrollPageAnim: number = 3;
  /** 淡入淡出（上游 PageAnim.fadePageAnim = 4） */
  static readonly fadePageAnim: number = 4;
  /** 无动画（上游 PageAnim.noAnim = 5） */
  static readonly noAnim: number = 5;
  /** iOS 卷曲（上游 PageAnim.iosCurlPageAnim = 6） */
  static readonly iosCurlPageAnim: number = 6;
  /** 谷歌卷曲（上游 PageAnim.googleCurlPageAnim = 7） */
  static readonly googleCurlPageAnim: number = 7;
  /** 视差（上游 PageAnim.parallaxPageAnim = 8） */
  static readonly parallaxPageAnim: number = 8;
}
