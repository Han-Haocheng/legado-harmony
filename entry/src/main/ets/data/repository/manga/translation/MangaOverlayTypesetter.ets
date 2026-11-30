/**
 * MangaOverlayTypesetter —— 上游 data/repository/manga/translation/MangaOverlayTypesetter.kt（95 行）逐项复刻。
 *
 * 判类：**C 混合**（纯计算已落地 / 像素绘制 draw() 已接画字层 + 产品侧擦除通道）
 *  - 纯计算 = 排版求解与「该字号装得下吗」：solve() 与 fitsAtSize()。上游这两段只用到
 *    Paint.measureText / Paint.getTextBounds（**字体度量**，不是像素绘制）与 MangaShapeTextLayout（本端已落地、
 *    已对拍），按同目录 MangaAiTypesetter.ets 的既有判例把字体度量抽成 MangaAiTextMeasurer 注入 —— 于是断行、
 *    列数、行高、排序与 fits 判定全部可脱离 Bitmap 计算、可对拍。
 *  - 像素绘制 = draw()：已接画字层 `MangaTextCanvas`（画布/裁剪/描边填充两遍/竖排逐字）、
 *    `MangaContainerGeometry.raster`（气泡掩膜，已落地）与 `MangaPageComposer.erase`（擦除通道，已落地）。
 *
 * 形态差异（本仓惯例）：
 * - internal object MangaOverlayTypesetter -> export class + static 成员。
 * - class MangaTextLayoutException(val reason) : IllegalArgumentException -> extends Error + readonly reason
 *   （同仓 MangaCloudOcrPermissionRequiredException 的既有做法）；消息正文与上游逐字一致，reason 用常量名
 *   （Kotlin 枚举 toString() 是常量名，而 ArkTS 数字枚举直接拼接会变成数字）。
 * - private fun textPaint() -> MangaAiTextMeasurer 注入（Paint 孪生：textSize 由参数传，数值不变）。
 * - private fun solve(paint, ...) -> private static solve(measurer, ...)：入参与顺序逐字保留，paint 换成 measurer。
 * - fun fitsAtSize(...) 增加首参 measurer（上游从 textPaint() 现造 Paint，本端注入同一个字体度量对象）。
 * - fun draw(...) 的 protectedRects: List<Rect> -> MangaShapeRect[]（本仓 Rect 等价物，同 MangaPageComposer.erase 入参）。
 *
 * 静默数值差异（不报错只会计错，审计先看这里）：
 *  1. solve() 里量宽是 maxOf(paint.measureText(value), ink.width) + maxOf(1f, size * .08f) * 2：
 *     先取 measureText 与墨迹宽的**较大者**，再加**两侧**描边余量（* 2，不是 * 1）；0.08 是描边比。
 *  2. fitsAtSize 的字号是 ceil(size).toInt().coerceAtLeast(1)：向上取整后截断（不是四舍五入），下限 1。
 *  3. solve() 收到的 text 是**已 normalize** 的（fitsAtSize 与 draw 各自先 normalize），solve 内部不再 normalize；
 *     在 solve 里再 normalize 一次不会改数值，但会让「同一入参只归一化一次」的调用链失真。
 *  4. 竖排用 Orientation.VERTICAL_RIGHT_TO_LEFT（不是 VERTICAL_LEFT_TO_RIGHT）。
 *  5. draw 的三处字号基准**各不相同**：range 由 measureTranslationGlyphRange(sourceSize * scale, constrainToBounds = true,
 *     measuredInk = fontMeasurement != null) 给出；emergencyMinimum = min(8, range.minPx)；第二轮的 maximum 是
 *     range.minPx - 1（不是 range.targetPx）。三处不能合并。
 *  6. 第二轮的触发条件是「primary 未接受 **且** emergencyMinimum < range.minPx **且** reason ∈ {NO_FIT, MASK_TOO_SMALL}」，
 *     三个条件缺一不可；且第二轮只做一次，不做循环降字号。
 *  7. 浅色背景判据是 (r + g + b) >= 384（三通道和，不是亮度加权，不是平均值）；阈值 384 = 3 * 128。
 *  8. 描边/填充两遍绘制：浅色背景时先白描边再 (24,24,24) 填充，深色背景时先黑描边再 (245,245,245) 填充；
 *     顺序反了会把字形糊掉。
 *
 * 已复用（不再是 TODO）：measureTranslationGlyphRange / MangaGlyphSizeRange -> ./MangaOverlayFontPolicy（本批落地，
 *   纯计算 + 对拍）；mangaTextVertical -> ./MangaTextTypesetter；mangaSourceColumnCount -> ./MangaSourceColumns；
 *   MangaShapeTextLayout.layoutWithOptions / normalize / anchor -> ./MangaShapeTextLayout（均已落地）。
 *
 * 像素通道接线（2026-11-30，draw() 的六项依赖去向）：
 *   ① 气泡掩膜栅格化：MangaContainerGeometry.raster(shape, width, height, area)——已落地，draw() 内直接调用。
 *   ② 擦除通道：MangaPageComposer.erase(bitmap, plan, patch = true, protectedRects)——已由像素车道落地
 *      （mangaPixelBufferFromPixelMapSync 读写整块像素），draw() 按上游顺序调用。
 *   ③ Canvas 等价物：MangaTextCanvas.createFromPixelMap（drawing.Canvas 绑定 PixelMap），替代「无 Canvas」缺口。
 *   ④ 文字绘制：MangaTextCanvas.drawText（clipRect + 描边/填充两遍 + strokeJoin = ROUND）。
 *   ⑤ 竖排逐字：MangaTextCanvas.drawTextVertical + mangaVerticalGlyphs（自 MangaAiTypesetter 复用 1:1 副本；
 *      上游 owner 仍是 MangaVerticalGlyphs.kt，该切片未单独落地）。
 *   ⑥ 字体度量绑定：MangaAiDrawingMeasurer（drawing.Font.measureText / TextBlob.bounds）。
 *   仍缺：android.util.Log 等价日志通道（本仓一贯以注释/返回值替代）；drawing.Canvas 落笔是否即时可见于
 *   PixelMap 仍未真机验证（画字层头注 §6.2），不影响本文件的接线口径。
 */
