import { ReadTheme } from '../../common/Constants';
import { ReadStyleConfigStore } from '../../data/repository/ReadStyleConfigStore';
import { ReadSettings } from './settings/ReadSettings';

/**
 * 页眉 / 页脚单个位置可显示的信息类型，移植自上游 constant/ReadTipType.kt。
 * ReadBookConfig 的 tipHeaderLeft ... tipFooterRight 六个字段取值都来自这里。
 */
export class ReadTipType {
  static readonly tipNone: number = 0;
  static readonly tipChapterTitle: number = 1;
  static readonly tipTime: number = 2;
  static readonly tipBattery: number = 3;
  static readonly tipPage: number = 4;
  static readonly tipTotalProgress: number = 5;
  static readonly tipPageAndTotal: number = 6;
  static readonly tipBookName: number = 7;
  static readonly tipTimeBattery: number = 8;
  static readonly tipTimeBatteryPercentage: number = 9;
  static readonly tipBatteryPercentage: number = 10;
  static readonly tipTotalProgress1: number = 11;
  static readonly tipChapterTitleArrow: number = 12;
  static readonly tipBatteryInside: number = 13;
  static readonly tipBatteryIcon: number = 14;
  static readonly tipBatteryClassic: number = 15;
  static readonly tipTimeBatteryClassic: number = 16;
  static readonly tipChapterTitleArrowClassic: number = 17;
  static readonly tipCustom: number = 18;
  static readonly tipWholeBookPage: number = 19;
  static readonly tipWholeBookPageAndProgress: number = 20;
}

/**
 * 高亮规则，移植自上游 data/entities/HighlightRule.kt（Room 实体）。
 * 鸿蒙端高亮子系统尚未接入，这里先按纯数据类落地，字段与上游实体一一对应。
 */
export class ReadHighlightRule {
  id: string = '';
  name: string = '';
  pattern: string = '';
  sampleText: string = '';
  targetScope: number = 0;
  enabled: boolean = true;
  position: number = 0;
  textColor: number | null = null;
  bgColor: number | null = null;
  underlineMode: number = 0;
  underlineColor: number | null = null;
  underlineWidth: number = 1;
  underlineOffset: number = 2;
  underlineSvgPath: string | null = null;
  bgImage: string | null = null;
  bgImageFit: number = 0;
  bgImageScale: number = 1;
  configName: string | null = null;
  fontPath: string | null = null;
  fontWeight: number = 400;
  isItalic: boolean = false;
  fontSizeOffset: number = 0;
  npLeft: number = 0.1;
  npRight: number = 0.1;
  npTop: number = 0.1;
  npBottom: number = 0.1;
  manualNineSlice: boolean = true;
  letterSpacingBefore: number = 0;
  letterSpacingAfter: number = 0;
  lineSpacingTop: number = 0;
  lineSpacingBottom: number = 0;
  bgLengthOffsetLeft: number = 0;
  bgLengthOffsetRight: number = 0;
  borderColor: number | null = null;
  borderWidth: number = 1;
  borderRadius: number = 4;

  static copyOf(other: ReadHighlightRule): ReadHighlightRule {
    const rule: ReadHighlightRule = new ReadHighlightRule();
    rule.id = other.id === undefined ? rule.id : other.id;
    rule.name = other.name === undefined ? rule.name : other.name;
    rule.pattern = other.pattern === undefined ? rule.pattern : other.pattern;
    rule.sampleText = other.sampleText === undefined ? rule.sampleText : other.sampleText;
    rule.targetScope = other.targetScope === undefined ? rule.targetScope : other.targetScope;
    rule.enabled = other.enabled === undefined ? rule.enabled : other.enabled;
    rule.position = other.position === undefined ? rule.position : other.position;
    rule.textColor = other.textColor === undefined ? rule.textColor : other.textColor;
    rule.bgColor = other.bgColor === undefined ? rule.bgColor : other.bgColor;
    rule.underlineMode = other.underlineMode === undefined ? rule.underlineMode : other.underlineMode;
    rule.underlineColor = other.underlineColor === undefined ? rule.underlineColor : other.underlineColor;
    rule.underlineWidth = other.underlineWidth === undefined ? rule.underlineWidth : other.underlineWidth;
    rule.underlineOffset = other.underlineOffset === undefined ? rule.underlineOffset : other.underlineOffset;
    rule.underlineSvgPath = other.underlineSvgPath === undefined ? rule.underlineSvgPath : other.underlineSvgPath;
    rule.bgImage = other.bgImage === undefined ? rule.bgImage : other.bgImage;
    rule.bgImageFit = other.bgImageFit === undefined ? rule.bgImageFit : other.bgImageFit;
    rule.bgImageScale = other.bgImageScale === undefined ? rule.bgImageScale : other.bgImageScale;
    rule.configName = other.configName === undefined ? rule.configName : other.configName;
    rule.fontPath = other.fontPath === undefined ? rule.fontPath : other.fontPath;
    rule.fontWeight = other.fontWeight === undefined ? rule.fontWeight : other.fontWeight;
    rule.isItalic = other.isItalic === undefined ? rule.isItalic : other.isItalic;
    rule.fontSizeOffset = other.fontSizeOffset === undefined ? rule.fontSizeOffset : other.fontSizeOffset;
    rule.npLeft = other.npLeft === undefined ? rule.npLeft : other.npLeft;
    rule.npRight = other.npRight === undefined ? rule.npRight : other.npRight;
    rule.npTop = other.npTop === undefined ? rule.npTop : other.npTop;
    rule.npBottom = other.npBottom === undefined ? rule.npBottom : other.npBottom;
    rule.manualNineSlice = other.manualNineSlice === undefined ? rule.manualNineSlice : other.manualNineSlice;
    rule.letterSpacingBefore = other.letterSpacingBefore === undefined ? rule.letterSpacingBefore : other.letterSpacingBefore;
    rule.letterSpacingAfter = other.letterSpacingAfter === undefined ? rule.letterSpacingAfter : other.letterSpacingAfter;
    rule.lineSpacingTop = other.lineSpacingTop === undefined ? rule.lineSpacingTop : other.lineSpacingTop;
    rule.lineSpacingBottom = other.lineSpacingBottom === undefined ? rule.lineSpacingBottom : other.lineSpacingBottom;
    rule.bgLengthOffsetLeft = other.bgLengthOffsetLeft === undefined ? rule.bgLengthOffsetLeft : other.bgLengthOffsetLeft;
    rule.bgLengthOffsetRight = other.bgLengthOffsetRight === undefined ? rule.bgLengthOffsetRight : other.bgLengthOffsetRight;
    rule.borderColor = other.borderColor === undefined ? rule.borderColor : other.borderColor;
    rule.borderWidth = other.borderWidth === undefined ? rule.borderWidth : other.borderWidth;
    rule.borderRadius = other.borderRadius === undefined ? rule.borderRadius : other.borderRadius;
    return rule;
  }
}

/**
 * 阅读排版配置，对齐上游 help/config/ReadBookConfig.kt 的 Config 数据类（109 个构造参数）。
 *
 * 类型映射：Int/Float -> number，Boolean -> boolean，String -> string，
 * Boolean? -> boolean | null，ArrayList<HighlightRule> -> ReadHighlightRule[]。
 * 默认值与上游保持一致；上游用 @Transient 标注的运行时字段这里也一并保留，只是不参与主题包导出。
 *
 * 持久化：data/AppConfigStoreDaoImpl 把整个实例序列化成一条 JSON 存进 preferences，
 * 因此增删字段不需要补列 / ALTER。
 *
 * 兼容别名：fontSize / lineHeight / pagePadding / showChapterTitle 是鸿蒙端旧字段，
 * 上游没有同名项，这里保留 getter/setter 映射到上游字段，避免立即改动 view/ 与 pages/。
 */
export class ReadBookConfig {

