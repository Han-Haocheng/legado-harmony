import { ReadTheme } from '../../common/Constants';

/**
 * 主题 token 层（视图侧取颜色的唯一入口）。
 *
 * 要解决的问题：颜色写死在页面里 → 主题槽位（ThemeSettings 的 12 槽 + ColorScheme 预设）存了也不生效。
 * 本文件只做「取值层」：把散落在页面里的硬编码色收成语义槽位，页面从 tokens() 取。
 *
 * 槽位命名对齐 @ohos.arkui.theme 的 ThemeToken 语义族（子集）：background* / font* / icon* / comp* / brand。
 * 文档里没有的、本工程确实要用的语义色用 EXT 标注，不冒充标准槽位。
 *
 * 三套预设与 common/Constants.ReadTheme 一一对应（亮色 / 暗色 / 护眼），
 * **默认值 = 替换前的硬编码值**（来源：view/Theme.ets 的三套色板 + 各页散落语义色），因此替换后视觉不变。
 *
 * 刻意不做的事（留后续卡）：
 *   1) 不调用 @ohos.arkui.theme 的 setDefaultTheme —— 会与系统主题（深色模式跟随）打架；
 *      本层只提供普通色串，接入系统 Theme 需单独立卡并做设备点检。
 *   2) 不做主题槽位（ThemeSettings 12 槽 / ColorScheme 47 角色）到 token 的映射写盘；
 *      现在 tokensOf() 由 ReadTheme 决定，槽位参与渲染的那张卡再把这里改成「读槽位、缺失回落预设」。
 *   3) 不改圆角/字号调用点（本批只换颜色），只把现值登记成常量，供后续批替换时有据可依。
 */

/** 圆角现值（替换前散落在 view/** 与 bookshelf 的 borderRadius 字面量：4/8/10/12/14/15/18/20/24） */
export class ThemeRadius {
  static readonly XS: number = 4;
  static readonly SM: number = 8;
  static readonly MD: number = 12;
  static readonly LG: number = 14;
  static readonly XL: number = 18;
  static readonly SHEET: number = 20;
  static readonly XXL: number = 24;
}

/**
 * 一套预设的全部颜色槽位。字段全部给默认值（= 亮色），规避 ArkTS 空值判断；
 * 实例只由 ThemeTokens 构造，页面不要自己 new。
 */
export class ThemeColorSlots {
  /** background*：页面底 / 面板底 / 次级面 / 强调底 */
  backgroundPrimary: string = '#F5F5F3';
  backgroundSecondary: string = '#FFFFFF';
  backgroundTertiary: string = '#FFFFFF';
  backgroundEmphasized: string = '#C0633F';

  /** font*：正文 / 次要 / 三级 / 四级 / 强调 / 反白 / 反白强调 */
  fontPrimary: string = '#1B1B1B';
  fontSecondary: string = '#8A8A8A';
  fontTertiary: string = '#8A8A8A';
  fontFourth: string = '#8A8A8A';
  fontEmphasized: string = '#C0633F';
  fontOnPrimary: string = '#FFFFFF';
  fontOnEmphasized: string = '#FFFFFF';
  /** EXT：告警 / 停用（ArkUI ThemeToken 文档未单列，语义上归 font 族） */
  fontWarning: string = '#D33A3A';
  fontDisabled: string = '#D8D5D0';

  /** icon*：图标主色 / 次色 / 强调色 */
  iconPrimary: string = '#1B1B1B';
  iconSecondary: string = '#8A8A8A';
  iconEmphasized: string = '#C0633F';

  /** comp*：组件底 / 组件次级底 / 分隔线 / 组件强调 / 聚焦强调 */
  compBackgroundPrimary: string = '#FFFFFF';
  compBackgroundSecondary: string = '#F5F5F3';
  compDivider: string = '#1A000000';
  compEmphasized: string = '#C0633F';
  compEmphasizedFocused: string = '#C0633F';

  /** 品牌与状态色 */
  brand: string = '#C0633F';
  warning: string = '#D33A3A';
  alert: string = '#D33A3A';
  confirm: string = '#4C7A4C';

  /** EXT：遮罩与封面覆盖层（阅读页 HUD / 搜索页封面模糊层） */
  scrimThick: string = '#CC000000';
  coverOverlay: string = '#1A000000';
}

/** 一套预设 = 颜色 + 字号缩放 + 背景图路径（上游 AppBackground 的形参来自这里） */
export class ThemeTokenSet {
  readonly preset: number;
  readonly colors: ThemeColorSlots;
  /** 字号缩放倍数；1 = 现状（本批不接管 @StorageProp('appFontScale')） */
  readonly fontScale: number;
  /** 全局背景图路径；空串 = 无背景图（现状没有全局背景图，AppBackground 走 ThemeSettings 的两个路径字段） */
  readonly backgroundImage: string;