import { image } from '@kit.ImageKit';
import {
  MangaTranslatedRegion, MangaTranslationPlan
} from '../../../../domain/model/manga/MangaTranslation';
import { MangaShapeRect } from './MangaShapeGeometry';
import {
  MangaShapeTextLayout, MangaShapeTextLayoutOrientation, MangaShapeTextLayoutReason,
  MangaShapeTextLayoutResult, MangaShapeTextMeasurerOf
} from './MangaShapeTextLayout';
import {
  MangaAiDrawingMeasurer, MangaAiTextInk, MangaAiTextMeasurer, mangaVerticalGlyphs
} from './MangaAiTypesetter';
import { mangaSourceColumnCount } from './MangaSourceColumns';
import { mangaTextVertical } from './MangaTextTypesetter';
import { mangaTextBoxLayoutPixels, mangaTextBoxPixels, MangaPageComposer } from './MangaPageComposer';
import { MangaContainerGeometry } from './MangaContainerGeometry';
import { MangaGlyphSizeRange, measureTranslationGlyphRange } from './MangaOverlayFontPolicy';
import {
  MangaTextCanvas, MangaTextDrawStyle, MangaTextFontSpec, MangaTextJoinStyle, MangaTextRect,
  MangaTextRowPlacement, MangaTextVerticalGlyphPlacement, mangaTextDrawStyleOf, mangaTextFontSpecOf,
  mangaTextRectOf, mangaTextStrokeWidth, mangaTextVerticalCellCenters, MANGA_TEXT_STROKE_RATIO_OVERLAY
} from '../../../../domain/reader/MangaTextCanvas';
import { mangaColorRgb } from '../../../../domain/reader/MangaPixelBuffer';

/** Kotlin 枚举 toString()（常量名）：用于异常消息；ArkTS 的数字枚举直接拼接会得到序号。 */
function mangaShapeTextLayoutReasonName(reason: MangaShapeTextLayoutReason): string {
  if (reason === MangaShapeTextLayoutReason.FIT) {
    return 'FIT';
  }
  if (reason === MangaShapeTextLayoutReason.EMPTY_TEXT) {
    return 'EMPTY_TEXT';
  }
  if (reason === MangaShapeTextLayoutReason.INVALID_MASK) {
    return 'INVALID_MASK';
  }
  if (reason === MangaShapeTextLayoutReason.MASK_TOO_SMALL) {
    return 'MASK_TOO_SMALL';
  }
  return 'NO_FIT';
}

/**
 * 上游 class MangaTextLayoutException(val reason: MangaShapeTextLayout.Reason) :
 * IllegalArgumentException("Translation does not fit its text area ($reason)")。
 */
