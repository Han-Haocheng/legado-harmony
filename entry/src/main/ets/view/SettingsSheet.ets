import { ReadBookConfig } from '../help/config/ReadBookConfig';
import { PageAnim } from '../constant/PageAnim';
import { ReadTheme } from '../common/Constants';
import { AppTheme, ThemeColors } from './Theme';
import { HosColors } from '../ui/theme/HosTokens';

/**
 * 阅读设置面板：按上游阅读菜单的分组，只接阅读器真正会消费的字段。
 *
 * 分组依据上游 `ui/book/read/sheet/ReadStyleSheet.kt`（GlobalThemePage：字号 / 翻页 / 背景与主题）
 * 与 `ui/book/read/sheet/TypographyPage.kt`（正文页：字体、颜色、间距；标题页：位置、字号、间距；
 * 页边距页：上下左右分开），合并成一张竖向滚动面板：
 *
 *   1 排版        字号、行距、段距、首行缩进；页边距分上/下/左/右
 *   2 背景与配色  模式（浅色/深色/护眼）、背景色、文字颜色（按当前模式写白天/夜间字段）
 *   3 章节标题    位置（居左/居中/隐藏）、字号（可切相对正文）、上下间距
 *   4 翻页与字重  翻页方式、字体粗细
 *
 * 刻意不接的（写进去也没有消费方，见交付说明）：页眉页脚 6 个 tip 及其颜色/分隔线/内边距、
 * 下划线、虚线、文字阴影、高亮规则、字体文件（textFont/titleFont/headerFont/footerFont）、
 * 字间距、斜体、背景图片（bgType）/透明度、EInk 三件套（bgStrEInk/textColorEInk/pageAnimEInk）、
 * 菜单图标与主题包列表这些 @Transient / 无渲染通道的字段。
 *
 * 两条硬约束：
 *   - ArkUI `@Prop` 深拷贝只保留数据字段、丢掉类原型，所以 `ReadBookConfig` 的访问器别名
 *     （fontSize/lineHeight/pagePadding/showChapterTitle）与实例方法
 *     （isTitleSizeRelative/resolvedTitleSizeSp）在这里一律读不到，只能按真实字段就地重算。
 *   - 每次修改都 `ReadBookConfig.copyOf` 出一份新实例交给父组件持久化，绝不原地改 @Prop 的字段。
 */

/** 翻页方式。取值取 constant/PageAnim.ets（与上游 constant/PageAnim.kt 逐项对应），顺序与上游菜单一致。 */
class AnimOption {
  readonly value: number;
  readonly label: string;

  constructor(value: number, label: string) {
    this.value = value;
    this.label = label;
  }
}

/** 配色预设。背景色与文字颜色共用一套结构，value 是 #RRGGBB。 */
class ColorPreset {
  readonly value: string;
  readonly label: string;

  constructor(value: string, label: string) {
    this.value = value;
    this.label = label;
  }
}

const THEME_VALUES: number[] = [ReadTheme.LIGHT, ReadTheme.DARK, ReadTheme.EYE];
const THEME_LABELS: string[] = ['浅色', '深色', '护眼'];

/** 上游 titleMode：0 居左 / 1 居中 / 2 隐藏 */
const TITLE_POSITION_VALUES: number[] = [0, 1, 2];
const TITLE_POSITION_LABELS: string[] = ['居左', '居中', '隐藏'];

/**
 * 上游 textBold：0 常规、1 粗体、2 细体，其余 100..900 是可变字重。
 * 上游默认 500（Medium），所以把 500 也列成一档，否则默认状态下四档都不高亮。
 */
const TEXT_WEIGHT_VALUES: number[] = [2, 0, 500, 1];
const TEXT_WEIGHT_LABELS: string[] = ['细体', '常规', '中粗', '粗体'];