  constructor(preset: number, colors: ThemeColorSlots, fontScale: number, backgroundImage: string) {
    this.preset = preset;
    this.colors = colors;
    this.fontScale = fontScale;
    this.backgroundImage = backgroundImage;
  }

  /** 字号缩放：size(base) 返回按 fontScale 折算后的字号；fontScale=1 时与 base 相等 */
  size(base: number): number {
    return base * this.fontScale;
  }
}

/**
 * token 单例。
 *   ThemeTokens.tokens()          —— 按当前 AppStorage['readTheme'] 取（页面常态用法）
 *   ThemeTokens.tokensOf(theme)   —— 按显式 ReadTheme 取（页面自己有 theme 字段时用，避免两处口径打架）
 */
export class ThemeTokens {
  private static presetSets: Map<number, ThemeTokenSet> = new Map<number, ThemeTokenSet>();

  /** 当前主题号：AppStorage['readTheme']（MainNavigator 写入），缺省亮色 */
  static currentPreset(): number {
    const theme: number | undefined = AppStorage.get<number>('readTheme');
    return theme === undefined ? ReadTheme.LIGHT : theme;
  }

  static tokens(): ThemeTokenSet {
    return ThemeTokens.tokensOf(ThemeTokens.currentPreset());
  }

  static tokensOf(theme: number): ThemeTokenSet {
    const cached: ThemeTokenSet | undefined = ThemeTokens.presetSets.get(theme);
    if (cached !== undefined) {
      return cached;
    }
    const set: ThemeTokenSet = ThemeTokens.build(theme);
    ThemeTokens.presetSets.set(theme, set);
    return set;
  }

  private static build(theme: number): ThemeTokenSet {
    const colors: ThemeColorSlots = new ThemeColorSlots();
    if (theme === ReadTheme.DARK) {
      // 来源：view/Theme.ets AppTheme.colorsOf(DARK) + 各页夜间分支现值
      colors.backgroundPrimary = '#121212';
      colors.backgroundSecondary = '#1D1D1D';
      colors.backgroundTertiary = '#1D1D1D';
      colors.backgroundEmphasized = '#E0916A';
      colors.fontPrimary = '#E4E4E4';
      colors.fontSecondary = '#8C8C8C';
      colors.fontTertiary = '#8C8C8C';
      colors.fontFourth = '#8C8C8C';
      colors.fontEmphasized = '#E0916A';
      colors.iconPrimary = '#E4E4E4';
      colors.iconSecondary = '#8C8C8C';
      colors.iconEmphasized = '#E0916A';
      colors.compBackgroundPrimary = '#1D1D1D';
      colors.compBackgroundSecondary = '#121212';
      colors.compDivider = '#26FFFFFF';
      colors.compEmphasized = '#E0916A';
      colors.compEmphasizedFocused = '#E0916A';
      colors.brand = '#E0916A';
      colors.confirm = '#5C8C5C';
      // ShelfSearchView 原来按 ReadTheme.DARK 判的分支：暗色用 26 白，其余 1A 黑
      colors.coverOverlay = '#26FFFFFF';
      return new ThemeTokenSet(theme, colors, 1, '');
    }
    if (theme === ReadTheme.EYE) {
      // 来源：view/Theme.ets AppTheme.colorsOf(EYE)
      colors.backgroundPrimary = '#CCE8CF';
      colors.backgroundSecondary = '#DBEFDE';
      colors.backgroundTertiary = '#DBEFDE';
      colors.backgroundEmphasized = '#4C7A4C';
      colors.fontPrimary = '#2B3A2B';
      colors.fontSecondary = '#5F6E5F';
      colors.fontTertiary = '#5F6E5F';
      colors.fontFourth = '#5F6E5F';
      colors.fontEmphasized = '#4C7A4C';
      colors.iconPrimary = '#2B3A2B';
      colors.iconSecondary = '#5F6E5F';
      colors.iconEmphasized = '#4C7A4C';
      colors.compBackgroundPrimary = '#DBEFDE';
      colors.compBackgroundSecondary = '#CCE8CF';
      colors.compEmphasized = '#4C7A4C';
      colors.compEmphasizedFocused = '#4C7A4C';
      colors.brand = '#4C7A4C';
      colors.confirm = '#4C7A4C';
      colors.coverOverlay = '#1A000000';
      return new ThemeTokenSet(theme, colors, 1, '');
    }
    // LIGHT = 类字段默认值，不需要再赋值
    return new ThemeTokenSet(theme, colors, 1, '');
  }
}