export class MangaTextLayoutException extends Error {
  readonly reason: MangaShapeTextLayoutReason;

  constructor(reason: MangaShapeTextLayoutReason) {
    super('Translation does not fit its text area (' + mangaShapeTextLayoutReasonName(reason) + ')');
    this.name = 'MangaTextLayoutException';
    this.reason = reason;
  }
}

/** 上游 internal object MangaOverlayTypesetter：源校准目标、有界收缩区间、两种本地模式下的完整掩膜行。 */
export class MangaOverlayTypesetter {
  /**
   * 上游 private fun solve(paint, text, vertical, width, height, mask, minimum, maximum, preferredColumns = null)。
   * 上游注释（语义保留）：与最终绘制使用同一套 normalize、行高、描边余量与换行规则，否则 fits 判定与绘制会不一致。
   */
  private static solve(measurer: MangaAiTextMeasurer, text: string, vertical: boolean, width: number,
    height: number, mask: boolean[] | null, minimum: number, maximum: number,
    preferredColumns: number | null = null): MangaShapeTextLayoutResult {
    return MangaShapeTextLayout.layoutWithOptions(width, height, mask, text,
      vertical ? MangaShapeTextLayoutOrientation.VERTICAL_RIGHT_TO_LEFT
        : MangaShapeTextLayoutOrientation.HORIZONTAL,
      minimum, maximum,
      new MangaShapeTextMeasurerOf((value: string, size: number): number => {
        const ink = measurer.textBounds(value, size);
        return Math.max(measurer.measureText(value, size), ink.width) + Math.max(1, size * 0.08) * 2;
      }), false, preferredColumns);
  }

  /**
   * 上游 fun fitsAtSize(text, vertical, width, height, size): Boolean —— 与最终绘制同一套 normalize/行高/
   * 描边余量/换行，只回答「这个字号装得下整段文本吗」。
   */
  static fitsAtSize(measurer: MangaAiTextMeasurer, text: string, vertical: boolean, width: number,
    height: number, size: number): boolean {
    const font: number = Math.max(Math.trunc(Math.ceil(size)), 1);
    return MangaOverlayTypesetter.solve(measurer, MangaShapeTextLayout.normalize(text), vertical,
      width, height, null, font, font).accepted;
  }