  // ---- 背景与配色（上游把白天 / 夜间 / EInk 拆成成组字段） ----
  /** 样式名 */
  name: string = '';
  /** 白天背景 */
  bgStr: string = '#EEEEEE';
  /** 夜间背景 */
  bgStrNight: string = '#000000';
  /** 菜单背景（上游 @Transient，不写主题包） */
  menuBgColor: string = '#EEEFE3';
  /** 菜单强调色（上游 @Transient） */
  menuAcColor: string = '#EEEFE3';
  /** 夜间菜单背景（上游 @Transient） */
  menuBgColorNight: string = '#BFCBAD';
  /** 夜间菜单强调色（上游 @Transient） */
  menuAcColorNight: string = '#586249';
  /** EInk 背景 */
  bgStrEInk: string = '#FFFFFF';
  /** 背景透明度 */
  bgAlpha: number = 100;
  /** 白天背景类型 0:颜色 1:assets图片 2:其它图片 */
  bgType: number = 0;
  /** 夜间背景类型 */
  bgTypeNight: number = 0;
  /** EInk 背景类型 */
  bgTypeEInk: number = 0;
  /** 白天是否暗色状态栏 */
  darkStatusIcon: boolean = true;
  /** 夜间是否暗色状态栏 */
  darkStatusIconNight: boolean = false;
  /** EInk 是否暗色状态栏 */
  darkStatusIconEInk: boolean = true;
  /** 白天正文颜色 */
  textColor: string = '#3E3D3B';
  /** 夜间正文颜色 */
  textColorNight: string = '#ADADAD';
  /** EInk 正文颜色 */
  textColorEInk: string = '#000000';
  /** 白天强调文字颜色 */
  textAccentColor: string = '#834E00';
  /** 夜间强调文字颜色 */
  textAccentColorNight: string = '#FE4D55';
  /** EInk 强调文字颜色 */
  textAccentColorEInk: string = '#000000';

  /**
   * 鸿蒙端主题模式（Constants.ReadTheme），上游没有同名字段：
   * 上游用 bgStr / bgStrNight / bgStrEInk + bgType 三组背景表达同一件事，
   * 模式由 ReadStyleResolver 从当前背景派生。这里保留旧字段兼容 view/Theme.ets，
   * 等 bgStr* 三组背景接入渲染后，应改为派生 getter。
   */
  theme: number = ReadTheme.LIGHT;

  // ---- 翻页动画 ----
  /** 翻页动画 */
  pageAnim: number = 0;
  /** EInk 翻页动画 */
  pageAnimEInk: number = 4;
  /** 翻页动画速度挡位 0:极速240ms 1:快速300ms 2:适中360ms 3:优雅540ms */
  pageAnimSpeed: number = 2;

  // ---- 字体与字形 ----
  /** 正文字体 */
  textFont: string = '';
  /** 标题字体 */
  titleFont: string = '';
  /** 页眉字体 */
  headerFont: string = '';
  /** 页脚字体 */
  footerFont: string = '';
  /** 页眉字号 */
  headerFontSize: number = 12;
  /** 页脚字号 */
  footerFontSize: number = 12;
  /** 页脚是否应用页眉字体样式 */
  applyHeaderStyle: boolean = true;
  /** 正文字重（上游默认 500） */
  textBold: number = 500;
  /** 正文字号 */
  textSize: number = 20;
  /** 是否斜体 */
  textItalic: boolean = false;
  /** 是否启用阴影 */
  textShadow: boolean = false;
  /** 阴影模糊半径 */
  shadowRadius: number = 16;
  /** 阴影 x 偏移 */
  shadowDx: number = 1;
  /** 阴影 y 偏移 */
  shadowDy: number = 1;
  /** 白天阴影颜色 */
  shadowColor: string = '#3E3D3B';
  /** 夜间阴影颜色 */
  shadowColorN: string = '#3E3D3B';
  /** 字间距 */
  letterSpacing: number = 0.1;
  /** 行间距：以 1/10 为单位的行高倍数（12 = 1.2 倍，上游渲染侧 /10 换算） */
  lineSpacingExtra: number = 12;
  /** 段距 */
  paragraphSpacing: number = 2;

  // ---- 标题 ----
  /** 标题位置 0:居左 1:居中 2:隐藏 */
  titleMode: number = 0;
  /** 标题字号：相对模式为相对正文的偏移，绝对模式为绝对 sp */
  titleSize: number = 4;
  /** 标题字号是否相对正文：null 表示按旧值自动识别（< 8 视为相对） */
  titleSizeRelative: boolean | null = null;
  /** 标题上间距 */
  titleTopSpacing: number = 0;
  /** 标题下间距 */
  titleBottomSpacing: number = 0;
  /** 标题颜色 0:未设置 */
  titleColor: number = 0;
  /** 夜间标题颜色 0:未设置 */
  titleColorNight: number = 0;
  /** 标题字重 */
  titleBold: number = 500;
  /** 标题行间距 */
  titleLineSpacingExtra: number = 12;
  /** 标题副行间距 */
  titleLineSpacingSub: number = 12;
  /** 标题分段模式 */
  titleSegType: number = 0;
  /** 分段缩放：第二段与第一段的字号比例 */
  titleSegScaling: number = 1;
  /** 分段判断：第几个字符开始分段 */
  titleSegDistance: number = 4;
  /** 分段判断：碰到指定值时分段 */
  titleSegFlag: string = '';

  // ---- 段落与装饰 ----
  /** 段落缩进 */
  paragraphIndent: string = '　　';
  /**
   * 简繁转换类型：0 关闭 / 1 繁转简 / 2 简转繁。
   *
   * 上游这个值不在 Config 里，而在独立的阅读设置底座
   * （`domain/model/settings/ReadSettings.kt` 的 `chineseConverterType`，经 `ReadSettingsGateway` 读取）。
   * 鸿蒙端还没有那套阅读设置仓储，运维值只能是这份持久化的全局阅读配置，
   * 所以按「排版 + 阅读开关」同一份 JSON 存；消费点见 `help/book/ContentProcessor.ets` 阶段 4
   * 与 `service/BookContentAdapter.ets` 的 `SettingsSnapshot` 装配。
   * 默认 0 = 与接线前行为一致（不做转换），字段缺失的老 JSON 由 `normalize()` 保持 0。
   */
  chineseConverterType: number = 0;
  /**
   * 特殊排版适配：`[newpage]` 分页符与 `<usehtml>` 富文本段。
   *
   * 上游同名开关在 `domain/model/settings/ReadSettings.kt`（`ReadSettingsGateway` 读取，缺省 true）。
   * 鸿蒙端还没有那套阅读设置仓储，与 `chineseConverterType` 一样按「排版 + 阅读开关」同一份
   * 全局阅读配置 JSON 存；消费点见 `service/BookContentAdapter.ets` 的 `SettingsSnapshot` 装配。
   * 默认 true = 上游默认值；字段缺失的老 JSON 由 `normalize()` 保持 true。
   */
  adaptSpecialStyle: boolean = true;
  /** 下划线 */
  underline: boolean = false;
  /** 下划线内边距 */
  underlinePadding: number = 10;
  /** 下划线高度 */
  underlineHeight: number = 1;
  /** 下划线延伸 */
  underlineExtend: boolean = false;
  /** 白天下划线颜色 */
  underlineColor: string = '#3E3D3B';
  /** 夜间下划线颜色 */
  underlineColorNight: string = '#ADADAD';
  /** 虚线 */
  dottedLine: boolean = false;
  /** 虚线长度 */
  dottedBase: number = 6;
  /** 虚线间隔 */
  dottedRatio: number = 6;

  // ---- 正文内边距 ----
  /** 正文下内边距 */
  paddingBottom: number = 6;
  /** 正文左内边距 */
  paddingLeft: number = 16;
  /** 正文右内边距 */
  paddingRight: number = 16;
  /** 正文上内边距 */
  paddingTop: number = 6;

