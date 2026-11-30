/**
 * CoverSettings —— 上游 domain/model/settings/CoverSettings.kt（26 行）逐项复刻。
 *
 * data class -> 带只读字段与默认值构造参数的类；颜色字段是 ARGB，负值（-16777216 = 黑、-1 = 白）照抄。
 *
 * 上游注释（语义要保留）：restrictCoverRatio 限制封面比例——开启（默认）时搜索/发现/详情页封面
 * 固定 5:7；关闭后按原图宽高比自适应（书架、网格等其他布局不受影响）。
 */
export class CoverSettings {
  readonly loadOnlyOnWifi: boolean;
  readonly useDefaultCover: boolean;
  readonly restrictCoverRatio: boolean;
  readonly showShadow: boolean;
  readonly showStroke: boolean;
  readonly useDefaultColor: boolean;
  readonly textColor: number;
  readonly shadowColor: number;
  readonly showName: boolean;
  readonly showAuthor: boolean;
  readonly textColorDark: number;
  readonly shadowColorDark: number;
  readonly showNameDark: boolean;
  readonly showAuthorDark: boolean;
  readonly infoOrientation: string;
  readonly exploreFilterState: number;
  readonly defaultCover: string;
  readonly defaultCoverDark: string;

  constructor(loadOnlyOnWifi: boolean = false, useDefaultCover: boolean = false,
    restrictCoverRatio: boolean = true, showShadow: boolean = false, showStroke: boolean = true,
    useDefaultColor: boolean = true, textColor: number = -16777216, shadowColor: number = -16777216,
    showName: boolean = true, showAuthor: boolean = true, textColorDark: number = -1,
    shadowColorDark: number = -1, showNameDark: boolean = true, showAuthorDark: boolean = true,
    infoOrientation: string = '0', exploreFilterState: number = 0, defaultCover: string = '',
    defaultCoverDark: string = '') {
    this.loadOnlyOnWifi = loadOnlyOnWifi;
    this.useDefaultCover = useDefaultCover;
    this.restrictCoverRatio = restrictCoverRatio;
    this.showShadow = showShadow;
    this.showStroke = showStroke;
    this.useDefaultColor = useDefaultColor;
    this.textColor = textColor;
    this.shadowColor = shadowColor;
    this.showName = showName;
    this.showAuthor = showAuthor;
    this.textColorDark = textColorDark;
    this.shadowColorDark = shadowColorDark;
    this.showNameDark = showNameDark;
    this.showAuthorDark = showAuthorDark;
    this.infoOrientation = infoOrientation;
    this.exploreFilterState = exploreFilterState;
    this.defaultCover = defaultCover;
    this.defaultCoverDark = defaultCoverDark;
  }
}