  /**
   * 上游 fun draw(bitmap, region, sourceSize, scale, patch, background, protectedRects = emptyList())。
   * 排版求解（range / primary / 第二轮 / anchors 并集 / anchor 居中）全部复用本文件既有纯计算，
   * 像素动作只剩「掩膜栅格化 -> 可选擦除 -> 逐 run 裁剪落字」。
   */
  static draw(bitmap: image.PixelMap, region: MangaTranslatedRegion, sourceSize: number, scale: number,
    patch: boolean, background: number, protectedRects: MangaShapeRect[] = []): void {
    // 画布即「同一 PixelMap 的绘制目标」，尺寸从它取（等价上游 bitmap.width / bitmap.height）。
    const canvas: MangaTextCanvas = MangaTextCanvas.createFromPixelMap(bitmap);
    const width: number = canvas.getWidth();
    const height: number = canvas.getHeight();
    const area: MangaShapeRect = mangaTextBoxLayoutPixels(region.layoutBox, width, height);
    // 上游 region.bubbleShape?.let { MangaContainerGeometry.raster(it, w, h, area) }。
    let mask: boolean[] | null = null;
    if (region.bubbleShape !== null) {
      mask = MangaContainerGeometry.raster(region.bubbleShape, width, height, area);
    }
    const measurer: MangaAiTextMeasurer = new MangaAiDrawingMeasurer();
    const text: string = MangaShapeTextLayout.normalize(region.translation);
    // 上游 requireNotNull(measureTranslationGlyphRange(paint, text, sourceSize * scale, true, fontMeasurement != null))。
    const range: MangaGlyphSizeRange | null = measureTranslationGlyphRange(measurer, text, sourceSize * scale,
      true, region.fontMeasurement !== null);
    if (range === null) {
      throw new Error('Required value was null.');
    }
    const vertical: boolean = mangaTextVertical(text, region.vertical);
    const rangeMinimum: number = range.minPx;
    const primary: MangaShapeTextLayoutResult = MangaOverlayTypesetter.solve(measurer, text, vertical,
      area.width, area.height, mask, rangeMinimum, range.targetPx, mangaSourceColumnCount(region));
    // 第二轮：primary 未接受 **且** emergencyMinimum < range.minPx **且** reason ∈ {NO_FIT, MASK_TOO_SMALL}。
    const emergencyMinimum: number = Math.min(8, rangeMinimum);
    let fitted: MangaShapeTextLayoutResult = primary;
    if (!primary.accepted && emergencyMinimum < rangeMinimum &&
      (primary.reason === MangaShapeTextLayoutReason.NO_FIT ||
        primary.reason === MangaShapeTextLayoutReason.MASK_TOO_SMALL)) {
      fitted = MangaOverlayTypesetter.solve(measurer, text, vertical, area.width, area.height, mask,
        emergencyMinimum, rangeMinimum - 1);
    }
    if (!fitted.accepted) {
      throw new MangaTextLayoutException(fitted.reason);
    }
    // 上游 sourceLines.map { it.bounds }.ifEmpty { eraseBoxes }.map { it.pixels(w, h) } 再 union。
    const anchors: MangaShapeRect[] = [];
    if (region.sourceLines.length > 0) {
      for (const line of region.sourceLines) {
        anchors.push(mangaTextBoxPixels(line.bounds, width, height));
      }
    } else {
      for (const box of region.eraseBoxes) {
        anchors.push(mangaTextBoxPixels(box, width, height));
      }
    }
    if (anchors.length === 0) {
      throw new Error('List is empty.');
    }
    let source: MangaShapeRect = anchors[0];
    for (let index = 1; index < anchors.length; index++) {
      const next: MangaShapeRect = anchors[index];
      source = new MangaShapeRect(Math.min(source.left, next.left), Math.min(source.top, next.top),
        Math.max(source.right, next.right), Math.max(source.bottom, next.bottom));
    }
    const layout: MangaShapeTextLayoutResult = MangaShapeTextLayout.anchor(fitted, area.width, area.height, mask,
      (source.left + source.right) / 2 - area.left, (source.top + source.bottom) / 2 - area.top);
    if (patch) {
      MangaPageComposer.erase(bitmap, new MangaTranslationPlan([region]), true, protectedRects);
      // 上游 layout.runs.forEach { canvas.drawRect(area.left + r.left, ..., bg) }：逐 run 用背景色盖掉。
      for (const run of layout.runs) {
        canvas.erase(mangaTextRectOf(area.left + run.bounds.left, area.top + run.bounds.top,
          area.left + run.bounds.right, area.top + run.bounds.bottom), background);
      }
    }
    const size: number = layout.fontSizePx;
    const font: MangaTextFontSpec = mangaTextFontSpecOf('sans-serif', size,
      mangaTextStrokeWidth(size, MANGA_TEXT_STROKE_RATIO_OVERLAY), MangaTextJoinStyle.ROUND, true);
    // 上游 (r + g + b) >= 384 判浅色；两遍绘制：浅色先白描边再 (24,24,24) 填充，深色先黑描边再 (245,245,245) 填充。
    const light: boolean = (((background >>> 16) & 0xff) + ((background >>> 8) & 0xff) + (background & 0xff)) >= 384;
    const style: MangaTextDrawStyle = mangaTextDrawStyleOf(
      light ? mangaColorRgb(24, 24, 24) : mangaColorRgb(245, 245, 245),
      light ? mangaColorRgb(255, 255, 255) : mangaColorRgb(0, 0, 0));
    for (const run of layout.runs) {
      const bounds: MangaShapeRect = run.bounds;
      const clip: MangaTextRect = mangaTextRectOf(area.left + bounds.left, area.top + bounds.top,
        area.left + bounds.right, area.top + bounds.bottom);
      const centerX: number = area.left + (bounds.left + bounds.right) / 2;
      if (!vertical) {
        const ink: MangaAiTextInk = measurer.textBounds(run.text, size);
        const baseline: number = area.top + (bounds.top + bounds.bottom) / 2 - ink.exactCenterY;
        canvas.drawText(font, [new MangaTextRowPlacement(run.text, centerX - ink.exactCenterX, baseline)],
          style, clip);
      } else {
        const characters: string[] = mangaVerticalGlyphs(run.text);
        const centers: number[] = mangaTextVerticalCellCenters(area.top + bounds.top, bounds.height,
          characters.length);
        const glyphs: MangaTextVerticalGlyphPlacement[] = [];
        for (let index = 0; index < characters.length; index++) {
          glyphs.push(new MangaTextVerticalGlyphPlacement(characters[index], centerX, centers[index]));
        }
        canvas.drawTextVertical(font, glyphs, style, clip);
      }
    }
  }
}