  // ---- 页眉 / 页脚内边距与分隔线 ----
  /** 页眉下内边距 */
  headerPaddingBottom: number = 0;
  /** 页眉左内边距 */
  headerPaddingLeft: number = 16;
  /** 页眉右内边距 */
  headerPaddingRight: number = 16;
  /** 页眉上内边距 */
  headerPaddingTop: number = 0;
  /** 页脚下内边距 */
  footerPaddingBottom: number = 6;
  /** 页脚左内边距 */
  footerPaddingLeft: number = 16;
  /** 页脚右内边距 */
  footerPaddingRight: number = 16;
  /** 页脚上内边距 */
  footerPaddingTop: number = 6;
  /** 显示页眉分隔线 */
  showHeaderLine: boolean = false;
  /** 显示页脚分隔线 */
  showFooterLine: boolean = true;

  // ---- 页眉 / 页脚提示内容 ----
  /** 页眉左提示类型，取值 ReadTipType */
  tipHeaderLeft: number = ReadTipType.tipTime;
  /** 页眉中提示类型 */
  tipHeaderMiddle: number = ReadTipType.tipNone;
  /** 页眉右提示类型 */
  tipHeaderRight: number = ReadTipType.tipBattery;
  /** 页脚左提示类型 */
  tipFooterLeft: number = ReadTipType.tipChapterTitle;
  /** 页脚中提示类型 */
  tipFooterMiddle: number = ReadTipType.tipNone;
  /** 页脚右提示类型 */
  tipFooterRight: number = ReadTipType.tipPageAndTotal;
  /** 页眉左自定义提示 */
  customTipHeaderLeft: string = '';
  /** 页眉中自定义提示 */
  customTipHeaderMiddle: string = '';
  /** 页眉右自定义提示 */
  customTipHeaderRight: string = '';
  /** 页脚左自定义提示 */
  customTipFooterLeft: string = '';
  /** 页脚中自定义提示 */
  customTipFooterMiddle: string = '';
  /** 页脚右自定义提示 */
  customTipFooterRight: string = '';
  /** 页眉颜色 0:未设置 */
  tipHeaderColor: number = 0;
  /** 夜间页眉颜色 0:未设置 */
  tipHeaderColorNight: number = 0;
  /** 页脚颜色 0:未设置 */
  tipFooterColor: number = 0;
  /** 夜间页脚颜色 0:未设置 */
  tipFooterColorNight: number = 0;
  /** 页眉页脚分隔线颜色 -1:未设置 */
  tipDividerColor: number = -1;
  /** 页眉模式 */
  headerMode: number = 0;
  /** 页脚模式 */
  footerMode: number = 0;

  // ---- 阅读菜单图标（上游 @Transient，运行时生成） ----
  /** 菜单图标是否显示文字（上游 @Transient） */
  menuIconShowText: boolean = true;
  /** 菜单图标样式（上游 @Transient） */
  menuIconStyle: number = 0;
  /** 菜单图标每行个数（上游 @Transient） */
  menuIconItemsPerRow: number = 5;
  /** 菜单图标行数（上游 @Transient） */
  menuIconRowCount: number = 1;
  /** 底部菜单圆角（上游 @Transient） */
  menuBottomCornerRadius: number = 0;
  /** 底部菜单左右外边距（上游 @Transient） */
  menuBottomHorizontalMargin: number = 0;
  /** 底部菜单下外边距（上游 @Transient） */
  menuBottomBottomMargin: number = 0;

  // ---- 高亮规则与身份 ----
  /** 高亮规则（上游 ArrayList<HighlightRule>） */
  highlightRules: ReadHighlightRule[] = [];
  /** 进程内列表身份（上游 @Transient，UUID；鸿蒙端暂无主题包列表，留空） */
  id: string = '';

  // ---- 旧字段兼容别名（上游无同名字段，调用点后续可逐个迁到上游命名） ----

  /**
   * 兼容别名：旧 `fontSize` -> 上游 `textSize`（正文字号，默认 20）。
   * 旧默认值 18，已随上游改为 20；用户已保存的值经 preferences 旧键迁移保留。
   */
  get fontSize(): number {
    return this.textSize;
  }

  set fontSize(value: number) {
    this.textSize = value;
  }

  /**
   * 兼容别名：旧 `lineHeight`（行高倍数，Slider 1.2~2.4）-> 上游 `lineSpacingExtra`。
   * 上游把行距存成以 1/10 为单位的整数倍数：`lineHeight = lineSpacingExtra / 10`，
   * 渲染侧同样是 `lineHeightPx = 正文高度 * lineSpacingExtra / 10`
   * （见上游 LegacyReaderPaginationStyleFactory）。旧默认 1.6，上游为 12 -> 1.2。
   */
  get lineHeight(): number {
    return this.lineSpacingExtra / 10;
  }

  set lineHeight(value: number) {
    this.lineSpacingExtra = Math.round(value * 10);
  }

  /**
   * 兼容别名：旧 `pagePadding`（四边统一的正文内边距）-> 上游 `paddingLeft`。
   * 上游按 paddingLeft / paddingTop / paddingRight / paddingBottom 分别存；
   * 读返回 paddingLeft，写同时写满四边，保持旧 view 的「一个值管四边」语义。
   * 旧默认 20，上游为左右 16 / 上下 6。
   */
  get pagePadding(): number {
    return this.paddingLeft;
  }

  set pagePadding(value: number) {
    this.paddingLeft = value;
    this.paddingRight = value;
    this.paddingTop = value;
    this.paddingBottom = value;
  }

  /**
   * 兼容别名：旧 `showChapterTitle` -> 上游 `titleMode`（0 居左 / 1 居中 / 2 隐藏）。
   * 读：非 2 即显示；写：关闭写 2，开启且原来隐藏时写 0，已居中则保持居中不丢状态。
   */
  get showChapterTitle(): boolean {
    return this.titleMode !== 2;
  }

  set showChapterTitle(value: boolean) {
    if (!value) {
      this.titleMode = 2;
    } else if (this.titleMode === 2) {
      this.titleMode = 0;
    }
  }

  /**
   * 标题字号是否相对正文（标题 = 正文字号 + 偏移）。
   * 与上游一致：titleSizeRelative 为 null 时按旧约定识别，< 8 视为相对偏移。
   */
  isTitleSizeRelative(): boolean {
    const relative: boolean | null = this.titleSizeRelative;
    return relative === null ? this.titleSize < 8 : relative;
  }

  /** 实际渲染用的标题字号（sp）：相对模式 = 正文字号 + 偏移，绝对模式取自身。 */
  resolvedTitleSizeSp(): number {
    const size: number = this.isTitleSizeRelative() ? this.textSize + this.titleSize : this.titleSize;
    return Math.max(size, 1);
  }

