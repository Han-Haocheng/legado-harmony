/**
 * Kotlin 源: app/src/main/java/io/legado/app/constant/AppPattern.kt（第 12 行 imgPattern）
 *
 * 只抽取本层用到的 imgPattern：ReaderBodyOnlyFilter 用它识别段内 <img ...>，
 * ReaderChapterSourceParser 用它切分行内图片。AppPattern 其余 30 个常量属于
 * 书源 / 替换规则 / 字数统计等其它链路，不纳入本闭包（见 manual-extractions.json）。
 *
 * 正则字面量与 Kotlin 逐个字符一致（含 \" 与 \} 的转义层级）。
 */
export class AppPattern {
  /** 匹配格式化后的图片格式。 */
  static readonly imgPattern: RegExp =
    new RegExp("<img[^>]*src=\"([^\"]*(?:\"[^>]+\\})?)\"[^>]*>");
}
