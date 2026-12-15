// 阅读器段落样式唯一产地（issue #366 W1；父卡 #360 目标架构 §6-2）。
//
// 职责：ReadBookConfig（+ 主题色 / 字重 / 对齐）→ 一份 ReaderParagraphStyle；
// 测量（ParagraphMeasurer 的 StyledString）与渲染（W2 接线）共用同一份，禁止再出现第二处 px 公式。
//
// px 模型（W1 硬约束，依据 #365 契约 + #361 W0 探针实测）：
//   vp → px : px = UIContext.vp2px(vp) = vp × densityPixels
//   fp → px : px = UIContext.fp2px(fp) = fp × densityPixels × fontScale
//   字号 / 行高 / 字距一律按 fp 语义换算：旧式 fontSizePx = textSize × densityPixels 只在 fontScale = 1
//   成立（档位 1.3 时 fp2px(20) = 91.0，而该式恒给 70，差 30%）；
//   display.getDefaultDisplaySync().scaledDensity 五个档位恒为 3.5，不能当 fp 比例用。
//   字距：渲染侧 Text.letterSpacing(n) 与 StyledString LengthMetrics.fp 的语义是 **fp 绝对字距**，
//   旧分页侧 letterSpacing × fontSizePx（0.1 × 70 = 7px）与渲染（0.1fp ≈ 0.35px）差 20 倍，
//   此处统一为 fp2px(letterSpacing)，仍是唯一一处字距换算。
//   StyledString 侧字号 / 字距 / 行高用 LengthMetrics.fp()，段距用 LengthMetrics.px()，约束宽用 px。

import { LengthMetrics, UIContext, display } from '@kit.ArkUI';
import { Logger } from '../../../../utils/AppLog';
import { ReadBookConfig } from '../../../../help/config/ReadBookConfig';

/** ReaderParagraphStyle 的构造参数。 */
export interface ReaderParagraphStyleOptions {
  /** 上游 textSize（fp）：渲染与测量的同源字号。 */
  textSizeFp: number;
  /** textSize 的 px 值（fp2px）。 */
  fontSizePx: number;
  /** 行高（fp）= textSize × lineSpacingExtra / 10。 */
  lineHeightFp: number;
  /** 行高的 px 值（fp2px），分页器 lineHeightPx 同源。 */
  lineHeightPx: number;
  /** 上游 letterSpacing（fp）。 */
  letterSpacingFp: number;
  /** 字距的 px 值（fp2px），分页器 letterSpacingPx 同源。 */
  letterSpacingPx: number;
  /** 段距（px）= lineHeightPx × paragraphSpacing / 10。 */
  paragraphSpacingPx: number;
  fontWeight: number;
  colorArgb: number;
  /** StyledString ParagraphStyle.textAlign / 渲染侧 TextAlign 同一枚举。 */
  alignment: TextAlign;
}

/**
 * 一份段落样式：所有排版 px 都在这里算好，测量与渲染都只读它。
 * 不可变；换配置就新建一份（不就地改，避免两个消费方读到中间态）。
 */
export class ReaderParagraphStyle {
  readonly textSizeFp: number;
  readonly fontSizePx: number;
  readonly lineHeightFp: number;
  readonly lineHeightPx: number;
  readonly letterSpacingFp: number;
  readonly letterSpacingPx: number;
  readonly paragraphSpacingPx: number;
  readonly fontWeight: number;
  readonly colorArgb: number;
  readonly alignment: TextAlign;

  constructor(options: ReaderParagraphStyleOptions) {
    this.textSizeFp = options.textSizeFp;
    this.fontSizePx = options.fontSizePx;
    this.lineHeightFp = options.lineHeightFp;
    this.lineHeightPx = options.lineHeightPx;
    this.letterSpacingFp = options.letterSpacingFp;
    this.letterSpacingPx = options.letterSpacingPx;
    this.paragraphSpacingPx = options.paragraphSpacingPx;
    this.fontWeight = options.fontWeight;
    this.colorArgb = options.colorArgb;
    this.alignment = options.alignment;
  }
}

/** ReadBookConfig → ReaderParagraphStyle 的唯一工厂，同时给出 StyledString 构造入口。 */
export class ReaderParagraphStyleFactory {
  /** densityPx() 的缓存（<= 0 表示未取过）。 */
  private static cachedDensityPx: number = 0;

  /** px / vp（= fontScale 1 时的 px / fp）。取不到显示信息时退化为 1，不抛。 */
  static densityPx(): number {
    if (ReaderParagraphStyleFactory.cachedDensityPx > 0) {
      return ReaderParagraphStyleFactory.cachedDensityPx;
    }
    let density: number = 1;
    try {
      const value: number = display.getDefaultDisplaySync().densityPixels;
      density = value > 0 ? value : 1;
    } catch (err) {
      Logger.warn('density unavailable: ' + (err as Error).message);
      density = 1;
    }
    ReaderParagraphStyleFactory.cachedDensityPx = density;
    return density;
  }