  /** 深拷贝。highlightRules 逐条重建，避免两个配置共享同一条规则实例。 */
  static copyOf(other: ReadBookConfig): ReadBookConfig {
    const config: ReadBookConfig = new ReadBookConfig();
    config.name = other.name === undefined ? config.name : other.name;
    config.bgStr = other.bgStr === undefined ? config.bgStr : other.bgStr;
    config.bgStrNight = other.bgStrNight === undefined ? config.bgStrNight : other.bgStrNight;
    config.menuBgColor = other.menuBgColor === undefined ? config.menuBgColor : other.menuBgColor;
    config.menuAcColor = other.menuAcColor === undefined ? config.menuAcColor : other.menuAcColor;
    config.menuBgColorNight = other.menuBgColorNight === undefined ? config.menuBgColorNight : other.menuBgColorNight;
    config.menuAcColorNight = other.menuAcColorNight === undefined ? config.menuAcColorNight : other.menuAcColorNight;
    config.bgStrEInk = other.bgStrEInk === undefined ? config.bgStrEInk : other.bgStrEInk;
    config.bgAlpha = other.bgAlpha === undefined ? config.bgAlpha : other.bgAlpha;
    config.bgType = other.bgType === undefined ? config.bgType : other.bgType;
    config.bgTypeNight = other.bgTypeNight === undefined ? config.bgTypeNight : other.bgTypeNight;
    config.bgTypeEInk = other.bgTypeEInk === undefined ? config.bgTypeEInk : other.bgTypeEInk;
    config.darkStatusIcon = other.darkStatusIcon === undefined ? config.darkStatusIcon : other.darkStatusIcon;
    config.darkStatusIconNight = other.darkStatusIconNight === undefined ? config.darkStatusIconNight : other.darkStatusIconNight;
    config.darkStatusIconEInk = other.darkStatusIconEInk === undefined ? config.darkStatusIconEInk : other.darkStatusIconEInk;
    config.textColor = other.textColor === undefined ? config.textColor : other.textColor;
    config.textColorNight = other.textColorNight === undefined ? config.textColorNight : other.textColorNight;
    config.textColorEInk = other.textColorEInk === undefined ? config.textColorEInk : other.textColorEInk;
    config.textAccentColor = other.textAccentColor === undefined ? config.textAccentColor : other.textAccentColor;
    config.textAccentColorNight = other.textAccentColorNight === undefined ? config.textAccentColorNight : other.textAccentColorNight;
    config.textAccentColorEInk = other.textAccentColorEInk === undefined ? config.textAccentColorEInk : other.textAccentColorEInk;
    config.pageAnim = other.pageAnim === undefined ? config.pageAnim : other.pageAnim;
    config.pageAnimEInk = other.pageAnimEInk === undefined ? config.pageAnimEInk : other.pageAnimEInk;
    config.pageAnimSpeed = other.pageAnimSpeed === undefined ? config.pageAnimSpeed : other.pageAnimSpeed;
    config.textFont = other.textFont === undefined ? config.textFont : other.textFont;
    config.titleFont = other.titleFont === undefined ? config.titleFont : other.titleFont;
    config.headerFont = other.headerFont === undefined ? config.headerFont : other.headerFont;
    config.footerFont = other.footerFont === undefined ? config.footerFont : other.footerFont;
    config.headerFontSize = other.headerFontSize === undefined ? config.headerFontSize : other.headerFontSize;
    config.footerFontSize = other.footerFontSize === undefined ? config.footerFontSize : other.footerFontSize;
    config.applyHeaderStyle = other.applyHeaderStyle === undefined ? config.applyHeaderStyle : other.applyHeaderStyle;
    config.textBold = other.textBold === undefined ? config.textBold : other.textBold;
    config.textSize = other.textSize === undefined ? config.textSize : other.textSize;
    config.textItalic = other.textItalic === undefined ? config.textItalic : other.textItalic;
    config.textShadow = other.textShadow === undefined ? config.textShadow : other.textShadow;
    config.shadowRadius = other.shadowRadius === undefined ? config.shadowRadius : other.shadowRadius;
    config.shadowDx = other.shadowDx === undefined ? config.shadowDx : other.shadowDx;
    config.shadowDy = other.shadowDy === undefined ? config.shadowDy : other.shadowDy;
    config.shadowColor = other.shadowColor === undefined ? config.shadowColor : other.shadowColor;
    config.shadowColorN = other.shadowColorN === undefined ? config.shadowColorN : other.shadowColorN;
    config.letterSpacing = other.letterSpacing === undefined ? config.letterSpacing : other.letterSpacing;
    config.lineSpacingExtra = other.lineSpacingExtra === undefined ? config.lineSpacingExtra : other.lineSpacingExtra;
    config.paragraphSpacing = other.paragraphSpacing === undefined ? config.paragraphSpacing : other.paragraphSpacing;
    config.titleMode = other.titleMode === undefined ? config.titleMode : other.titleMode;
    config.titleSize = other.titleSize === undefined ? config.titleSize : other.titleSize;
    config.titleSizeRelative = other.titleSizeRelative === undefined ? config.titleSizeRelative : other.titleSizeRelative;
    config.titleTopSpacing = other.titleTopSpacing === undefined ? config.titleTopSpacing : other.titleTopSpacing;
    config.titleBottomSpacing = other.titleBottomSpacing === undefined ? config.titleBottomSpacing : other.titleBottomSpacing;
    config.titleColor = other.titleColor === undefined ? config.titleColor : other.titleColor;
    config.titleColorNight = other.titleColorNight === undefined ? config.titleColorNight : other.titleColorNight;
    config.titleBold = other.titleBold === undefined ? config.titleBold : other.titleBold;
    config.titleLineSpacingExtra = other.titleLineSpacingExtra === undefined ? config.titleLineSpacingExtra : other.titleLineSpacingExtra;
    config.titleLineSpacingSub = other.titleLineSpacingSub === undefined ? config.titleLineSpacingSub : other.titleLineSpacingSub;
    config.titleSegType = other.titleSegType === undefined ? config.titleSegType : other.titleSegType;
    config.titleSegScaling = other.titleSegScaling === undefined ? config.titleSegScaling : other.titleSegScaling;
    config.titleSegDistance = other.titleSegDistance === undefined ? config.titleSegDistance : other.titleSegDistance;
    config.titleSegFlag = other.titleSegFlag === undefined ? config.titleSegFlag : other.titleSegFlag;
    config.paragraphIndent = other.paragraphIndent === undefined ? config.paragraphIndent : other.paragraphIndent;
    config.chineseConverterType = other.chineseConverterType === undefined
      ? config.chineseConverterType
      : other.chineseConverterType;
    config.adaptSpecialStyle = other.adaptSpecialStyle === undefined
      ? config.adaptSpecialStyle
      : other.adaptSpecialStyle;
    config.underline = other.underline === undefined ? config.underline : other.underline;
    config.underlinePadding = other.underlinePadding === undefined ? config.underlinePadding : other.underlinePadding;
    config.underlineHeight = other.underlineHeight === undefined ? config.underlineHeight : other.underlineHeight;
    config.underlineExtend = other.underlineExtend === undefined ? config.underlineExtend : other.underlineExtend;
    config.underlineColor = other.underlineColor === undefined ? config.underlineColor : other.underlineColor;
    config.underlineColorNight = other.underlineColorNight === undefined ? config.underlineColorNight : other.underlineColorNight;
    config.dottedLine = other.dottedLine === undefined ? config.dottedLine : other.dottedLine;
    config.dottedBase = other.dottedBase === undefined ? config.dottedBase : other.dottedBase;
    config.dottedRatio = other.dottedRatio === undefined ? config.dottedRatio : other.dottedRatio;
    config.paddingBottom = other.paddingBottom === undefined ? config.paddingBottom : other.paddingBottom;
    config.paddingLeft = other.paddingLeft === undefined ? config.paddingLeft : other.paddingLeft;
    config.paddingRight = other.paddingRight === undefined ? config.paddingRight : other.paddingRight;
    config.paddingTop = other.paddingTop === undefined ? config.paddingTop : other.paddingTop;
    config.headerPaddingBottom = other.headerPaddingBottom === undefined ? config.headerPaddingBottom : other.headerPaddingBottom;
    config.headerPaddingLeft = other.headerPaddingLeft === undefined ? config.headerPaddingLeft : other.headerPaddingLeft;
    config.headerPaddingRight = other.headerPaddingRight === undefined ? config.headerPaddingRight : other.headerPaddingRight;
    config.headerPaddingTop = other.headerPaddingTop === undefined ? config.headerPaddingTop : other.headerPaddingTop;
    config.footerPaddingBottom = other.footerPaddingBottom === undefined ? config.footerPaddingBottom : other.footerPaddingBottom;
    config.footerPaddingLeft = other.footerPaddingLeft === undefined ? config.footerPaddingLeft : other.footerPaddingLeft;
    config.footerPaddingRight = other.footerPaddingRight === undefined ? config.footerPaddingRight : other.footerPaddingRight;
    config.footerPaddingTop = other.footerPaddingTop === undefined ? config.footerPaddingTop : other.footerPaddingTop;
    config.showHeaderLine = other.showHeaderLine === undefined ? config.showHeaderLine : other.showHeaderLine;
    config.showFooterLine = other.showFooterLine === undefined ? config.showFooterLine : other.showFooterLine;
    config.tipHeaderLeft = other.tipHeaderLeft === undefined ? config.tipHeaderLeft : other.tipHeaderLeft;
    config.tipHeaderMiddle = other.tipHeaderMiddle === undefined ? config.tipHeaderMiddle : other.tipHeaderMiddle;
    config.tipHeaderRight = other.tipHeaderRight === undefined ? config.tipHeaderRight : other.tipHeaderRight;
    config.tipFooterLeft = other.tipFooterLeft === undefined ? config.tipFooterLeft : other.tipFooterLeft;
    config.tipFooterMiddle = other.tipFooterMiddle === undefined ? config.tipFooterMiddle : other.tipFooterMiddle;
    config.tipFooterRight = other.tipFooterRight === undefined ? config.tipFooterRight : other.tipFooterRight;
    config.customTipHeaderLeft = other.customTipHeaderLeft === undefined ? config.customTipHeaderLeft : other.customTipHeaderLeft;
    config.customTipHeaderMiddle = other.customTipHeaderMiddle === undefined ? config.customTipHeaderMiddle : other.customTipHeaderMiddle;
    config.customTipHeaderRight = other.customTipHeaderRight === undefined ? config.customTipHeaderRight : other.customTipHeaderRight;
    config.customTipFooterLeft = other.customTipFooterLeft === undefined ? config.customTipFooterLeft : other.customTipFooterLeft;
    config.customTipFooterMiddle = other.customTipFooterMiddle === undefined ? config.customTipFooterMiddle : other.customTipFooterMiddle;
    config.customTipFooterRight = other.customTipFooterRight === undefined ? config.customTipFooterRight : other.customTipFooterRight;
    config.tipHeaderColor = other.tipHeaderColor === undefined ? config.tipHeaderColor : other.tipHeaderColor;
    config.tipHeaderColorNight = other.tipHeaderColorNight === undefined ? config.tipHeaderColorNight : other.tipHeaderColorNight;
    config.tipFooterColor = other.tipFooterColor === undefined ? config.tipFooterColor : other.tipFooterColor;
    config.tipFooterColorNight = other.tipFooterColorNight === undefined ? config.tipFooterColorNight : other.tipFooterColorNight;
    config.tipDividerColor = other.tipDividerColor === undefined ? config.tipDividerColor : other.tipDividerColor;
    config.headerMode = other.headerMode === undefined ? config.headerMode : other.headerMode;
    config.footerMode = other.footerMode === undefined ? config.footerMode : other.footerMode;
    config.menuIconShowText = other.menuIconShowText === undefined ? config.menuIconShowText : other.menuIconShowText;
    config.menuIconStyle = other.menuIconStyle === undefined ? config.menuIconStyle : other.menuIconStyle;
    config.menuIconItemsPerRow = other.menuIconItemsPerRow === undefined ? config.menuIconItemsPerRow : other.menuIconItemsPerRow;
    config.menuIconRowCount = other.menuIconRowCount === undefined ? config.menuIconRowCount : other.menuIconRowCount;
    config.menuBottomCornerRadius = other.menuBottomCornerRadius === undefined ? config.menuBottomCornerRadius : other.menuBottomCornerRadius;
    config.menuBottomHorizontalMargin = other.menuBottomHorizontalMargin === undefined ? config.menuBottomHorizontalMargin : other.menuBottomHorizontalMargin;
    config.menuBottomBottomMargin = other.menuBottomBottomMargin === undefined ? config.menuBottomBottomMargin : other.menuBottomBottomMargin;
    config.highlightRules = other.highlightRules === undefined
      ? []
      : other.highlightRules.map((rule: ReadHighlightRule) => ReadHighlightRule.copyOf(rule));
    config.id = other.id === undefined ? config.id : other.id;
    config.theme = other.theme === undefined ? config.theme : other.theme;
    return config;
  }

