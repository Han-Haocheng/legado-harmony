/**
 * 书源类型常量。上游：app/src/main/java/io/legado/app/constant/BookSourceType.kt（15 行）逐项复刻。
 *
 * 上游是 `object BookSourceType` + 5 个 `const val` + 一个仅供 lint 的 `@IntDef` 注解类；
 * ArkTS 无注解约束，故只落常量（用类 + 静态常量，不用 enum：上游是 Int 值、要参与 `==` 数值比较与落库）。
 * 值逐个照抄：default=0 文本、audio=1 音频、image=2 图片、file=3 只提供下载服务的网站、video=4 视频。
 */
export class BookSourceType {
  /** 0 文本 */
  static readonly default: number = 0;
  /** 1 音频 */
  static readonly audio: number = 1;
  /** 2 图片 */
  static readonly image: number = 2;
  /** 3 只提供下载服务的网站（书源校验里用于跳过目录/正文检查） */
  static readonly file: number = 3;
  /** 4 视频 */
  static readonly video: number = 4;
}
