/**
 * MangaOverlayTypesetter —— 上游 data/repository/manga/translation/MangaOverlayTypesetter.kt（95 行）逐项复刻。
 *
 * 判类：**C 混合**（纯计算已落地 / 像素绘制只留签名）
 *  - 纯计算 = 排版求解与「该字号装得下吗」：solve() 与 fitsAtSize()。上游这两段只用到
 *    Paint.measureText / Paint.getTextBounds（**字体度量**，不是像素绘制）与 MangaShapeTextLayout（本端已落地、
 *    已对拍），按同目录 MangaAiTypesetter.ets 的既有判例把字体度量抽成 MangaAiTextMeasurer 注入 —— 于是断行、
 *    列数、行高、排序与 fits 判定全部可脱离 Bitmap 计算、可对拍。
 *  - 像素绘制 = draw()：Canvas/Paint/Color/Typeface/clipRect/drawText/save/restore、气泡掩膜栅格化、
 *    擦除通道与竖排逐字绘制。只留签名 + 依赖清单，不写自证替身。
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
 * TODO(像素层)：draw() 缺 6 样产品侧能力，缺任何一样都只能写自证替身，故只留签名：
 *   ① 气泡掩膜栅格化：MangaContainerGeometry.raster(shape, width, height, area)（MangaContainerGeometry.ets 未落地）
 *   ② 擦除通道：MangaPageComposer.erase(bitmap, plan, patch = true, protectedRects)（本目录只留签名，见其 TODO ① ⑤）
 *   ③ Canvas 等价物：ImageKit 只能拿到 PixelMap，没有「挂到 PixelMap 上的 Canvas」；绘图要经
 *      @kit.ArkGraphics2D 的 drawing.Canvas 绑定画布，再把像素回写 PixelMap
 *   ④ 文字绘制：Canvas.drawText + clipRect + save/restore + Paint.Style.STROKE/FILL 切换 + strokeJoin = ROUND
 *   ⑤ 竖排逐字绘制：drawMangaVerticalGlyph（上游 owner MangaVerticalGlyphs.kt:43，未落地）与
 *      mangaVerticalGlyphs（同文件 :10，未落地）
 *   ⑥ 字体度量绑定：本文件只注入接口，真正接 drawing.Font 的适配类要等 ③ 一起做
 *   draw() 里的排版求解（range / primary / 第二轮 / anchors 并集 / anchor 居中）在 ③ 到位后可直接复用本文件既有纯计算。
 */
import { image } from '@kit.ImageKit';
import { MangaTranslatedRegion } from '../../../../domain/model/manga/MangaTranslation';
import { MangaShapeRect } from './MangaShapeGeometry';
import {
  MangaShapeTextLayout, MangaShapeTextLayoutOrientation, MangaShapeTextLayoutReason,
  MangaShapeTextLayoutResult, MangaShapeTextMeasurerOf
} from './MangaShapeTextLayout';
import { MangaAiTextMeasurer } from './MangaAiTypesetter';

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
   * 像素绘制成员：只留签名，实现依赖文件头 TODO(像素层) ①②③④⑤⑥。
   */
  static draw(bitmap: image.PixelMap, region: MangaTranslatedRegion, sourceSize: number, scale: number,
    patch: boolean, background: number, protectedRects: MangaShapeRect[] = []): void {
    throw new Error('TODO: MangaOverlayTypesetter.draw 依赖像素绘制通道（掩膜栅格化 / 擦除 / Canvas 文字绘制 / '
      + '竖排逐字），见本文件 TODO(像素层) ①~⑥');
  }
}