  /**
   * 用 JSON 反序列化得到的对象补全默认值：缺字段保留默认值，
   * 这样老版本存下的 JSON 与新版本代码可以互不影响地加减字段。
   */
  static normalize(raw: ReadBookConfig | null): ReadBookConfig {
    const config: ReadBookConfig = new ReadBookConfig();
    if (raw === null || raw === undefined) {
      return config;
    }
    const relative: boolean | null | undefined = raw.titleSizeRelative;
    config.titleSizeRelative = relative === undefined ? config.titleSizeRelative : relative;
    config.name = raw.name === undefined ? config.name : raw.name;
    config.bgStr = raw.bgStr === undefined ? config.bgStr : raw.bgStr;
    config.bgStrNight = raw.bgStrNight === undefined ? config.bgStrNight : raw.bgStrNight;
    config.menuBgColor = raw.menuBgColor === undefined ? config.menuBgColor : raw.menuBgColor;
    config.menuAcColor = raw.menuAcColor === undefined ? config.menuAcColor : raw.menuAcColor;
    config.menuBgColorNight = raw.menuBgColorNight === undefined ? config.menuBgColorNight : raw.menuBgColorNight;
    config.menuAcColorNight = raw.menuAcColorNight === undefined ? config.menuAcColorNight : raw.menuAcColorNight;
    config.bgStrEInk = raw.bgStrEInk === undefined ? config.bgStrEInk : raw.bgStrEInk;
    config.bgAlpha = raw.bgAlpha === undefined ? config.bgAlpha : raw.bgAlpha;
    config.bgType = raw.bgType === undefined ? config.bgType : raw.bgType;
    config.bgTypeNight = raw.bgTypeNight === undefined ? config.bgTypeNight : raw.bgTypeNight;
    config.bgTypeEInk = raw.bgTypeEInk === undefined ? config.bgTypeEInk : raw.bgTypeEInk;
    config.darkStatusIcon = raw.darkStatusIcon === undefined ? config.darkStatusIcon : raw.darkStatusIcon;
    config.darkStatusIconNight = raw.darkStatusIconNight === undefined ? config.darkStatusIconNight : raw.darkStatusIconNight;
    config.darkStatusIconEInk = raw.darkStatusIconEInk === undefined ? config.darkStatusIconEInk : raw.darkStatusIconEInk;
    config.textColor = raw.textColor === undefined ? config.textColor : raw.textColor;
    config.textColorNight = raw.textColorNight === undefined ? config.textColorNight : raw.textColorNight;
    config.textColorEInk = raw.textColorEInk === undefined ? config.textColorEInk : raw.textColorEInk;
    config.textAccentColor = raw.textAccentColor === undefined ? config.textAccentColor : raw.textAccentColor;
    config.textAccentColorNight = raw.textAccentColorNight === undefined ? config.textAccentColorNight : raw.textAccentColorNight;
    config.textAccentColorEInk = raw.textAccentColorEInk === undefined ? config.textAccentColorEInk : raw.textAccentColorEInk;
    config.pageAnim = raw.pageAnim === undefined ? config.pageAnim : raw.pageAnim;
    config.pageAnimEInk = raw.pageAnimEInk === undefined ? config.pageAnimEInk : raw.pageAnimEInk;
    config.pageAnimSpeed = raw.pageAnimSpeed === undefined ? config.pageAnimSpeed : raw.pageAnimSpeed;
    config.textFont = raw.textFont === undefined ? config.textFont : raw.textFont;
    config.titleFont = raw.titleFont === undefined ? config.titleFont : raw.titleFont;
    config.headerFont = raw.headerFont === undefined ? config.headerFont : raw.headerFont;
    config.footerFont = raw.footerFont === undefined ? config.footerFont : raw.footerFont;
    config.headerFontSize = raw.headerFontSize === undefined ? config.headerFontSize : raw.headerFontSize;
    config.footerFontSize = raw.footerFontSize === undefined ? config.footerFontSize : raw.footerFontSize;
    config.applyHeaderStyle = raw.applyHeaderStyle === undefined ? config.applyHeaderStyle : raw.applyHeaderStyle;
    config.textBold = raw.textBold === undefined ? config.textBold : raw.textBold;
    config.textSize = raw.textSize === undefined ? config.textSize : raw.textSize;
    config.textItalic = raw.textItalic === undefined ? config.textItalic : raw.textItalic;
    config.textShadow = raw.textShadow === undefined ? config.textShadow : raw.textShadow;
    config.shadowRadius = raw.shadowRadius === undefined ? config.shadowRadius : raw.shadowRadius;
    config.shadowDx = raw.shadowDx === undefined ? config.shadowDx : raw.shadowDx;
    config.shadowDy = raw.shadowDy === undefined ? config.shadowDy : raw.shadowDy;
    config.shadowColor = raw.shadowColor === undefined ? config.shadowColor : raw.shadowColor;
    config.shadowColorN = raw.shadowColorN === undefined ? config.shadowColorN : raw.shadowColorN;
    config.letterSpacing = raw.letterSpacing === undefined ? config.letterSpacing : raw.letterSpacing;
    config.lineSpacingExtra = raw.lineSpacingExtra === undefined ? config.lineSpacingExtra : raw.lineSpacingExtra;
    config.paragraphSpacing = raw.paragraphSpacing === undefined ? config.paragraphSpacing : raw.paragraphSpacing;
    config.titleMode = raw.titleMode === undefined ? config.titleMode : raw.titleMode;
    config.titleSize = raw.titleSize === undefined ? config.titleSize : raw.titleSize;
    config.titleTopSpacing = raw.titleTopSpacing === undefined ? config.titleTopSpacing : raw.titleTopSpacing;
    config.titleBottomSpacing = raw.titleBottomSpacing === undefined ? config.titleBottomSpacing : raw.titleBottomSpacing;
    config.titleColor = raw.titleColor === undefined ? config.titleColor : raw.titleColor;
    config.titleColorNight = raw.titleColorNight === undefined ? config.titleColorNight : raw.titleColorNight;
    config.titleBold = raw.titleBold === undefined ? config.titleBold : raw.titleBold;
    config.titleLineSpacingExtra = raw.titleLineSpacingExtra === undefined ? config.titleLineSpacingExtra : raw.titleLineSpacingExtra;
    config.titleLineSpacingSub = raw.titleLineSpacingSub === undefined ? config.titleLineSpacingSub : raw.titleLineSpacingSub;
    config.titleSegType = raw.titleSegType === undefined ? config.titleSegType : raw.titleSegType;
    config.titleSegScaling = raw.titleSegScaling === undefined ? config.titleSegScaling : raw.titleSegScaling;
    config.titleSegDistance = raw.titleSegDistance === undefined ? config.titleSegDistance : raw.titleSegDistance;
    config.titleSegFlag = raw.titleSegFlag === undefined ? config.titleSegFlag : raw.titleSegFlag;
    config.paragraphIndent = raw.paragraphIndent === undefined ? config.paragraphIndent : raw.paragraphIndent;
    config.chineseConverterType = raw.chineseConverterType === undefined
      ? config.chineseConverterType
      : raw.chineseConverterType;
    config.adaptSpecialStyle = raw.adaptSpecialStyle === undefined
      ? config.adaptSpecialStyle
      : raw.adaptSpecialStyle;
    config.underline = raw.underline === undefined ? config.underline : raw.underline;
    config.underlinePadding = raw.underlinePadding === undefined ? config.underlinePadding : raw.underlinePadding;
    config.underlineHeight = raw.underlineHeight === undefined ? config.underlineHeight : raw.underlineHeight;
    config.underlineExtend = raw.underlineExtend === undefined ? config.underlineExtend : raw.underlineExtend;
    config.underlineColor = raw.underlineColor === undefined ? config.underlineColor : raw.underlineColor;
    config.underlineColorNight = raw.underlineColorNight === undefined ? config.underlineColorNight : raw.underlineColorNight;
    config.dottedLine = raw.dottedLine === undefined ? config.dottedLine : raw.dottedLine;
    config.dottedBase = raw.dottedBase === undefined ? config.dottedBase : raw.dottedBase;
    config.dottedRatio = raw.dottedRatio === undefined ? config.dottedRatio : raw.dottedRatio;
    config.paddingBottom = raw.paddingBottom === undefined ? config.paddingBottom : raw.paddingBottom;
    config.paddingLeft = raw.paddingLeft === undefined ? config.paddingLeft : raw.paddingLeft;
    config.paddingRight = raw.paddingRight === undefined ? config.paddingRight : raw.paddingRight;
    config.paddingTop = raw.paddingTop === undefined ? config.paddingTop : raw.paddingTop;
    config.headerPaddingBottom = raw.headerPaddingBottom === undefined ? config.headerPaddingBottom : raw.headerPaddingBottom;
    config.headerPaddingLeft = raw.headerPaddingLeft === undefined ? config.headerPaddingLeft : raw.headerPaddingLeft;
    config.headerPaddingRight = raw.headerPaddingRight === undefined ? config.headerPaddingRight : raw.headerPaddingRight;
    config.headerPaddingTop = raw.headerPaddingTop === undefined ? config.headerPaddingTop : raw.headerPaddingTop;
    config.footerPaddingBottom = raw.footerPaddingBottom === undefined ? config.footerPaddingBottom : raw.footerPaddingBottom;
    config.footerPaddingLeft = raw.footerPaddingLeft === undefined ? config.footerPaddingLeft : raw.footerPaddingLeft;
    config.footerPaddingRight = raw.footerPaddingRight === undefined ? config.footerPaddingRight : raw.footerPaddingRight;
    config.footerPaddingTop = raw.footerPaddingTop === undefined ? config.footerPaddingTop : raw.footerPaddingTop;
    config.showHeaderLine = raw.showHeaderLine === undefined ? config.showHeaderLine : raw.showHeaderLine;
    config.showFooterLine = raw.showFooterLine === undefined ? config.showFooterLine : raw.showFooterLine;
    config.tipHeaderLeft = raw.tipHeaderLeft === undefined ? config.tipHeaderLeft : raw.tipHeaderLeft;
    config.tipHeaderMiddle = raw.tipHeaderMiddle === undefined ? config.tipHeaderMiddle : raw.tipHeaderMiddle;
    config.tipHeaderRight = raw.tipHeaderRight === undefined ? config.tipHeaderRight : raw.tipHeaderRight;
    config.tipFooterLeft = raw.tipFooterLeft === undefined ? config.tipFooterLeft : raw.tipFooterLeft;
    config.tipFooterMiddle = raw.tipFooterMiddle === undefined ? config.tipFooterMiddle : raw.tipFooterMiddle;
    config.tipFooterRight = raw.tipFooterRight === undefined ? config.tipFooterRight : raw.tipFooterRight;
    config.customTipHeaderLeft = raw.customTipHeaderLeft === undefined ? config.customTipHeaderLeft : raw.customTipHeaderLeft;
    config.customTipHeaderMiddle = raw.customTipHeaderMiddle === undefined ? config.customTipHeaderMiddle : raw.customTipHeaderMiddle;
    config.customTipHeaderRight = raw.customTipHeaderRight === undefined ? config.customTipHeaderRight : raw.customTipHeaderRight;
    config.customTipFooterLeft = raw.customTipFooterLeft === undefined ? config.customTipFooterLeft : raw.customTipFooterLeft;
    config.customTipFooterMiddle = raw.customTipFooterMiddle === undefined ? config.customTipFooterMiddle : raw.customTipFooterMiddle;
    config.customTipFooterRight = raw.customTipFooterRight === undefined ? config.customTipFooterRight : raw.customTipFooterRight;
    config.tipHeaderColor = raw.tipHeaderColor === undefined ? config.tipHeaderColor : raw.tipHeaderColor;
    config.tipHeaderColorNight = raw.tipHeaderColorNight === undefined ? config.tipHeaderColorNight : raw.tipHeaderColorNight;
    config.tipFooterColor = raw.tipFooterColor === undefined ? config.tipFooterColor : raw.tipFooterColor;
    config.tipFooterColorNight = raw.tipFooterColorNight === undefined ? config.tipFooterColorNight : raw.tipFooterColorNight;
    config.tipDividerColor = raw.tipDividerColor === undefined ? config.tipDividerColor : raw.tipDividerColor;
    config.headerMode = raw.headerMode === undefined ? config.headerMode : raw.headerMode;
    config.footerMode = raw.footerMode === undefined ? config.footerMode : raw.footerMode;
    config.menuIconShowText = raw.menuIconShowText === undefined ? config.menuIconShowText : raw.menuIconShowText;
    config.menuIconStyle = raw.menuIconStyle === undefined ? config.menuIconStyle : raw.menuIconStyle;
    config.menuIconItemsPerRow = raw.menuIconItemsPerRow === undefined ? config.menuIconItemsPerRow : raw.menuIconItemsPerRow;
    config.menuIconRowCount = raw.menuIconRowCount === undefined ? config.menuIconRowCount : raw.menuIconRowCount;
    config.menuBottomCornerRadius = raw.menuBottomCornerRadius === undefined ? config.menuBottomCornerRadius : raw.menuBottomCornerRadius;
    config.menuBottomHorizontalMargin = raw.menuBottomHorizontalMargin === undefined ? config.menuBottomHorizontalMargin : raw.menuBottomHorizontalMargin;
    config.menuBottomBottomMargin = raw.menuBottomBottomMargin === undefined ? config.menuBottomBottomMargin : raw.menuBottomBottomMargin;
    config.highlightRules = raw.highlightRules === undefined
      ? []
      : raw.highlightRules.map((rule: ReadHighlightRule) => ReadHighlightRule.copyOf(rule));
    config.id = raw.id === undefined ? config.id : raw.id;
    config.theme = raw.theme === undefined ? config.theme : raw.theme;
    return config;
  }

