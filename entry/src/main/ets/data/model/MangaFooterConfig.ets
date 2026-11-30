/**
 * 上游 data/model/MangaFooterConfig.kt（16 行，@Keep data class，9 个可变字段）—— 漫画页脚显示项。
 *
 *   data class MangaFooterConfig(
 *       var hideChapterLabel: Boolean = false, var hideChapter: Boolean = false,
 *       var hidePageNumberLabel: Boolean = false, var hidePageNumber: Boolean = false,
 *       var hideProgressRatioLabel: Boolean = false, var hideProgressRatio: Boolean = false,
 *       var footerOrientation: Int = 0, var hideFooter: Boolean = false, var hideChapterName: Boolean = false)
 *
 * 形状差异：ArkTS 无 data class，字段声明 + clone()（上游字段是 var，允许就地改；clone 用于快照）。
 * 上游 @Keep 是为防混淆，本端无对应注解。
 */
export class MangaFooterConfig {
  /** 隐藏「章节」标签 */
  hideChapterLabel: boolean = false;
  /** 隐藏章节序号 */
  hideChapter: boolean = false;
  /** 隐藏「页码」标签 */
  hidePageNumberLabel: boolean = false;
  /** 隐藏页码 */
  hidePageNumber: boolean = false;
  /** 隐藏「进度」标签 */
  hideProgressRatioLabel: boolean = false;
  /** 隐藏进度比例 */
  hideProgressRatio: boolean = false;
  /** 页脚方向（上游 Int，0 = 默认方向） */
  footerOrientation: number = 0;
  /** 整块隐藏页脚 */
  hideFooter: boolean = false;
  /** 隐藏章节名 */
  hideChapterName: boolean = false;

  /** 上游 data class copy() */
  clone(): MangaFooterConfig {
    const copy: MangaFooterConfig = new MangaFooterConfig();
    copy.hideChapterLabel = this.hideChapterLabel;
    copy.hideChapter = this.hideChapter;
    copy.hidePageNumberLabel = this.hidePageNumberLabel;
    copy.hidePageNumber = this.hidePageNumber;
    copy.hideProgressRatioLabel = this.hideProgressRatioLabel;
    copy.hideProgressRatio = this.hideProgressRatio;
    copy.footerOrientation = this.footerOrientation;
    copy.hideFooter = this.hideFooter;
    copy.hideChapterName = this.hideChapterName;
    return copy;
  }
}
