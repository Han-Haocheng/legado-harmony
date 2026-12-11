import { UIContext, display } from '@kit.ArkUI';
import { Logger } from '../utils/AppLog';
import { ReaderTextStyle } from '../feature/reader/core/model/ReaderPage';
import {
  ReaderMeasuredBlock,
  ReaderMeasuredBlockBlankLine,
  ReaderMeasuredBlockInlineParagraph,
  ReaderMeasuredInlineItemText,
  ReaderTextAlignment
} from '../feature/reader/core/layout/ReaderPaginator';

/** 测量结果缓存上限，防止长书把内存吃满 */
const CACHE_LIMIT: number = 4096;

/**
 * 把章节纯文本变成分页器要的「已测量 block」。
 *
 * 测量走 ArkUI 的 MeasureUtils.measureText（单位 vp），再按屏幕密度换算成 px，
 * 因为分页算法全程用 px。逐字测量带缓存，同一字号下常见汉字只测一次。
 */
export class TextLayoutService {
  private static density: number = 1;
  private static cache: Map<string, number> = new Map();

  /** 取屏幕密度（px / vp） */
  static densityPx(): number {
    if (TextLayoutService.density <= 0 || TextLayoutService.density === 1) {
      try {
        TextLayoutService.density = display.getDefaultDisplaySync().densityPixels;
      } catch (err) {
        Logger.warn('density unavailable: ' + (err as Error).message);
        TextLayoutService.density = 1;
      }
    }
    return TextLayoutService.density;
  }

  /** 逐字宽度（px）。fontWeight 参与测量与缓存键：渲染侧施加的字重必须参与度量（A1，Refs #142）。 */
  private static charWidth(ui: UIContext, ch: string, fontSizeVp: number, fontWeight: number): number {
    const key: string = fontSizeVp.toString() + '|' + fontWeight.toString() + '|' + ch;
    const hit: number | undefined = TextLayoutService.cache.get(key);
    if (hit !== undefined) {
      return hit;
    }
    let widthVp: number = fontSizeVp;
    try {
      widthVp = ui.getMeasureUtils().measureText({ textContent: ch, fontSize: fontSizeVp, fontWeight: fontWeight });
    } catch (err) {
      Logger.warn('measureText failed: ' + (err as Error).message);
    }
    const widthPx: number = widthVp * TextLayoutService.densityPx();
    if (TextLayoutService.cache.size > CACHE_LIMIT) {
      TextLayoutService.cache.clear();
    }
    TextLayoutService.cache.set(key, widthPx);
    return widthPx;
  }

  /**
   * 构建 block 列表：按换行切段，空行产出 BlankLine。
   * @param fontSizePx 字号（px）
   * @param lineHeightPx 行高（px）
   */
  static buildBlocks(
    ui: UIContext,
    text: string,
    fontSizePx: number,
    lineHeightPx: number,
    colorArgb: number,
    fontWeight: number
  ): ReaderMeasuredBlock[] {
    const fontSizeVp: number = fontSizePx / TextLayoutService.densityPx();
    const style: ReaderTextStyle = new ReaderTextStyle({ colorArgb: colorArgb, fontSizePx: fontSizePx });
    const blocks: ReaderMeasuredBlock[] = [];
    const lines: string[] = text.split('\n');
    let position: number = 0;
    for (const line of lines) {
      if (line.length === 0) {
        blocks.push(new ReaderMeasuredBlockBlankLine({
          chapterPosition: position,
          lineHeightPx: lineHeightPx,
          lineSpacingMultiplier: 1
        }));
        position += 1;
        continue;
      }
      const items: ReaderMeasuredInlineItemText[] = [];
      let offset: number = 0;
      for (let i = 0; i < line.length; i++) {
        const ch: string = line.charAt(i);
        items.push(new ReaderMeasuredInlineItemText({
          value: ch,
          widthPx: TextLayoutService.charWidth(ui, ch, fontSizeVp, fontWeight),
          style: style,
          chapterPosition: position + offset
        }));
        offset += 1;
      }
      blocks.push(new ReaderMeasuredBlockInlineParagraph({
        items: items,
        indentCharacters: 0,
        alignment: ReaderTextAlignment.START,
        lineHeightPx: lineHeightPx,
        baselineOffsetPx: lineHeightPx * 0.8,
        baseTextSizePx: fontSizePx,
        lineSpacingMultiplier: 1
      }));
      position += line.length + 1;
    }
    return blocks;
  }

  /**
   * A2（Refs #142）：页 0 标题预留——按渲染侧同源参数（titleSize 字号、Bold 字重）测量章节标题，
   * 产出 emphasized InlineParagraph（分页器 isTitleBlock 判定依据），分页器据其占高 +
   * titleTop/BottomSpacingPx 在页 0 预留出与渲染侧标题 Text 等高的空区。
   * 标题单行近似：整行按逐字宽度求和后由分页器按 viewport 折行（与正文同一逐字 items 通道）。
   */
  static buildTitleParagraph(
    ui: UIContext,
    title: string,
    fontSizePx: number,
    lineHeightPx: number,
    colorArgb: number,
    fontWeight: number
  ): ReaderMeasuredBlock {
    const fontSizeVp: number = fontSizePx / TextLayoutService.densityPx();
    const style: ReaderTextStyle = new ReaderTextStyle({ colorArgb: colorArgb, fontSizePx: fontSizePx });
    const lines: string[] = title.split('\n');
    const items: ReaderMeasuredInlineItemText[] = [];
    let position: number = 0;
    for (const line of lines) {
      for (let i = 0; i < line.length; i++) {
        const ch: string = line.charAt(i);
        items.push(new ReaderMeasuredInlineItemText({
          value: ch,
          widthPx: TextLayoutService.charWidth(ui, ch, fontSizeVp, fontWeight),
          style: style,
          chapterPosition: position
        }));
        position += 1;
      }
    }
    return new ReaderMeasuredBlockInlineParagraph({
      items: items,
      indentCharacters: 0,
      alignment: ReaderTextAlignment.START,
      lineHeightPx: lineHeightPx,
      baselineOffsetPx: lineHeightPx * 0.8,
      baseTextSizePx: fontSizePx,
      emphasized: true,
      lineSpacingMultiplier: 1
    });
  }
}