  // ==================== 上游 ReadBookConfig 的静态侧（configStore / 设置快照 / 导出合并） ====================

  /**
   * 上游 lateinit var configStore: ReadStyleConfigStore（构造函数注入）。
   * 本端静态持有，由接入侧启动时调用 bindConfigStore 注入（等价于上游 init(configStore, readSettingsGateway)）。
   */
  private static configStoreRef: ReadStyleConfigStore | null = null;

  /**
   * 上游 readSettings.readStyleSelect / comicStyleSelect / shareLayout 的同步只读快照。
   * 上游是构造注入的 ReadSettingsGateway 同步属性；本端 gateway 是异步接口（见 domain/gateway/ReadSettingsGateway.ets），
   * 故由接入侧在启动与设置变更后调用 bindReadSettings 推一份快照进来，读取路径与上游一致（同步、无等待）。
   */
  private static readSettingsRef: ReadSettings | null = null;

  /** 上游 ReadSessionState.isComic（会话态，非设置项）；产品侧尚无该状态类，先由此承载。 */
  private static comicMode: boolean = false;

  /** 上游 init(configStore, readSettingsGateway) 的 configStore 部分 */
  static bindConfigStore(store: ReadStyleConfigStore): void {
    ReadBookConfig.configStoreRef = store;
  }