const PAGE_ANIM_OPTIONS: AnimOption[] = [
  new AnimOption(PageAnim.coverPageAnim, '覆盖'),
  new AnimOption(PageAnim.slidePageAnim, '滑动'),
  new AnimOption(PageAnim.simulationPageAnim, '仿真'),
  new AnimOption(PageAnim.scrollPageAnim, '滚动'),
  new AnimOption(PageAnim.fadePageAnim, '淡入淡出'),
  new AnimOption(PageAnim.noAnim, '无动画'),
  new AnimOption(PageAnim.iosCurlPageAnim, 'iOS 卷曲'),
  new AnimOption(PageAnim.googleCurlPageAnim, '谷歌卷曲'),
  new AnimOption(PageAnim.parallaxPageAnim, '视差')
];

function pageAnimLabels(): string[] {
  const labels: string[] = [];
  for (let i = 0; i < PAGE_ANIM_OPTIONS.length; i++) {
    labels.push(PAGE_ANIM_OPTIONS[i].label);
  }
  return labels;
}

const PAGE_ANIM_LABELS: string[] = pageAnimLabels();

const BG_PRESETS_DAY: ColorPreset[] = [
  new ColorPreset('#F5F5F3', '纸白'),
  new ColorPreset('#EEEEEE', '浅灰'),
  new ColorPreset('#EEE8D5', '米黄'),
  new ColorPreset('#CCE8CF', '护眼绿'),
  new ColorPreset('#DCE3EA', '蓝灰'),
  new ColorPreset('#E8E3DA', '牛皮纸')
];

const BG_PRESETS_NIGHT: ColorPreset[] = [
  new ColorPreset('#000000', '纯黑'),
  new ColorPreset('#121212', '深灰'),
  new ColorPreset('#1E1E1E', '炭灰'),
  new ColorPreset('#1A1B26', '深蓝'),
  new ColorPreset('#10221C', '墨绿')
];

const TEXT_PRESETS_DAY: ColorPreset[] = [
  new ColorPreset('#3E3D3B', '墨灰'),
  new ColorPreset('#000000', '纯黑'),
  new ColorPreset('#2B3A2B', '深绿'),
  new ColorPreset('#5C4B37', '深棕'),
  new ColorPreset('#13386B', '藏蓝')
];

const TEXT_PRESETS_NIGHT: ColorPreset[] = [
  new ColorPreset('#ADADAD', '浅灰'),
  new ColorPreset('#E4E4E4', '冷白'),
  new ColorPreset('#8C8C8C', '中灰'),
  new ColorPreset('#BFCBAD', '豆绿'),
  new ColorPreset('#C9A86A', '暖黄')
];

// ---- kind 常量：@Builder 只收稳定的数值 kind，读写分派放在普通方法里 ----
// 原因：ArkUI 的 @Builder 按值传参，把回调函数塞进 @Builder 参数既难读也没有更新语义。

const SLIDER_TEXT_SIZE: number = 0;
const SLIDER_LINE_SPACING: number = 1;
const SLIDER_PARAGRAPH_SPACING: number = 2;
const SLIDER_INDENT: number = 3;
const SLIDER_PADDING_TOP: number = 4;
const SLIDER_PADDING_BOTTOM: number = 5;
const SLIDER_PADDING_LEFT: number = 6;
const SLIDER_PADDING_RIGHT: number = 7;
const SLIDER_TITLE_SIZE: number = 8;
const SLIDER_TITLE_TOP: number = 9;
const SLIDER_TITLE_BOTTOM: number = 10;
const SLIDER_BG_ALPHA: number = 11;

const CHIP_THEME: number = 0;
const CHIP_TITLE_POSITION: number = 1;
const CHIP_PAGE_ANIM: number = 2;
const CHIP_TEXT_WEIGHT: number = 3;

const SWATCH_BG: number = 0;
const SWATCH_TEXT: number = 1;

@Component
export struct SettingsSheet {
  @Prop config: ReadBookConfig;
  onChange: (config: ReadBookConfig) => void = () => {};
  onClose: () => void = () => {};

