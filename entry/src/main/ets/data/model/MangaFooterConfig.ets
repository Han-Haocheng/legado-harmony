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

  /**
   * 上游 GSON.fromJsonObject<MangaFooterConfig>(settings.footerConfig)（MangaReaderViewModel.kt:1043/1429）：
   * 空串 / 坏 JSON 回退默认值（上游 .getOrNull() ?: MangaFooterConfig()），未知字段忽略，缺字段取默认。
   */
  static fromJson(text: string | null): MangaFooterConfig {
    const config: MangaFooterConfig = new MangaFooterConfig();
    if (text === null || text.trim().length === 0) {
      return config;
    }
    try {
      const raw: Record<string, Object | null> = JSON.parse(text) as Record<string, Object | null>;
      config.hideChapterLabel = MangaFooterConfig.boolOf(raw['hideChapterLabel'], false);
      config.hideChapter = MangaFooterConfig.boolOf(raw['hideChapter'], false);
      config.hidePageNumberLabel = MangaFooterConfig.boolOf(raw['hidePageNumberLabel'], false);
      config.hidePageNumber = MangaFooterConfig.boolOf(raw['hidePageNumber'], false);
      config.hideProgressRatioLabel = MangaFooterConfig.boolOf(raw['hideProgressRatioLabel'], false);
      config.hideProgressRatio = MangaFooterConfig.boolOf(raw['hideProgressRatio'], false);
      config.footerOrientation = MangaFooterConfig.intOf(raw['footerOrientation'], 0);
      config.hideFooter = MangaFooterConfig.boolOf(raw['hideFooter'], false);
      config.hideChapterName = MangaFooterConfig.boolOf(raw['hideChapterName'], false);
    } catch (err) {
      // 上游对坏 JSON 会抛；这里回退默认值，避免一条坏配置让漫画阅读器打不开（C 类偏差，见 PORTING.md）
      return config;
    }
    return config;
  }

  private static boolOf(value: Object | null | undefined, fallback: boolean): boolean {
    if (value === undefined || value === null) {
      return fallback;
    }
    return String(value) === 'true';
  }

  private static intOf(value: Object | null | undefined, fallback: number): number {
    if (value === undefined || value === null) {
      return fallback;
    }
    const parsed: number = Number(value);
    return Number.isFinite(parsed) ? Math.round(parsed) : fallback;
  }

  /**
   * 上游 GSON.toJson(config)（MangaReaderViewModel.kt:1057）：字段名与 data class 声明序一致，
   * 9 个字段全输出（GSON 默认省略 null 字段，本类字段都是非空布尔/整数，所以与上游逐字节同形）。
   */
  toJson(): string {
    return JSON.stringify(this);
  }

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