  /** 上游 readSettings 同步快照的注入点（见 readSettingsRef 注释） */
  static bindReadSettings(settings: ReadSettings): void {
    ReadBookConfig.readSettingsRef = settings;
  }

  /** 上游 ReadSessionState.isComic 的写入点（阅读器打开漫画/文本时设置） */
  static setComicMode(isComic: boolean): void {
    ReadBookConfig.comicMode = isComic;
  }

  /** 上游 val config 的 configStore 依赖：未注入时直接抛错，避免静默读到空配置 */
  private static requireConfigStore(): ReadStyleConfigStore {
    const store: ReadStyleConfigStore | null = ReadBookConfig.configStoreRef;
    if (store === null) {
      throw new Error('ReadBookConfig: configStore 未注入，接入侧需先调用 bindConfigStore');
    }
    return store;
  }

  /** 上游 val shareConfig: Config get() = configStore.shareConfig */
  static shareConfig(): ReadBookConfig {
    return ReadBookConfig.requireConfigStore().shareConfigSnapshot();
  }

  /** 上游 val shareLayout get() = readSettings.shareLayout */
  static shareLayout(): boolean {
    const settings: ReadSettings | null = ReadBookConfig.readSettingsRef;
    return settings === null ? false : settings.shareLayout;
  }

  /** 上游 val readStyleSelect get() = readSettings.readStyleSelect */
  static readStyleSelect(): number {
    const settings: ReadSettings | null = ReadBookConfig.readSettingsRef;
    return settings === null ? 0 : settings.readStyleSelect;
  }

  /** 上游 val comicStyleSelect get() = readSettings.comicStyleSelect */
  static comicStyleSelect(): number {
    const settings: ReadSettings | null = ReadBookConfig.readSettingsRef;
    return settings === null ? 0 : settings.comicStyleSelect;
  }

  /** 上游 val styleSelect get() = if (ReadSessionState.isComic) comicStyleSelect else readStyleSelect */
  static styleSelect(): number {
    return ReadBookConfig.comicMode ? ReadBookConfig.comicStyleSelect() : ReadBookConfig.readStyleSelect();
  }

  /** 上游 var durConfig: Config（读：configStore.configAt(styleSelect)） */
  static durConfig(): ReadBookConfig {
    return ReadBookConfig.requireConfigStore().configAt(ReadBookConfig.styleSelect());
  }

  /** 上游 var durConfig: Config（写：configStore.replaceConfigAt(styleSelect, value, alsoShare = shareLayout)） */
  static setDurConfig(value: ReadBookConfig): void {
    ReadBookConfig.requireConfigStore()
      .replaceConfigAt(ReadBookConfig.styleSelect(), value, ReadBookConfig.shareLayout());
  }

  /**
   * 上游 fun getExportConfig(): Config —— 导出前把共享排版那份的排版项并进来。
   * 共享排版关闭时导出「当前样式」；开启时导出「当前样式的背景 + 共享那份的排版」，故只覆盖排版项。
   * 上游 copy(highlightRules = arrayListOf()) 表示导出的配置不带高亮规则。
   */
  static getExportConfig(): ReadBookConfig {
    const current: ReadBookConfig = ReadBookConfig.durConfig();
    const exportConfig: ReadBookConfig = ReadBookConfig.copyOf(current);
    exportConfig.highlightRules = [];
    if (!ReadBookConfig.shareLayout()) {
      return exportConfig;
    }
    const shared: ReadBookConfig = ReadBookConfig.shareConfig();
    exportConfig.textFont = shared.textFont;
    exportConfig.titleFont = shared.titleFont;
    exportConfig.headerFont = shared.headerFont;
    exportConfig.footerFont = shared.footerFont;
    exportConfig.headerFontSize = shared.headerFontSize;
    exportConfig.footerFontSize = shared.footerFontSize;
    exportConfig.applyHeaderStyle = shared.applyHeaderStyle;
    exportConfig.textBold = shared.textBold;
    exportConfig.textSize = shared.textSize;
    exportConfig.letterSpacing = shared.letterSpacing;
    exportConfig.lineSpacingExtra = shared.lineSpacingExtra;
    exportConfig.paragraphSpacing = shared.paragraphSpacing;
    exportConfig.titleMode = shared.titleMode;
    exportConfig.titleSize = shared.titleSize;
    exportConfig.titleSizeRelative = shared.titleSizeRelative;
    exportConfig.titleTopSpacing = shared.titleTopSpacing;
    exportConfig.titleBottomSpacing = shared.titleBottomSpacing;
    exportConfig.titleColor = shared.titleColor;
    exportConfig.titleColorNight = shared.titleColorNight;
    exportConfig.paddingBottom = shared.paddingBottom;
    exportConfig.paddingLeft = shared.paddingLeft;
    exportConfig.paddingRight = shared.paddingRight;
    exportConfig.paddingTop = shared.paddingTop;
    exportConfig.headerPaddingBottom = shared.headerPaddingBottom;
    exportConfig.headerPaddingLeft = shared.headerPaddingLeft;
    exportConfig.headerPaddingRight = shared.headerPaddingRight;
    exportConfig.headerPaddingTop = shared.headerPaddingTop;
    exportConfig.footerPaddingBottom = shared.footerPaddingBottom;
    exportConfig.footerPaddingLeft = shared.footerPaddingLeft;
    exportConfig.footerPaddingRight = shared.footerPaddingRight;
    exportConfig.footerPaddingTop = shared.footerPaddingTop;
    exportConfig.showHeaderLine = shared.showHeaderLine;
    exportConfig.showFooterLine = shared.showFooterLine;
    exportConfig.tipHeaderLeft = shared.tipHeaderLeft;
    exportConfig.tipHeaderMiddle = shared.tipHeaderMiddle;
    exportConfig.tipHeaderRight = shared.tipHeaderRight;
    exportConfig.tipFooterLeft = shared.tipFooterLeft;
    exportConfig.tipFooterMiddle = shared.tipFooterMiddle;
    exportConfig.tipFooterRight = shared.tipFooterRight;
    exportConfig.tipHeaderColor = shared.tipHeaderColor;
    exportConfig.tipHeaderColorNight = shared.tipHeaderColorNight;
    exportConfig.tipFooterColor = shared.tipFooterColor;
    exportConfig.tipFooterColorNight = shared.tipFooterColorNight;
    exportConfig.headerMode = shared.headerMode;
    exportConfig.footerMode = shared.footerMode;
    exportConfig.textItalic = shared.textItalic;
    exportConfig.textShadow = shared.textShadow;
    exportConfig.shadowRadius = shared.shadowRadius;
    exportConfig.shadowDx = shared.shadowDx;
    exportConfig.shadowDy = shared.shadowDy;
    exportConfig.titleBold = shared.titleBold;
    exportConfig.titleLineSpacingExtra = shared.titleLineSpacingExtra;
    exportConfig.titleLineSpacingSub = shared.titleLineSpacingSub;
    exportConfig.titleSegType = shared.titleSegType;
    exportConfig.titleSegScaling = shared.titleSegScaling;
    exportConfig.titleSegDistance = shared.titleSegDistance;
    exportConfig.titleSegFlag = shared.titleSegFlag;
    exportConfig.paragraphIndent = shared.paragraphIndent;
    exportConfig.underline = shared.underline;
    exportConfig.underlineHeight = shared.underlineHeight;
    exportConfig.underlinePadding = shared.underlinePadding;
    exportConfig.dottedLine = shared.dottedLine;
    exportConfig.dottedBase = shared.dottedBase;
    exportConfig.dottedRatio = shared.dottedRatio;
    exportConfig.bgAlpha = shared.bgAlpha;
    return exportConfig;
  }