  /** vp → px（视口 / 内边距 / 图片上限等 vp 尺寸的唯一换算点）。 */
  static vpToPx(vp: number): number {
    return vp * ReaderParagraphStyleFactory.densityPx();
  }

  /** fp → px。fp 比例只能由 UIContext.fp2px 给出（scaledDensity 不随字号档位变，不能用）。 */
  static fpToPx(ui: UIContext, fp: number): number {
    try {
      return ui.fp2px(fp);
    } catch (err) {
      Logger.warn('fp2px unavailable, fallback to density: ' + (err as Error).message);
      return fp * ReaderParagraphStyleFactory.densityPx();
    }
  }

  /** 正文样式：字号 / 行距 / 字距 / 段距 / 字重 / 颜色 / 对齐的唯一产地。 */
  static fromConfig(
    ui: UIContext,
    config: ReadBookConfig,
    colorArgb: number,
    fontWeight: number,
    alignment: TextAlign
  ): ReaderParagraphStyle {
    return ReaderParagraphStyleFactory.paragraphStyle(ui, config, config.textSize, colorArgb, fontWeight, alignment);
  }

  /**
   * 章节标题样式：字号取渲染侧同一份 titleSizeVp（相对模式已在上层解析），
   * 行距 / 段距 / 字距与正文同一口径（上游 LegacyReaderPaginationStyleFactory 同式）。
   */
  static forTitle(
    ui: UIContext,
    config: ReadBookConfig,
    titleSizeFp: number,
    colorArgb: number,
    fontWeight: number,
    alignment: TextAlign
  ): ReaderParagraphStyle {
    return ReaderParagraphStyleFactory.paragraphStyle(ui, config, titleSizeFp, colorArgb, fontWeight, alignment);
  }

  private static paragraphStyle(
    ui: UIContext,
    config: ReadBookConfig,
    textSizeFp: number,
    colorArgb: number,
    fontWeight: number,
    alignment: TextAlign
  ): ReaderParagraphStyle {
    const fontSizePx: number = ReaderParagraphStyleFactory.fpToPx(ui, textSizeFp);
    // 上游把行距存成 1/10 倍数（lineSpacingExtra = 12 即 1.2 倍），渲染侧同一份 fp 行高
    const lineHeightFp: number = textSizeFp * (config.lineSpacingExtra / 10);
    const lineHeightPx: number = ReaderParagraphStyleFactory.fpToPx(ui, lineHeightFp);
    const letterSpacingFp: number = config.letterSpacing;
    const letterSpacingPx: number = ReaderParagraphStyleFactory.fpToPx(ui, letterSpacingFp);
    // 段距直接进分页：上游 paragraphSpacingPx = 正文行高 × paragraphSpacing / 10
    const paragraphSpacingPx: number = lineHeightPx * (config.paragraphSpacing / 10);
    return new ReaderParagraphStyle({
      textSizeFp: textSizeFp,
      fontSizePx: fontSizePx,
      lineHeightFp: lineHeightFp,
      lineHeightPx: lineHeightPx,
      letterSpacingFp: letterSpacingFp,
      letterSpacingPx: letterSpacingPx,
      paragraphSpacingPx: paragraphSpacingPx,
      fontWeight: fontWeight,
      colorArgb: colorArgb,
      alignment: alignment
    });
  }

  /**
   * 同一份样式的 StyledString：测量（getParagraphs）与渲染（声明式 Text 的属性链）逐项同源。
   * 空串不产生任何 style（StyledString 不接受 length = 0 的 span）。
   */
  static styledString(text: string, style: ReaderParagraphStyle): StyledString {
    const styles: StyleOptions[] = [];
    const length: number = text.length;
    if (length > 0) {
      styles.push({
        start: 0,
        length: length,
        styledKey: StyledStringKey.FONT,
        styledValue: new TextStyle({ fontSize: LengthMetrics.fp(style.textSizeFp), fontWeight: style.fontWeight })
      });
      styles.push({
        start: 0,
        length: length,
        styledKey: StyledStringKey.LETTER_SPACING,
        styledValue: new LetterSpacingStyle(LengthMetrics.fp(style.letterSpacingFp))
      });
      styles.push({
        start: 0,
        length: length,
        styledKey: StyledStringKey.LINE_HEIGHT,
        styledValue: new LineHeightStyle(LengthMetrics.fp(style.lineHeightFp))
      });
      styles.push({
        start: 0,
        length: length,
        styledKey: StyledStringKey.PARAGRAPH_STYLE,
        styledValue: new ParagraphStyle({
          textAlign: style.alignment,
          paragraphSpacing: LengthMetrics.px(style.paragraphSpacingPx)
        })
      });
    }
    return new StyledString(text, styles);
  }
}