  // ---------------------------------------------------------------- 基础

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.config.theme);
  }

  private isNight(): boolean {
    return this.config.theme === ReadTheme.DARK;
  }

  private modeLabel(): string {
    if (this.config.theme === ReadTheme.DARK) {
      return '深色';
    }
    if (this.config.theme === ReadTheme.EYE) {
      return '护眼';
    }
    return '浅色';
  }

  private commit(next: ReadBookConfig): void {
    this.config = next;
    this.onChange(next);
  }

  /** 上游 Config.isTitleSizeRelative()：null 表示按旧值自动识别，< 8 视为相对偏移。 */
  private isTitleSizeRelative(): boolean {
    const relative: boolean | null = this.config.titleSizeRelative;
    if (relative === null) {
      return this.config.titleSize < 8;
    }
    return relative;
  }

  /** 上游 Config.resolvedTitleSizeSp()：相对模式 = 正文字号 + 偏移。 */
  private resolvedTitleSizeSp(): number {
    const size: number = this.isTitleSizeRelative()
      ? this.config.textSize + this.config.titleSize
      : this.config.titleSize;
    return Math.max(size, 1);
  }

  /** 首行缩进存的是全角空格串（上游 paragraphIndentCount = paragraphIndent.length）。 */
  private indentCount(): number {
    const indent: string = this.config.paragraphIndent;
    return typeof indent === 'string' ? indent.length : 0;
  }

  // ---------------------------------------------------------------- 滑杆

  private sliderLabel(kind: number): string {
    if (kind === SLIDER_TEXT_SIZE) {
      return '字号';
    }
    if (kind === SLIDER_LINE_SPACING) {
      return '行距';
    }
    if (kind === SLIDER_PARAGRAPH_SPACING) {
      return '段距';
    }
    if (kind === SLIDER_INDENT) {
      return '首行缩进';
    }
    if (kind === SLIDER_PADDING_TOP) {
      return '上边距';
    }
    if (kind === SLIDER_PADDING_BOTTOM) {
      return '下边距';
    }
    if (kind === SLIDER_PADDING_LEFT) {
      return '左边距';
    }
    if (kind === SLIDER_PADDING_RIGHT) {
      return '右边距';
    }
    if (kind === SLIDER_TITLE_SIZE) {
      return this.isTitleSizeRelative() ? '标题字号（相对正文）' : '标题字号';
    }
    if (kind === SLIDER_TITLE_TOP) {
      return '标题上间距';
    }
    if (kind === SLIDER_BG_ALPHA) {
      return '背景不透明度';
    }
    return '标题下间距';
  }

  private sliderValue(kind: number): number {
    if (kind === SLIDER_TEXT_SIZE) {
      return this.config.textSize;
    }
    if (kind === SLIDER_LINE_SPACING) {
      return this.config.lineSpacingExtra / 10;
    }
    if (kind === SLIDER_PARAGRAPH_SPACING) {
      return this.config.paragraphSpacing;
    }
    if (kind === SLIDER_INDENT) {
      return this.indentCount();
    }
    if (kind === SLIDER_PADDING_TOP) {
      return this.config.paddingTop;
    }
    if (kind === SLIDER_PADDING_BOTTOM) {
      return this.config.paddingBottom;
    }
    if (kind === SLIDER_PADDING_LEFT) {
      return this.config.paddingLeft;
    }
    if (kind === SLIDER_PADDING_RIGHT) {
      return this.config.paddingRight;
    }
    if (kind === SLIDER_TITLE_SIZE) {
      return this.config.titleSize;
    }
    if (kind === SLIDER_TITLE_TOP) {
      return this.config.titleTopSpacing;
    }
    if (kind === SLIDER_BG_ALPHA) {
      return this.config.bgAlpha;
    }
    return this.config.titleBottomSpacing;
  }

  private sliderMin(kind: number): number {
    if (kind === SLIDER_TEXT_SIZE) {
      return 5;
    }
    if (kind === SLIDER_LINE_SPACING) {
      return 1;
    }
    if (kind === SLIDER_TITLE_SIZE) {
      return this.isTitleSizeRelative() ? 0 : 1;
    }
    return 0;
  }

  private sliderMax(kind: number): number {
    if (kind === SLIDER_TEXT_SIZE) {
      // 上游 GlobalThemePage 的字号滑杆就是 5f..50f
      return 50;
    }
    if (kind === SLIDER_LINE_SPACING) {
      return 2.6;
    }
    if (kind === SLIDER_PARAGRAPH_SPACING) {
      // 上游段距滑杆 0..20（渲染侧 = 行高 * paragraphSpacing / 10）
      return 20;
    }
    if (kind === SLIDER_INDENT) {
      return 4;
    }
    if (kind === SLIDER_TITLE_SIZE) {
      return this.isTitleSizeRelative() ? 24 : 40;
    }
    if (kind === SLIDER_BG_ALPHA) {
      // 上游 bgAlpha 是 0..100 的百分比，不是 0..255
      return 100;
    }
    return 60;
  }

  private sliderStep(kind: number): number {
    if (kind === SLIDER_LINE_SPACING) {
      return 0.1;
    }
    return 1;
  }

  private sliderText(kind: number): string {
    const value: number = this.sliderValue(kind);
    if (kind === SLIDER_LINE_SPACING) {
      return value.toFixed(1) + ' 倍';
    }
    if (kind === SLIDER_PARAGRAPH_SPACING) {
      return (value / 10).toFixed(1) + ' 行';
    }
    if (kind === SLIDER_INDENT) {
      return Math.round(value).toString() + ' 字';
    }
    if (kind === SLIDER_TITLE_SIZE) {
      const size: number = Math.round(value);
      return this.isTitleSizeRelative() ? '+' + size.toString() + 'sp' : size.toString() + 'sp';
    }
    if (kind === SLIDER_BG_ALPHA) {
      return Math.round(value).toString() + '%';
    }
    return Math.round(value).toString();
  }

  private applySlider(kind: number, value: number): void {
    if (kind === SLIDER_TEXT_SIZE) {
      this.updateTextSize(Math.round(value));
      return;
    }
    if (kind === SLIDER_LINE_SPACING) {
      // 上游把行距存成 1/10 倍数（12 = 1.2 倍），滑杆按倍数走，写入前 ×10
      this.updateLineSpacing(Math.round(value * 10));
      return;
    }
    if (kind === SLIDER_PARAGRAPH_SPACING) {
      this.updateParagraphSpacing(Math.round(value));
      return;
    }
    if (kind === SLIDER_INDENT) {
      this.updateIndent(Math.round(value));
      return;
    }
    if (kind === SLIDER_TITLE_SIZE) {
      this.updateTitleSize(Math.round(value));
      return;
    }
    if (kind === SLIDER_BG_ALPHA) {
      this.updateBgAlpha(Math.round(value));
      return;
    }
    this.updateSpacing(kind, Math.round(value));
  }

  /** 背景不透明度：上游 ReadBookConfig.bgAlpha（0..100 百分比），渲染侧 readerBackgroundAlpha 折算。 */
  private updateBgAlpha(percent: number): void {
    if (percent === this.config.bgAlpha) {
      return;
    }
    const next: ReadBookConfig = ReadBookConfig.copyOf(this.config);
    next.bgAlpha = percent;
    this.commit(next);
  }

  private updateTextSize(size: number): void {
    if (size === this.config.textSize) {
      return;
    }
    const next: ReadBookConfig = ReadBookConfig.copyOf(this.config);
    next.textSize = size;
    this.commit(next);
  }

  private updateLineSpacing(tenths: number): void {
    if (tenths === this.config.lineSpacingExtra) {
      return;
    }
    const next: ReadBookConfig = ReadBookConfig.copyOf(this.config);
    next.lineSpacingExtra = tenths;
    this.commit(next);
  }

  private updateParagraphSpacing(tenths: number): void {
    if (tenths === this.config.paragraphSpacing) {
      return;
    }
    const next: ReadBookConfig = ReadBookConfig.copyOf(this.config);
    next.paragraphSpacing = tenths;
    this.commit(next);
  }

  private updateIndent(count: number): void {
    if (count === this.indentCount()) {
      return;
    }
    // 与上游 ConfigUpdate.ParagraphIndent 同口径：缩进就是 n 个全角空格，0 表示不缩进
    let indent: string = '';
    for (let i = 0; i < count; i++) {
      indent += '\u3000';
    }
    const next: ReadBookConfig = ReadBookConfig.copyOf(this.config);
    next.paragraphIndent = indent;
    this.commit(next);
  }

  /** 页边距四边与标题上下间距共用：都是同一种「整数字段 + 线性滑杆」。 */
  private updateSpacing(kind: number, value: number): void {
    if (value === this.spacingOf(kind)) {
      return;
    }
    const next: ReadBookConfig = ReadBookConfig.copyOf(this.config);
    if (kind === SLIDER_PADDING_TOP) {
      next.paddingTop = value;
    } else if (kind === SLIDER_PADDING_BOTTOM) {
      next.paddingBottom = value;
    } else if (kind === SLIDER_PADDING_LEFT) {
      next.paddingLeft = value;
    } else if (kind === SLIDER_PADDING_RIGHT) {
      next.paddingRight = value;
    } else if (kind === SLIDER_TITLE_TOP) {
      next.titleTopSpacing = value;
    } else {
      next.titleBottomSpacing = value;
    }
    this.commit(next);
  }

  private spacingOf(kind: number): number {
    if (kind === SLIDER_PADDING_TOP) {
      return this.config.paddingTop;
    }
    if (kind === SLIDER_PADDING_BOTTOM) {
      return this.config.paddingBottom;
    }
    if (kind === SLIDER_PADDING_LEFT) {
      return this.config.paddingLeft;
    }
    if (kind === SLIDER_PADDING_RIGHT) {
      return this.config.paddingRight;
    }
    if (kind === SLIDER_TITLE_TOP) {
      return this.config.titleTopSpacing;
    }
    return this.config.titleBottomSpacing;
  }

  /**
   * 上游 ConfigUpdate.TitleSize 会把当时的模式固化成显式 titleSizeRelative：
   * 只拖字号不应该让「相对 / 绝对」来回翻转，所以这里沿用这个语义（按旧值判定后再写）。
   */
  private updateTitleSize(size: number): void {
    if (size === this.config.titleSize) {
      return;
    }
    const relative: boolean = this.isTitleSizeRelative();
    const next: ReadBookConfig = ReadBookConfig.copyOf(this.config);
    next.titleSize = size;
    next.titleSizeRelative = relative;
    this.commit(next);
  }

  private setTitleSizeRelative(isOn: boolean): void {
    if (isOn === this.isTitleSizeRelative()) {
      return;
    }
    const resolved: number = this.resolvedTitleSizeSp();
    const next: ReadBookConfig = ReadBookConfig.copyOf(this.config);
    next.titleSizeRelative = isOn;
    if (isOn) {
      next.titleSize = Math.max(0, Math.min(24, resolved - next.textSize));
    } else {
      next.titleSize = Math.max(1, Math.min(40, resolved));
    }
    this.commit(next);
  }

  // ---------------------------------------------------------------- 选项卡

  private chipLabels(kind: number): string[] {
    if (kind === CHIP_THEME) {
      return THEME_LABELS;
    }
    if (kind === CHIP_TITLE_POSITION) {
      return TITLE_POSITION_LABELS;
    }
    if (kind === CHIP_TEXT_WEIGHT) {
      return TEXT_WEIGHT_LABELS;
    }
    return PAGE_ANIM_LABELS;
  }

  private chipSelectedIndex(kind: number): number {
    if (kind === CHIP_THEME) {
      return this.indexOfValue(THEME_VALUES, this.config.theme);
    }
    if (kind === CHIP_TITLE_POSITION) {
      return this.indexOfValue(TITLE_POSITION_VALUES, this.config.titleMode);
    }
    if (kind === CHIP_TEXT_WEIGHT) {
      return this.indexOfValue(TEXT_WEIGHT_VALUES, this.config.textBold);
    }
    for (let i = 0; i < PAGE_ANIM_OPTIONS.length; i++) {
      if (PAGE_ANIM_OPTIONS[i].value === this.config.pageAnim) {
        return i;
      }
    }
    return -1;
  }

  private indexOfValue(values: number[], value: number): number {
    for (let i = 0; i < values.length; i++) {
      if (values[i] === value) {
        return i;
      }
    }
    return -1;
  }

  private applyChip(kind: number, index: number): void {
    if (kind === CHIP_THEME) {
      this.setTheme(THEME_VALUES[index]);
      return;
    }
    if (kind === CHIP_TITLE_POSITION) {
      this.setTitleMode(TITLE_POSITION_VALUES[index]);
      return;
    }
    if (kind === CHIP_TEXT_WEIGHT) {
      this.setTextBold(TEXT_WEIGHT_VALUES[index]);
      return;
    }
    this.setPageAnim(PAGE_ANIM_OPTIONS[index].value);
  }

  private setTheme(theme: number): void {
    if (theme === this.config.theme) {
      return;
    }
    const next: ReadBookConfig = ReadBookConfig.copyOf(this.config);
    next.theme = theme;
    this.commit(next);
  }

  private setTitleMode(mode: number): void {
    if (mode === this.config.titleMode) {
      return;
    }
    const next: ReadBookConfig = ReadBookConfig.copyOf(this.config);
    next.titleMode = mode;
    this.commit(next);
  }

  private setTextBold(weight: number): void {
    if (weight === this.config.textBold) {
      return;
    }
    const next: ReadBookConfig = ReadBookConfig.copyOf(this.config);
    next.textBold = weight;
    this.commit(next);
  }

  private setPageAnim(anim: number): void {
    if (anim === this.config.pageAnim) {
      return;
    }
    const next: ReadBookConfig = ReadBookConfig.copyOf(this.config);
    next.pageAnim = anim;
    this.commit(next);
  }

  // ---------------------------------------------------------------- 配色

  private presetList(kind: number): ColorPreset[] {
    if (kind === SWATCH_BG) {
      return this.isNight() ? BG_PRESETS_NIGHT : BG_PRESETS_DAY;
    }
    return this.isNight() ? TEXT_PRESETS_NIGHT : TEXT_PRESETS_DAY;
  }

  /** 当前模式下的生效值：白天 / 护眼读 bgStr、textColor，夜间读 bgStrNight、textColorNight。 */
  private currentColor(kind: number): string {
    const value: string = kind === SWATCH_BG
      ? (this.isNight() ? this.config.bgStrNight : this.config.bgStr)
      : (this.isNight() ? this.config.textColorNight : this.config.textColor);
    // 老版本存下的 JSON 里可能还没有这一对颜色字段，取不到就当没选中
    return typeof value === 'string' ? value : '';
  }

  private presetSelectedIndex(kind: number): number {
    const current: string = this.currentColor(kind).toLowerCase();
    const list: ColorPreset[] = this.presetList(kind);
    for (let i = 0; i < list.length; i++) {
      if (list[i].value.toLowerCase() === current) {
        return i;
      }
    }
    return -1;
  }

  private applyPreset(kind: number, index: number): void {
    const list: ColorPreset[] = this.presetList(kind);
    if (index < 0 || index >= list.length) {
      return;
    }
    const hex: string = list[index].value;
    const next: ReadBookConfig = ReadBookConfig.copyOf(this.config);
    if (kind === SWATCH_BG) {
      if (this.isNight()) {
        next.bgStrNight = hex;
      } else {
        next.bgStr = hex;
      }
    } else {
      if (this.isNight()) {
        next.textColorNight = hex;
      } else {
        next.textColor = hex;
      }
    }
    this.commit(next);
  }

  // ---------------------------------------------------------------- 无障碍名称

  private chipAccessibility(kind: number, label: string, index: number): string {
    let prefix: string = '翻页方式';
    if (kind === CHIP_THEME) {
      prefix = '阅读模式';
    } else if (kind === CHIP_TITLE_POSITION) {
      prefix = '章节标题位置';
    } else if (kind === CHIP_TEXT_WEIGHT) {
      prefix = '字体粗细';
    }
    return this.chipSelectedIndex(kind) === index ? prefix + label + '，已选中' : prefix + label;
  }

  private swatchAccessibility(kind: number, preset: ColorPreset, index: number): string {
    const prefix: string = kind === SWATCH_BG ? '背景色' : '文字颜色';
    return this.presetSelectedIndex(kind) === index
      ? prefix + preset.label + '，已选中'
      : prefix + preset.label;
  }

  // ---------------------------------------------------------------- UI

  @Builder
  sectionTitle(title: string) {
    Text(title)
      .width('100%')
      .fontSize(12)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.colors().subText)
      .padding({ left: 16, right: 16, top: 16, bottom: 4 })
  }

  @Builder
  groupLabel(title: string) {
    Text(title)
      .width('100%')
      .fontSize(12)
      .fontColor(this.colors().subText)
      .padding({ left: 16, right: 16, top: 8, bottom: 4 })
  }

  /** 配色行的标题带当前模式，kind 只是稳定常量，模式由 this 读取才能跟着切换刷新。 */
  @Builder
  colorLabel(kind: number) {
    Text((kind === SWATCH_BG ? '背景色（' : '文字颜色（') + this.modeLabel() + '）')
      .width('100%')
      .fontSize(12)
      .fontColor(this.colors().subText)
      .padding({ left: 16, right: 16, top: 8, bottom: 4 })
  }

  @Builder
  sliderRow(kind: number) {
    Column() {
      Row() {
        Text(this.sliderLabel(kind))
          .fontSize(13)
          .fontColor(this.colors().text)
          .layoutWeight(1)
        Text(this.sliderText(kind))
          .fontSize(12)
          .fontColor(this.colors().accent)
      }
      .width('100%')

      Slider({
        value: this.sliderValue(kind),
        min: this.sliderMin(kind),
        max: this.sliderMax(kind),
        step: this.sliderStep(kind)
      })
        .width('100%')
        .selectedColor(this.colors().accent)
        .accessibilityText(this.sliderLabel(kind) + '，当前 ' + this.sliderText(kind))
        .onChange((value: number, mode: SliderChangeMode) => {
          this.applySlider(kind, value);
        })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 16, right: 16, top: 6 })
  }

  @Builder
  chipRow(kind: number) {
    Flex({
      direction: FlexDirection.Row,
      wrap: FlexWrap.Wrap,
      justifyContent: FlexAlign.Start,
      alignItems: ItemAlign.Center
    }) {
      ForEach(this.chipLabels(kind), (label: string, index: number) => {
        Text(label)
          .fontSize(13)
          .fontColor(this.chipSelectedIndex(kind) === index ? HosColors.onEmphasize : this.colors().text)
          .backgroundColor(this.chipSelectedIndex(kind) === index ? this.colors().accent : this.colors().background)
          .borderRadius(14)
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .margin({ right: 8, bottom: 8 })
          .accessibilityText(this.chipAccessibility(kind, label, index))
          .onClick(() => {
            this.applyChip(kind, index);
          })
      }, (label: string, index: number) => kind.toString() + '-' + index.toString() + '-' + label)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 2 })
  }

  @Builder
  swatchRow(kind: number) {
    Flex({
      direction: FlexDirection.Row,
      wrap: FlexWrap.Wrap,
      justifyContent: FlexAlign.Start,
      alignItems: ItemAlign.Center
    }) {
      ForEach(this.presetList(kind), (preset: ColorPreset, index: number) => {
        Column() {
          Column()
            .width(30)
            .height(30)
            .borderRadius(15)
            .backgroundColor(preset.value)
            .border({
              width: this.presetSelectedIndex(kind) === index ? 3 : 1,
              color: this.presetSelectedIndex(kind) === index ? this.colors().accent : this.colors().subText
            })
          Text(preset.label)
            .fontSize(10)
            .fontColor(this.colors().subText)
            .maxLines(1)
            .margin({ top: 4 })
        }
        .width(46)
        .margin({ right: 8, bottom: 8 })
        .accessibilityText(this.swatchAccessibility(kind, preset, index))
        .onClick(() => {
          this.applyPreset(kind, index);
        })
      }, (preset: ColorPreset, index: number) => kind.toString() + '-' + preset.value)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 4 })
  }

  @Builder
  titleSizeRelativeRow() {
    Row() {
      Text('字号相对正文')
        .fontSize(13)
        .fontColor(this.colors().text)
        .layoutWeight(1)
      Toggle({ type: ToggleType.Switch, isOn: this.isTitleSizeRelative() })
        .selectedColor(this.colors().accent)
        .accessibilityText('标题字号相对正文')
        .onChange((isOn: boolean) => {
          this.setTitleSizeRelative(isOn);
        })
    }
    .width('100%')
    .height(48)
    .padding({ left: 16, right: 16 })
  }

  build() {
    Column() {
      Row() {
        Text('阅读设置')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.colors().text)
        Blank()
        Text('完成')
          .fontSize(14)
          .fontColor(this.colors().accent)
          .padding({ left: 12, right: 4, top: 6, bottom: 6 })
          .accessibilityText('关闭阅读设置')
          .onClick(() => {
            this.onClose();
          })
      }
      .width('100%')
      .height(48)
      .padding({ left: 16, right: 16 })

      Scroll() {
        Column() {
          this.sectionTitle('排版')
          this.sliderRow(SLIDER_TEXT_SIZE)
          this.sliderRow(SLIDER_LINE_SPACING)
          this.sliderRow(SLIDER_PARAGRAPH_SPACING)
          this.sliderRow(SLIDER_INDENT)

          this.groupLabel('页边距')
          this.sliderRow(SLIDER_PADDING_TOP)
          this.sliderRow(SLIDER_PADDING_BOTTOM)
          this.sliderRow(SLIDER_PADDING_LEFT)
          this.sliderRow(SLIDER_PADDING_RIGHT)

          this.sectionTitle('背景与配色')
          this.groupLabel('模式')
          this.chipRow(CHIP_THEME)
          this.colorLabel(SWATCH_BG)
          this.swatchRow(SWATCH_BG)
          this.colorLabel(SWATCH_TEXT)
          this.swatchRow(SWATCH_TEXT)
          this.sliderRow(SLIDER_BG_ALPHA)

          this.sectionTitle('章节标题')
          this.groupLabel('位置')
          this.chipRow(CHIP_TITLE_POSITION)
          this.sliderRow(SLIDER_TITLE_SIZE)
          this.titleSizeRelativeRow()
          this.sliderRow(SLIDER_TITLE_TOP)
          this.sliderRow(SLIDER_TITLE_BOTTOM)

          this.sectionTitle('翻页与字重')
          this.groupLabel('翻页方式')
          this.chipRow(CHIP_PAGE_ANIM)
          this.groupLabel('字体粗细')
          this.chipRow(CHIP_TEXT_WEIGHT)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ bottom: 16 })
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Start)
    .backgroundColor(this.colors().surface)
  }
}