  // ==================== 模式判据（上游 ReadStyleResolver） ====================

  /**
   * 上游 ReadStyleResolver.isNightTheme() = ReadSessionState.isDarkThemeOverride ?: isNightThemeCompat。
   * TODO(接入): 产品侧还没有 ReadSessionState（全局夜间/墨水屏会话态），两项判据先恒为 false；
   * 落地后此处改为读会话态，withCur* 的三态分支即随之生效（当前恒走 day 分支）。
   */
  static isNightTheme(): boolean {
    return false;
  }

  /** 上游 isEInkModeCompat（同上，等 ReadSessionState 落地） */
  static isEInkMode(): boolean {
    return false;
  }

  /** 上游 Int.hexString：ARGB 整数 -> 小写 8 位十六进制（含 #），与上游 '#' + hexString 结果一致 */
  static hexColor(color: number): string {
    const hex: string = (color >>> 0).toString(16);
    let padded: string = hex;
    while (padded.length < 8) {
      padded = '0' + padded;
    }
    return '#' + padded;
  }

  // ==================== withCur* 助手（上游按当前模式写值） ====================
  // 说明：上游用 currentModeValue(eInk, night, day) / nightThemeValue(night, day) 做三态/两态选择，
  // 本端没有函数式默认参数，改为在同一处按 isEInkMode() / isNightTheme() 顺序判定，分支与上游逐一对应。

  /** 上游 fun withCurTextColor(color: Int): Config —— EInk -> textColorEInk，夜间 -> textColorNight，白天 -> textColor */
  withCurTextColor(color: number): ReadBookConfig {
    const next: ReadBookConfig = ReadBookConfig.copyOf(this);
    const hex: string = ReadBookConfig.hexColor(color);
    if (ReadBookConfig.isEInkMode()) {
      next.textColorEInk = hex;
    } else if (ReadBookConfig.isNightTheme()) {
      next.textColorNight = hex;
    } else {
      next.textColor = hex;
    }
    return next;
  }

  /** 上游 fun withCurTextAccentColor(color: Int): Config */
  withCurTextAccentColor(color: number): ReadBookConfig {
    const next: ReadBookConfig = ReadBookConfig.copyOf(this);
    const hex: string = ReadBookConfig.hexColor(color);
    if (ReadBookConfig.isEInkMode()) {
      next.textAccentColorEInk = hex;
    } else if (ReadBookConfig.isNightTheme()) {
      next.textAccentColorNight = hex;
    } else {
      next.textAccentColor = hex;
    }
    return next;
  }

  /** 上游 fun withCurShadowColor(color: Int): Config —— 两态（nightThemeValue）：夜间 -> shadowColorN，白天 -> shadowColor */
  withCurShadowColor(color: number): ReadBookConfig {
    const next: ReadBookConfig = ReadBookConfig.copyOf(this);
    const hex: string = ReadBookConfig.hexColor(color);
    if (ReadBookConfig.isNightTheme()) {
      next.shadowColorN = hex;
    } else {
      next.shadowColor = hex;
    }
    return next;
  }

  /** 上游 fun withCurUnderlineColor(bg: Int): Config —— 两态：夜间 -> underlineColorNight，白天 -> underlineColor */
  withCurUnderlineColor(bg: number): ReadBookConfig {
    const next: ReadBookConfig = ReadBookConfig.copyOf(this);
    const hex: string = ReadBookConfig.hexColor(bg);
    if (ReadBookConfig.isNightTheme()) {
      next.underlineColorNight = hex;
    } else {
      next.underlineColor = hex;
    }
    return next;
  }

  /** 上游 fun withCurStatusIconDark(isDark: Boolean): Config */
  withCurStatusIconDark(isDark: boolean): ReadBookConfig {
    const next: ReadBookConfig = ReadBookConfig.copyOf(this);
    if (ReadBookConfig.isEInkMode()) {
      next.darkStatusIconEInk = isDark;
    } else if (ReadBookConfig.isNightTheme()) {
      next.darkStatusIconNight = isDark;
    } else {
      next.darkStatusIcon = isDark;
    }
    return next;
  }

  /** 上游 fun withCurPageAnim(anim: Int): Config —— EInk -> pageAnimEInk，夜间/白天都写 pageAnim（上游同一字段） */
  withCurPageAnim(anim: number): ReadBookConfig {
    const next: ReadBookConfig = ReadBookConfig.copyOf(this);
    if (ReadBookConfig.isEInkMode()) {
      next.pageAnimEInk = anim;
    } else {
      next.pageAnim = anim;
    }
    return next;
  }

  /** 上游 fun withPageAnimSpeed(speed: Int): Config —— 翻页速度挡位不随日夜/墨水屏分叉，直接写单一字段 */
  withPageAnimSpeed(speed: number): ReadBookConfig {
    const next: ReadBookConfig = ReadBookConfig.copyOf(this);
    next.pageAnimSpeed = speed;
    return next;
  }

  /**
   * 上游 fun withCurBg(bgType: Int, bg: String): Config = ReadStyleResolver.withCurrentBackground(this, bgType, bg)
   * 三态分支与上游一致：EInk -> bgTypeEInk/bgStrEInk，夜间 -> bgTypeNight/bgStrNight，白天 -> bgType/bgStr。
   */
  withCurBg(bgType: number, bg: string): ReadBookConfig {
    const next: ReadBookConfig = ReadBookConfig.copyOf(this);
    if (ReadBookConfig.isEInkMode()) {
      next.bgTypeEInk = bgType;
      next.bgStrEInk = bg;
    } else if (ReadBookConfig.isNightTheme()) {
      next.bgTypeNight = bgType;
      next.bgStrNight = bg;
    } else {
      next.bgType = bgType;
      next.bgStr = bg;
    }
    return next;
  }
}
