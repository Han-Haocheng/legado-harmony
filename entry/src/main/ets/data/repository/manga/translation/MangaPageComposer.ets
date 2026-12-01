/**
 * MangaPageComposer —— 上游 data/repository/manga/translation/MangaPageComposer.kt（465 行）逐项复刻。
 * 判据：本地像素操作（擦除 / 绘制 / 背景估计）与布局几何。**纯计算真实现 + 不变量 oracle；像素部分本轮接线**：
 * background / anchor / sourceSize / componentSpan / erase / eraseRect / erasureMask / eraseSharedBackground
 * 已换成真实现（读写像素走 domain/reader/MangaPixelBuffer.ets 的同步通道）；prepare / planLayout 仍是
 * 签名 + TODO，缺口见文件末「像素层状态」（都不是取像素的问题）。
 * 仍缺的平台能力（不在本文件范围）：滤波缩放（createScaledBitmap 口径）、JPEG/PNG 编解码、getImageInfo
 * 之外的图像元数据入口、Base64。
 *
 * 三层判类（docs/arkts-three-layer-spec.md §2 Q1：能脱离 UI 独立算 → 数据面 1:1 + oracle）：
 *  | 上游成员                          | 判类                              | 本文件状态                          |
 *  | MangaTextBox.pixels(w, h)         | 纯计算（归一化 -> 像素，保守覆盖）  | 已实现 mangaTextBoxPixels          |
 *  | MangaTextBox.layoutPixels(w, h)   | 纯计算（归一化 -> 像素，单调投影）  | 已实现 mangaTextBoxLayoutPixels    |
 *  | GEOMETRY_VERSION                  | 常量（=13，语义变化必须 +1）        | 已实现 static readonly            |
 *  | hasLayoutOverlap(plan)            | 纯计算（归一化框相交）              | 已实现                             |
 *  | separateLayouts(bitmap, plan)     | 纯计算（只用到 bitmap 宽高）        | 已实现（改吃 width/height，见形态差异） |
 *  | eraseRects(region, w, h)          | 纯计算（擦除矩形 + 字形厚度外扩）    | 已实现                             |
 *  | erasureGlyphSize(region, h)       | 纯计算                              | 已实现（private）                  |
 *  | luminance(color)                  | 纯计算（上游本文件内无调用点的死函数）| 已实现（private，保持 1:1）        |
 *  | prepare(bitmap, ...)              | 像素（attach / 排版器 / 像素细化）  | 已接线（AI 排版分支可用；旧 plan 路径被 recover/planLayout 的 TODO 挡住）|
 *  | anchor(bitmap, plan)              | 像素（sourceSize 读像素）           | 已接线（本轮）                      |
 *  | planLayout(bitmap, plan, scale)   | 像素（读空白条像素 + fitsAtSize）   | 仍 TODO（只缺 measurer 注入）        |
 *  | erasureMask(bitmap, plan, ...)    | 像素（走 erase 的 maskOnly）        | 已接线（本轮）                      |
 *  | erase(bitmap, plan, ...)          | 像素（getPixels / setPixels）       | 已接线（本轮）                      |
 *  | eraseRect(...)（private）         | 像素（填充传播 + 背景取样）         | 已接线（本轮）                      |
 *  | eraseSharedBackground(...)        | 像素（原图副本合成 + contacts.blend）| 已接线（本轮）                     |
 *  | draw(bitmap, plan, ...)           | 像素绘制（排版器画字）              | 已接线（本轮：两个排版器都接上）    |
 *  | sourceSize(bitmap, region)        | 像素（读像素 + 连通域）             | 已接线（本轮）                      |
 *  | componentSpan(...)（private）     | 纯计算，但唯一调用方是像素层        | 已接线（本轮）                      |
 *  | background(bitmap, rect, pad)     | 像素（getPixel 取样）               | 已接线（本轮）                      |
 *
 * 静默数值差异（不报错只算错，审计先看这里）：
 *  1. `(left * width / 1000).toInt()` 是 **Float 向零截断** → Math.trunc；`right/bottom` 用 roundToInt() → Math.round。
 *     pixels() 与 layoutPixels() 的取整方式**故意不同**（前者保守覆盖、后者单调投影），不要统一。
 *  2. `near <= far` 分支的 `(near + far) / 2` 是 **Int 整数除法**（向零截断）→ Math.trunc；
 *     另一分支 `(exactCenterX + exactCenterX) / 2` 是 Float 再 roundToInt() → Math.round。两者不可互换。
 *  3. `Rect.intersects(a, b)` 是 `a.left < b.right && b.left < a.right && a.top < b.bottom && b.top < a.bottom`，
 *     与「归一化框相交」的四比较形式（left < right && right > left ...）是同一件事但写法不同，别混。
 *  4. `coerceIn(16, 64)` / `coerceIn(3, 32)` / `coerceIn(1, ...)` 是上下界夹取，漏任一端都会让 pad 越界；
 *     `coerceAtLeast(1)` 只夹下界。
 *  5. `max(1, sources[i].width() + sources[j].width())` 是 Int 版 max，用来**防除零**；
 *     写成 Math.max 但漏掉 1 会在两个零宽框上得到 Infinity 并静默选错方向。
 *  6. `(area.left + 0.01f) * 1000 / width` 的 +0.01f 只加在 left/top，right/bottom 不加（与 normalized 同口径）。
 *  7. `eraseRects` 里 `anchors.minOf { it.top }` 在空集合上抛 NoSuchElementException；本端返回空数组，
 *     差异只影响「eraseBoxes 为空」这种上游本就不允许的输入。
 *  8. `luminance` 的 `(r * 299 + g * 587 + b * 114) / 1000` 是 **Int 整数除法** → Math.floor（各分量非负，floor == trunc）。
 *     同式在 MangaBubbleBackgroundStatistics.ets 已导出为 mangaBubbleLuminanceOfColor（上游两份私有实现，本端同样保留两份）。
 *
 * 形态差异：
 *  - object -> 全静态类；顶层扩展函数 MangaTextBox.pixels / .layoutPixels -> 同名同义导出函数
 *    mangaTextBoxPixels / mangaTextBoxLayoutPixels（沿用 MangaSourceGeometry.ets 对 MangaTextQuad.edgeLengths 的口径）；
 *  - android.graphics.Rect -> MangaShapeRect（对外，只读）＋ 本文件私有 MangaPixelRect（对内，可变：
 *    上游在 planLayout / separateLayouts 里大量原地 union / offset / set / intersect，只读框无法照搬调用顺序）；
 *  - android.graphics.Bitmap -> image.PixelMap（平台替身口径见 model/ReadSessionState.ets 文件头）；
 *  - IntArray / BooleanArray -> number[] / boolean[]；`require(...)` -> throw new Error（消息与上游逐字一致）；
 *  - Kotlin data class copy(...) -> 私有助手 makePlanLike / withLayoutBox（逐字段搬运，沿用 MangaAiSafety.ets 口径）；
 *  - separateLayouts 上游吃 Bitmap 但函数体只读 bitmap.width / bitmap.height（无 getPixels），
 *    本端改吃 (width, height, plan)：这是 C 类偏差，替身可证范围「只用到宽高的纯几何」，替身失效范围「无」。
 *
 * 像素层状态（本轮接线后的口径）：
 *   ① 读写像素接口 —— **已接入**：domain/reader/MangaPixelBuffer.ets 的
 *      mangaPixelBufferFromPixelMapSync / WriteToPixelMapSync（同步孪生，逐行口径与字节序同异步版），
 *      加上 getPixels / setPixels / getPixel / fillRect。上游 Bitmap 的同步语义由此对齐。
 *   ② mangaInkContrast —— 上游 MangaLetteringGeometry.kt:13，owner 切片已落地（MangaLetteringGeometry.ets
 *      导出 mangaInkContrast / refineMangaLettering），本文件改为 import，不再持有副本；
 *   ③ MangaAiTypesetter.draw 已落地；MangaTextTypesetter.vertical（mangaTextVertical）、
 *      MangaOverlayTypesetter.fitsAtSize（需注入 MangaAiTextMeasurer）、translationSourceGlyphHeight 均已落地；
 *   ④ mangaSourceInkCoverage（MangaSourceInkCleanup.ets）、MangaBackgroundContacts（MangaBackgroundGroups.ets）、
 *      MangaContainerGeometry.raster 均已落地并接入；
 *   ⑤ **prepare 的三项依赖本轮全部落地**：MangaContainerGeometry.attach（像素读取走 ①）、
 *      refineMangaLettering（MangaLetteringGeometry.ets）、measureMangaSourceColumns（MangaSourceColumns.ets）；
 *      另给 background 加了缓冲级入口 backgroundIn（同一实现，省掉重复整图解码，见该成员注释）。
 *   ⑥ **仍缺**（所以 prepare 的第 3 段 / planLayout / draw 还是 TODO）：
 *      - recoverMangaBubbles / outlineBubbleShapes（MangaBubbleGeometry.ets 留 TODO，只差 MangaTextMeasurer 注入）；
 *      - MangaTextMeasurer 注入方案（planLayout 的 fits() 与 draw 都要；上游用进程级 textPaint()）；
 */
import { image } from '@kit.ImageKit';
import {
  MangaBubbleShape, MangaBubbleSource, MangaTextBox, MangaTranslatedRegion, MangaTranslationPlan
} from '../../../../domain/model/manga/MangaTranslation';
import {
  MangaPixelBuffer, mangaColorRgb, mangaPixelBufferFromPixelMapSync, mangaPixelBufferGetPixel,
  mangaPixelBufferGetPixels, mangaPixelBufferSetPixels, mangaPixelBufferWriteToPixelMapSync
} from '../../../../domain/reader/MangaPixelBuffer';
import { MangaAiGeometry } from '../../../../domain/model/manga/MangaAiGeometry';
import { constrainMangaAiSafety } from './MangaAiSafety';
import { MangaAiTypesetter } from './MangaAiTypesetter';
import { MangaBubbleDetection } from './MangaBubbleDetection';
import { MangaBackgroundContacts } from './MangaBackgroundGroups';
import { outlineBubbleShapes, recoverMangaBubbles } from './MangaBubbleGeometry';
import { MangaContainerGeometry } from './MangaContainerGeometry';
import { mangaInkContrast, refineMangaLettering } from './MangaLetteringGeometry';
import { mangaSourceColumnCount, measureMangaSourceColumns } from './MangaSourceColumns';
import { translationSourceGlyphHeight } from './MangaOverlayFontPolicy';
import { MangaOverlayTypesetter } from './MangaOverlayTypesetter';
import { mangaTextQuadEdgeLengths } from './MangaSourceGeometry';
import { mangaSourceInkCoverage } from './MangaSourceInkCleanup';
import { mangaTextVertical } from './MangaTextTypesetter';
import { MangaShapeRect } from './MangaShapeGeometry';

/** Kotlin coerceIn(min, max)（min <= max 恒成立时与上游同值）。 */
function clampInt(value: number, min: number, max: number): number {
  return Math.min(Math.max(value, min), max);
}

/**
 * android.graphics.Rect 的可变替身。
 * 上游在布局/分离阶段对同一个 Rect 反复 union / intersect / 改边界，只读的 MangaShapeRect 无法承载这种调用顺序，
 * 故本文件用私有可变矩形；对外签名仍用只读的 MangaShapeRect。
 * 语义照抄 AOSP Rect：intersect 失败时**不清空**（老版本会 setEmpty，当前 AOSP 不会），union 对空矩形有特例。
 */
class MangaPixelRect {
  left: number;
  top: number;
  right: number;
  bottom: number;

  constructor(left: number, top: number, right: number, bottom: number) {
    this.left = left;
    this.top = top;
    this.right = right;
    this.bottom = bottom;
  }

  get width(): number {
    return this.right - this.left;
  }

  get height(): number {
    return this.bottom - this.top;
  }

  get exactCenterX(): number {
    return (this.left + this.right) / 2;
  }

  get exactCenterY(): number {
    return (this.top + this.bottom) / 2;
  }

  /** android.graphics.Rect.intersects(a, b)。 */
  static intersects(a: MangaPixelRect, b: MangaPixelRect): boolean {
    return a.left < b.right && b.left < a.right && a.top < b.bottom && b.top < a.bottom;
  }

  static of(rect: MangaShapeRect): MangaPixelRect {
    return new MangaPixelRect(rect.left, rect.top, rect.right, rect.bottom);
  }

  /** android.graphics.Rect.union(rect)。 */
  union(other: MangaPixelRect): void {
    if (!(other.left < other.right && other.top < other.bottom)) {
      return;
    }
    if (this.left < this.right && this.top < this.bottom) {
      this.left = Math.min(this.left, other.left);
      this.top = Math.min(this.top, other.top);
      this.right = Math.max(this.right, other.right);
      this.bottom = Math.max(this.bottom, other.bottom);
    } else {
      this.left = other.left;
      this.top = other.top;
      this.right = other.right;
      this.bottom = other.bottom;
    }
  }

  /** android.graphics.Rect.intersect(rect)：相交返回 true 并收紧，否则返回 false 且不动。 */
  intersect(other: MangaPixelRect): boolean {
    if (this.left < other.right && other.left < this.right &&
      this.top < other.bottom && other.top < this.bottom) {
      this.left = Math.max(this.left, other.left);
      this.top = Math.max(this.top, other.top);
      this.right = Math.min(this.right, other.right);
      this.bottom = Math.min(this.bottom, other.bottom);
      return true;
    }
    return false;
  }

  sameAs(other: MangaPixelRect): boolean {
    return this.left === other.left && this.top === other.top &&
      this.right === other.right && this.bottom === other.bottom;
  }
}

/** 上游 plan.copy(regions = regions)：其余字段（含几何版本 / 来源）全部继承。 */
function makePlanLike(source: MangaTranslationPlan, regions: MangaTranslatedRegion[]): MangaTranslationPlan {
  return new MangaTranslationPlan(regions, source.terms, source.noText, source.localGeometryVersion,
    source.geometrySource, source.flows);
}

/** 上游 region.copy(layoutBox = layoutBox)：15 个字段逐项搬运，其余保持不变。 */
function withLayoutBox(region: MangaTranslatedRegion, layoutBox: MangaTextBox): MangaTranslatedRegion {
  return new MangaTranslatedRegion(region.id, region.original, region.translation, region.textBox,
    layoutBox, region.eraseBoxes, region.vertical, region.sourceFontSize, region.recognitionBox,
    region.bubbleShape, region.sourceLines, region.aiGeometry, region.fontMeasurement,
    region.typesetting, region.sourceColumnCount);
}

/** 上游 prepare 第 1 段的 region.copy(sourceColumnCount = ...)：只改列数。 */
function withSourceColumnCount(region: MangaTranslatedRegion,
  sourceColumnCount: number | null): MangaTranslatedRegion {
  return new MangaTranslatedRegion(region.id, region.original, region.translation, region.textBox,
    region.layoutBox, region.eraseBoxes, region.vertical, region.sourceFontSize, region.recognitionBox,
    region.bubbleShape, region.sourceLines, region.aiGeometry, region.fontMeasurement, region.typesetting,
    sourceColumnCount);
}

/** 上游 prepare 第 3 段的 region.copy(sourceFontSize = ..., bubbleShape = ...)：重置旧基线度量。 */
function withSourceMetrics(region: MangaTranslatedRegion, sourceFontSize: number | null,
  bubbleShape: MangaBubbleShape | null): MangaTranslatedRegion {
  return new MangaTranslatedRegion(region.id, region.original, region.translation, region.textBox,
    region.layoutBox, region.eraseBoxes, region.vertical, sourceFontSize, region.recognitionBox,
    bubbleShape, region.sourceLines, region.aiGeometry, region.fontMeasurement, region.typesetting,
    region.sourceColumnCount);
}

/** 上游 prepare 第 3 段的 region.copy(aiGeometry = geometry.copy(containerId = null, containerBox = null))。 */
function withAiGeometry(region: MangaTranslatedRegion, aiGeometry: MangaAiGeometry): MangaTranslatedRegion {
  return new MangaTranslatedRegion(region.id, region.original, region.translation, region.textBox,
    region.layoutBox, region.eraseBoxes, region.vertical, region.sourceFontSize, region.recognitionBox,
    region.bubbleShape, region.sourceLines, aiGeometry, region.fontMeasurement, region.typesetting,
    region.sourceColumnCount);
}

/** 上游 `plan.copy(regions = ..., localGeometryVersion = ..., geometrySource = ...)`：显式给版本与来源。 */
function makePlanVersioned(source: MangaTranslationPlan, regions: MangaTranslatedRegion[],
  localGeometryVersion: number, geometrySource: string): MangaTranslationPlan {
  return new MangaTranslationPlan(regions, source.terms, source.noText, localGeometryVersion,
    geometrySource, source.flows);
}

/**
 * 上游 `bubbleSource.name`（Kotlin 枚举名）。本端 MangaBubbleSource 是数值枚举，没有 .name；
 * 名称表与 MangaTranslationRepository.mangaBubbleSourceName 同口径，此处不 import 它是为了避免
 * composer 反向依赖编解码层（该文件会把整张模型图拖进本模块的依赖图）。
 */
function mangaBubbleSourceLabel(value: MangaBubbleSource): string {
  switch (value) {
    case MangaBubbleSource.AI:
      return 'AI';
    case MangaBubbleSource.OUTLINE:
      return 'OUTLINE';
    case MangaBubbleSource.OFF:
      return 'OFF';
    case MangaBubbleSource.AUTO:
      return 'AUTO';
    default:
      return 'DEVICE';
  }
}

/** 上游 MangaTextBox.pixels(width, height)：源/擦除框的**保守覆盖**策略（左/上截断、右/下取整）。 */
export function mangaTextBoxPixels(box: MangaTextBox, width: number, height: number): MangaShapeRect {
  return new MangaShapeRect(
    clampInt(Math.trunc(box.left * width / 1000), 0, width - 1),
    clampInt(Math.trunc(box.top * height / 1000), 0, height - 1),
    clampInt(Math.round(box.right * width / 1000), 1, width),
    clampInt(Math.round(box.bottom * height / 1000), 1, height));
}

/**
 * 上游 MangaTextBox.layoutPixels(width, height)：四条边共用**同一个单调投影**，因此不相交的归一化区域
 * 投到像素后仍不相交（本批 oracle 的 D 组不变量）。
 */
export function mangaTextBoxLayoutPixels(box: MangaTextBox, width: number, height: number): MangaShapeRect {
  return new MangaShapeRect(
    clampInt(Math.round(box.left * width / 1000), 0, width),
    clampInt(Math.round(box.top * height / 1000), 0, height),
    clampInt(Math.round(box.right * width / 1000), 0, width),
    clampInt(Math.round(box.bottom * height / 1000), 0, height));
}

export class MangaPageComposer {
  /**
   * 本地几何算法版本：输出语义变化必须加一，旧 plan 会因此重算。
   * - 11：AI 排版不再扩框（core 无气泡几何时扩框会把居中基准挪走）；
   * - 12：`DEVICE` 不再采信识别结果的容器框，旧几何可能是模型框算出来的；
   * - 13：AI 排版也生成气泡遮罩，擦除范围从此受气泡约束（此前有 typesetting 反而没有遮罩）。
   */
  static readonly GEOMETRY_VERSION: number = 13;

  /**
   * 上游 prepare（47-81）：本地几何的唯一入口，三段照抄：
   *  1) 竖排且无 sourceColumnCount -> 补列数（mangaSourceColumnCount ?: measureMangaSourceColumns）；
   *  2) 全部 region 都有 typesetting -> 只做气泡遮罩（attach + outlineBubbleShapes）+ 还原 AI layoutBox + separateLayouts；
   *  3) localGeometryVersion >= GEOMETRY_VERSION -> 原样返回；否则清 sourceFontSize / bubbleShape 后
   *     recoverMangaBubbles -> refineMangaLettering -> attach -> anchor -> planLayout -> constrainMangaAiSafety -> validate。
   *
   * 现状：第 1、2 段全通（attach / refine / measure 已落地）；第 3 段按上游顺序调用，而 recoverMangaBubbles 与
   * planLayout 仍按各自的 TODO 抛错（只差 MangaTextMeasurer 注入）——本函数不替它们兜底，不写自证替身。
   */
  static prepare(bitmap: image.PixelMap, input: MangaTranslationPlan,
    containers: MangaBubbleDetection[] = [], fontScale: number = 1,
    bubbleSource: MangaBubbleSource = MangaBubbleSource.DEVICE): MangaTranslationPlan {
    const size = bitmap.getImageInfoSync().size;
    const width = size.width;
    const height = size.height;
    const outline = bubbleSource === MangaBubbleSource.OUTLINE;
    // 1) 竖排补列数：先由源证据数，再退到原图像素投影。
    const measured: MangaTranslatedRegion[] = [];
    for (const region of input.regions) {
      if (!region.vertical || region.sourceColumnCount !== null) {
        measured.push(region);
        continue;
      }
      const explicit = mangaSourceColumnCount(region);
      const columns = explicit !== null ? explicit : measureMangaSourceColumns(bitmap, region);
      measured.push(withSourceColumnCount(region, columns));
    }
    const plan = makePlanLike(input, measured);
    let allTypeset = plan.regions.length > 0;
    for (const region of plan.regions) {
      if (region.typesetting === null) {
        allTypeset = false;
        break;
      }
    }
    if (allTypeset) {
      // AI 已给出排版坐标：本地不再推 layoutBox，但仍要把气泡框变成擦除遮罩，
      // 否则「有 typesetting」反而比「没有」擦得更宽。
      const shaped = MangaContainerGeometry.attach(bitmap,
        outline ? outlineBubbleShapes(bitmap, plan) : plan,
        outline ? [] : containers,
        bubbleSource !== MangaBubbleSource.DEVICE);
      // attach 会顺手把 layoutBox 改写成气泡 bounds；AI 排版的坐标优先。
      const authoredRegions: MangaTranslatedRegion[] = [];
      for (let index = 0; index < shaped.regions.length; index++) {
        authoredRegions.push(withLayoutBox(shaped.regions[index], plan.regions[index].layoutBox));
      }
      const separated = MangaPageComposer.separateLayouts(width, height,
        makePlanLike(shaped, authoredRegions));
      return makePlanVersioned(separated, separated.regions, MangaPageComposer.GEOMETRY_VERSION,
        mangaBubbleSourceLabel(bubbleSource)).validate();
    }
    if (plan.localGeometryVersion >= MangaPageComposer.GEOMETRY_VERSION) {
      return plan;
    }
    // 旧基线一律从原图像素重估，预览期被放大的缓存也不例外。
    const unmeasuredRegions: MangaTranslatedRegion[] = [];
    for (const region of plan.regions) {
      unmeasuredRegions.push(withSourceMetrics(region,
        region.fontMeasurement !== null ? region.fontMeasurement.glyphHeight : null, null));
    }
    const unmeasured = makePlanLike(plan, unmeasuredRegions);
    // 「本地轮廓推断」只认像素证据：模型容器框与端侧气泡框都不参与，其它来源的输入保持原样。
    let pixelOnly = unmeasured;
    if (outline) {
      const strippedRegions: MangaTranslatedRegion[] = [];
      for (const region of unmeasured.regions) {
        const geometry = region.aiGeometry;
        if (geometry === null) {
          strippedRegions.push(region);
          continue;
        }
        strippedRegions.push(withAiGeometry(region,
          new MangaAiGeometry(null, null, geometry.safeBox, geometry.glyphSamples)));
      }
      pixelOnly = makePlanLike(unmeasured, strippedRegions);
    }
    const refined = MangaContainerGeometry.attach(bitmap,
      refineMangaLettering(bitmap, recoverMangaBubbles(bitmap, pixelOnly, outline)),
      outline ? [] : containers,
      bubbleSource !== MangaBubbleSource.DEVICE);
    const constrained = constrainMangaAiSafety(bitmap,
      MangaPageComposer.planLayout(bitmap, MangaPageComposer.anchor(bitmap, refined), fontScale));
    return makePlanVersioned(constrained, constrained.regions, MangaPageComposer.GEOMETRY_VERSION,
      mangaBubbleSourceLabel(bubbleSource)).validate();
  }

  /**
   * 上游 anchor（84-86）：擦除前把源字号估出来并持久化，**绝不**从修好后的背景反推。
   * 已有 sourceFontSize 的区域原样保留（不重算），其余按 sourceSize/图高 归一化并夹到 0.01..1000。
   */
  static anchor(bitmap: image.PixelMap, plan: MangaTranslationPlan): MangaTranslationPlan {
    const height = bitmap.getImageInfoSync().size.height;
    const regions: MangaTranslatedRegion[] = [];
    for (const region of plan.regions) {
      if (region.sourceFontSize !== null) {
        regions.push(region);
        continue;
      }
      const normalized = MangaPageComposer.clampFloat(MangaPageComposer.sourceSize(bitmap, region) * 1000 / height,
        0.01, 1000);
      regions.push(new MangaTranslatedRegion(region.id, region.original, region.translation, region.textBox,
        region.layoutBox, region.eraseBoxes, region.vertical, normalized, region.recognitionBox,
        region.bubbleShape, region.sourceLines, region.aiGeometry, region.fontMeasurement,
        region.typesetting, region.sourceColumnCount));
    }
    return makePlanLike(plan, regions);
  }

  /**
   * TODO(像素层)：**只差字体度量注入**。像素侧已具备（mangaPixelBufferFromPixelMapSync + getPixels 已接），
   * 纯算侧 mangaTextVertical / MangaOverlayTypesetter.fitsAtSize 也都已落地，但 fitsAtSize 的首参是
   * MangaAiTextMeasurer（上游从进程级 textPaint() 现造 Paint，本仓改注入）。本成员签名里没有度量对象，
   * 加可选参数就等于改上游签名，所以本轮保持原签名 + TODO，等统一度量注入方案（③ 的收口）落地后补齐。
   * 补齐时按上游 93-153 逐段搬：预留框 union、空白条扫描（stripPixels）、四边 stopped 循环、
   * baseMargin/margin 的 coerceIn(2,48)/(baseMargin,96)、area.set 后回写 layoutBox。
   */
  static planLayout(bitmap: image.PixelMap, plan: MangaTranslationPlan,
    fontScale: number = 1): MangaTranslationPlan {
    throw new Error('TODO: MangaPageComposer.planLayout 只差 MangaTextMeasurer 注入 ' +
      '（MangaOverlayTypesetter.fitsAtSize 首参），像素与纯算依赖均已就绪');
  }

  /** 只看归一化 layoutBox 是否相交（纯计算，不碰像素）。 */
  static hasLayoutOverlap(plan: MangaTranslationPlan): boolean {
    for (let i = 0; i < plan.regions.length; i++) {
      const a = plan.regions[i].layoutBox;
      for (let j = i + 1; j < plan.regions.length; j++) {
        const b = plan.regions[j].layoutBox;
        if (a.left < b.right && a.right > b.left && a.top < b.bottom && a.bottom > b.top) {
          return true;
        }
      }
    }
    return false;
  }

  /**
   * 只收紧重叠的排版区，绝不改擦除框、绝不移动源字形锚点。
   * 上游签名 separateLayouts(bitmap, plan)，函数体只读 bitmap.width / bitmap.height（无 getPixels）→
   * 本端改吃 (width, height, plan)，见文件头「形态差异」。
   */
  static separateLayouts(width: number, height: number, plan: MangaTranslationPlan): MangaTranslationPlan {
    const areas: MangaPixelRect[] = plan.regions.map((region: MangaTranslatedRegion): MangaPixelRect =>
      MangaPixelRect.of(mangaTextBoxLayoutPixels(region.layoutBox, width, height)));
    const sources: MangaPixelRect[] = plan.regions.map((region: MangaTranslatedRegion): MangaPixelRect => {
      const masks = region.eraseBoxes.map((box: MangaTextBox): MangaShapeRect =>
        mangaTextBoxPixels(box, width, height));
      const union = MangaPixelRect.of(masks[0]);
      for (let i = 1; i < masks.length; i++) {
        union.union(MangaPixelRect.of(masks[i]));
      }
      return union;
    });
    const limits: MangaPixelRect[] = plan.regions.map((): MangaPixelRect =>
      new MangaPixelRect(0, 0, width, height));
    for (let i = 0; i < areas.length; i++) {
      for (let j = i + 1; j < areas.length; j++) {
        if (!MangaPixelRect.intersects(areas[i], areas[j])) {
          continue;
        }
        const dx = sources[j].exactCenterX - sources[i].exactCenterX;
        const dy = sources[j].exactCenterY - sources[i].exactCenterY;
        if (dx === 0 && dy === 0) {
          continue; // 锚点无法区分时只能靠重新识别
        }
        const separatedX = sources[i].right <= sources[j].left || sources[j].right <= sources[i].left;
        const separatedY = sources[i].bottom <= sources[j].top || sources[j].bottom <= sources[i].top;
        let horizontal: boolean;
        if (dx === 0) {
          horizontal = false;
        } else if (dy === 0) {
          horizontal = true;
        } else if (separatedX && !separatedY) {
          horizontal = true;
        } else if (separatedY && !separatedX) {
          horizontal = false;
        } else {
          horizontal = Math.abs(dx) / Math.max(1, sources[i].width + sources[j].width) >=
            Math.abs(dy) / Math.max(1, sources[i].height + sources[j].height);
        }
        const first = (horizontal ? dx > 0 : dy > 0) ? i : j;
        const second = first === i ? j : i;
        const start = horizontal ? areas[first].left : areas[first].top;
        const end = horizontal ? areas[second].right : areas[second].bottom;
        if (end - start < 3) {
          continue;
        }
        const near = horizontal ? sources[first].right : sources[first].bottom;
        const far = horizontal ? sources[second].left : sources[second].top;
        let target: number;
        if (near <= far) {
          // 上游 (near + far) / 2 是 Int 整数除法
          target = Math.trunc((near + far) / 2);
        } else {
          const centers = horizontal ?
            sources[first].exactCenterX + sources[second].exactCenterX :
            sources[first].exactCenterY + sources[second].exactCenterY;
          target = Math.round(centers / 2);
        }
        const cut = clampInt(target, start + 1, end - 2);
        if (horizontal) {
          limits[first].right = Math.min(limits[first].right, cut);
          limits[second].left = Math.max(limits[second].left, cut + 1);
        } else {
          limits[first].bottom = Math.min(limits[first].bottom, cut);
          limits[second].top = Math.max(limits[second].top, cut + 1);
        }
      }
    }
    const regions: MangaTranslatedRegion[] = [];
    for (let index = 0; index < plan.regions.length; index++) {
      const region = plan.regions[index];
      const area = new MangaPixelRect(areas[index].left, areas[index].top, areas[index].right,
        areas[index].bottom);
      if (!area.intersect(limits[index]) || area.sameAs(areas[index])) {
        regions.push(region);
        continue;
      }
      regions.push(withLayoutBox(region, new MangaTextBox(
        (area.left + 0.01) * 1000 / width, (area.top + 0.01) * 1000 / height,
        area.right * 1000 / width, area.bottom * 1000 / height)));
    }
    return makePlanLike(plan, regions);
  }

  /** 每个擦除锚点各自算一个搜索矩形：字形厚度决定外扩量，竖排/横排看的是不同的边。 */
  static eraseRects(region: MangaTranslatedRegion, width: number, height: number): MangaShapeRect[] {
    const source = mangaTextBoxPixels(region.textBox, width, height);
    const anchors = region.eraseBoxes.map((box: MangaTextBox): MangaShapeRect =>
      mangaTextBoxPixels(box, width, height));
    if (anchors.length === 0) {
      // 上游 anchors.minOf 在空集合上抛错；eraseBoxes 默认 [textBox]，空集合属非法输入
      return [];
    }
    let top = anchors[0].top;
    let bottom = anchors[0].bottom;
    let left = anchors[0].left;
    let right = anchors[0].right;
    for (const anchor of anchors) {
      top = Math.min(top, anchor.top);
      bottom = Math.max(bottom, anchor.bottom);
      left = Math.min(left, anchor.left);
      right = Math.max(right, anchor.right);
    }
    const result: MangaShapeRect[] = [];
    for (const anchor of anchors) {
      const glyphSize = MangaPageComposer.erasureGlyphSize(region, height);
      let thickness: number;
      if (glyphSize !== null) {
        thickness = Math.max(Math.round(glyphSize), 1);
      } else {
        thickness = Math.max(region.vertical ? anchor.width : anchor.height, 1);
      }
      // 紧裁会把弯曲轮廓切成字形大小的碎片；这里取足够的连通形状上下文，本身不是矩形掩码。
      let pad: number;
      if (glyphSize !== null) {
        pad = clampInt(Math.round(thickness * 2), 16, 64);
      } else {
        pad = clampInt(Math.round(thickness * 0.25), 3, 32);
      }
      // 搜索完整源行/列，而不只是 OCR 行识别出的跨度；包络内仍要求源墨迹证据。
      const l = (!region.vertical || anchor.left === left) ? Math.min(source.left, anchor.left) : anchor.left;
      const r = (!region.vertical || anchor.right === right) ? Math.max(source.right, anchor.right) : anchor.right;
      const t = (region.vertical || anchor.top === top) ? Math.min(source.top, anchor.top) : anchor.top;
      const b = (region.vertical || anchor.bottom === bottom) ? Math.max(source.bottom, anchor.bottom) : anchor.bottom;
      result.push(new MangaShapeRect(Math.max(0, l - pad), Math.max(0, t - pad),
        Math.min(width, r + pad), Math.min(height, b + pad)));
    }
    return result;
  }

  /** 上游 erasureGlyphSize：有字体测量才认 sourceFontSize，否则退回 AI 排版字号；都按图高归一化。 */
  private static erasureGlyphSize(region: MangaTranslatedRegion, height: number): number | null {
    let size: number | null = region.sourceFontSize;
    if (region.fontMeasurement === null) {
      size = null;
    }
    if (size === null && region.typesetting !== null) {
      size = region.typesetting.fontSize;
    }
    return size === null ? null : size * height / 1000;
  }

  /**
   * 上游 erasureMask（239-240）：整页大小的掩膜，靠 erase(maskOnly=...) 填。
   * protectedRects 是调用方给的「不许擦」矩形（上游同名参数），语义与 erase 完全一致。
   */
  static erasureMask(bitmap: image.PixelMap, plan: MangaTranslationPlan,
    protectedRects: MangaShapeRect[] = []): boolean[] {
    const info = bitmap.getImageInfoSync();
    const mask = new Array<boolean>(info.size.width * info.size.height).fill(false);
    MangaPageComposer.erase(bitmap, plan, false, protectedRects, mask, null);
    return mask;
  }

  /**
   * 上游 erase（242-255）：逐区域、逐擦除框调用 eraseRect。所有像素都写进同一张 PixelMap。
   * 关键不变量：
   *  1. maskOnly 非 null 时**一个像素都不写回**（只填掩膜），故本端在最后统一决定是否落盘；
   *  2. neighbors = protectedRects + 其它区域的 textBox（含自己以外的全部区域，顺序即上游 filter 顺序）；
   *  3. allowed 来自 bubbleShape 的栅格化（MangaContainerGeometry.raster），为 null 表示不受气泡约束；
   *  4. localAnchor / source / protectedAreas 都**减掉 area 左上角**再传给 eraseRect（局部坐标）。
   */
  static erase(bitmap: image.PixelMap, plan: MangaTranslationPlan, patch: boolean = false,
    protectedRects: MangaShapeRect[] = [], maskOnly: boolean[] | null = null,
    coverage: boolean[] | null = null): void {
    const buffer = mangaPixelBufferFromPixelMapSync(bitmap);
    MangaPageComposer.eraseBuffer(buffer, plan, patch, protectedRects, maskOnly, coverage);
    if (maskOnly === null) {
      mangaPixelBufferWriteToPixelMapSync(buffer, bitmap);
    }
  }

  /**
   * 上游 eraseSharedBackground（312-332）：每个区域都在**同一张原图**上单独擦一遍（各拿一份副本），
   * 只把该区域被选中的像素合进 output，再用 MangaBackgroundContacts 磨平区域之间的接触缝。
   * 上游用 Bitmap.createBitmap 造 layer；本端用同一份 ARGB 缓冲的副本（MangaPixelBuffer），
   * 语义等价且不需要平台建图权限。
   */
  static eraseSharedBackground(bitmap: image.PixelMap, plan: MangaTranslationPlan, patch: boolean,
    protectedRects: MangaShapeRect[]): void {
    const buffer = mangaPixelBufferFromPixelMapSync(bitmap);
    const width = buffer.width;
    const height = buffer.height;
    const original = buffer.pixels.slice();
    const output = original.slice();
    const contacts = new MangaBackgroundContacts(width, height);
    for (const region of plan.regions) {
      const layer = new MangaPixelBuffer(width, height, original.slice(), buffer.alphaType);
      const mask = new Array<boolean>(original.length).fill(false);
      const neighbors: MangaShapeRect[] = [];
      for (const protectedRect of protectedRects) {
        neighbors.push(protectedRect);
      }
      for (const other of plan.regions) {
        if (other !== region) {
          neighbors.push(mangaTextBoxPixels(other.textBox, width, height));
        }
      }
      MangaPageComposer.eraseBuffer(layer, new MangaTranslationPlan([region]), patch, neighbors, mask, null);
      const colors = layer.pixels;
      for (let index = 0; index < mask.length; index++) {
        if (mask[index]) {
          output[index] = colors[index];
        }
      }
      contacts.add(mask);
    }
    contacts.blend(output);
    mangaPixelBufferSetPixels(buffer, output, 0, width, 0, 0, width, height);
    mangaPixelBufferWriteToPixelMapSync(buffer, bitmap);
  }

  /**
   * 上游 draw(bitmap, plan, patch, fontScale, protectedRects)（334-344）：逐 region 选排版器落字。
   *  - region.typesetting != null -> MangaAiTypesetter.draw（AI 排版通道，已落地）；
   *  - 否则 bg = background(bitmap, textBox.pixels(w, h))（samplePadding 用上游默认 3）
   *    + originalSize = sourceFontSize?.let { it * h / 1000 } ?: sourceSize(bitmap, region)
   *    -> MangaOverlayTypesetter.draw（③ 画字通道，已落地）。
   * 三项依赖（读像素 / background / 两个排版器）本轮之前都已落地，原先抛错只是因为这里没接线。
   *
   * 循环 import 说明：本文件反向 import ./MangaAiTypesetter 与 ./MangaOverlayTypesetter，而两者本来就 import 本文件
   * （两者之间也互相 import：MangaAiTypesetter 取 MangaTextLayoutException、MangaOverlayTypesetter 取
   * MangaAiDrawingMeasurer）。三处引用全部只发生在方法体内，没有模块级求值依赖，与既有那条环同型。
   */
  static draw(bitmap: image.PixelMap, plan: MangaTranslationPlan, patch: boolean, fontScale: number,
    protectedRects: MangaShapeRect[] = []): void {
    // 上游 bitmap.width / height -> PixelMap.getImageInfoSync().size（同本文件 prepare / anchor 的取法）。
    const size = bitmap.getImageInfoSync().size;
    const width = size.width;
    const height = size.height;
    for (const region of plan.regions) {
      if (region.typesetting !== null) {
        MangaAiTypesetter.draw(bitmap, region, fontScale, patch, protectedRects);
        continue;
      }
      const bg: number = MangaPageComposer.background(bitmap, mangaTextBoxPixels(region.textBox, width, height));
      const originalSize: number = region.sourceFontSize !== null ? region.sourceFontSize * height / 1000
        : MangaPageComposer.sourceSize(bitmap, region);
      MangaOverlayTypesetter.draw(bitmap, region, originalSize, fontScale, patch, bg, protectedRects);
    }
  }

  /**
   * 上游 sourceSize（345-411）：源字号估计。两条分支：
   *  1. region.sourceLines 非空 -> 用每行的 quad 边长（横向边算字形高、纵向边算沿文长度）走
   *     translationSourceGlyphHeight；
   *  2. 否则按每个 eraseBox 的墨迹投影（行/列方向的占用跨度）取中位数，再叠加 8 邻域连通域
   *     componentSpan 只在差异大时纠偏；都测不出时用保守估计（不拿整块高度当单个字）。
   *
   * A 类偏差：上游在 eraseBoxes 为空时 `(sourceLines + size - 1) / size` 会抛 ArithmeticException；
   *   本端显式抛同文案的 Error（不静默跳过，也不编一个默认值）。
   */
  static sourceSize(bitmap: image.PixelMap, region: MangaTranslatedRegion): number {
    const buffer = mangaPixelBufferFromPixelMapSync(bitmap);
    const width = buffer.width;
    const height = buffer.height;
    if (region.sourceLines.length > 0) {
      const lines: MangaShapeRect[] = [];
      for (const line of region.sourceLines) {
        lines.push(mangaTextBoxPixels(line.bounds, width, height));
      }
      const edges: (number[] | null)[] = [];
      for (const line of region.sourceLines) {
        edges.push(line.quad === null ? null : mangaTextQuadEdgeLengths(line.quad, width, height));
      }
      const lineHeights: number[] = [];
      const lineLengths: number[] = [];
      for (let index = 0; index < lines.length; index++) {
        const edge = edges[index];
        if (edge === null) {
          lineHeights.push(region.vertical ? lines[index].width : lines[index].height);
          lineLengths.push(lines[index].height);
        } else {
          lineHeights.push(mangaRoundInt(region.vertical ? edge[0] : edge[1]));
          lineLengths.push(mangaRoundInt(edge[1]));
        }
      }
      const glyphCount = region.vertical ? mangaNonWhitespaceCodePoints(region.original) : 0;
      return translationSourceGlyphHeight(lineHeights, 1, glyphCount, lineLengths);
    }
    const cjk = mangaTextVertical(region.original, true);
    const sourceLineCount = Math.max(mangaNonBlankLineCount(region.original), 1);
    if (region.eraseBoxes.length === 0) {
      throw new Error('sourceSize requires a non-empty eraseBoxes list');
    }
    const linesPerMask = Math.max(Math.trunc((sourceLineCount + region.eraseBoxes.length - 1) /
      region.eraseBoxes.length), 1);
    const sizes: number[] = [];
    for (const box of region.eraseBoxes) {
      const rect = mangaTextBoxPixels(box, width, height);
      const area = rect.width * rect.height;
      if (area > 1024 * 1024) {
        continue;
      }
      const colors = new Array<number>(area).fill(0);
      mangaPixelBufferGetPixels(buffer, colors, 0, rect.width, rect.left, rect.top, rect.width, rect.height);
      const bg = MangaPageComposer.backgroundOf(buffer, rect, 3);
      const length = region.vertical ? rect.width : rect.height;
      const occupied = new Array<boolean>(length).fill(false);
      for (let index = 0; index < colors.length; index++) {
        if (mangaInkContrast(colors[index], bg, 48)) {
          occupied[region.vertical ? index % rect.width : Math.trunc(index / rect.width)] = true;
        }
      }
      let first = -1;
      let last = -1;
      for (let index = 0; index < occupied.length; index++) {
        if (occupied[index]) {
          if (first < 0) {
            first = index;
          }
          last = index;
        }
      }
      if (first < 0) {
        continue;
      }
      const runs: number[] = [];
      let start = -1;
      let previous = -1;
      const gap = Math.min(Math.max(1, Math.trunc(Math.min(rect.width, rect.height) / 16)), 4);
      for (let index = 0; index < occupied.length; index++) {
        if (occupied[index]) {
          if (start >= 0 && index - previous > gap + 1) {
            runs.push(previous - start + 1);
            start = -1;
          }
          if (start < 0) {
            start = index;
          }
          previous = index;
        }
      }
      if (start >= 0) {
        runs.push(previous - start + 1);
      }
      const ordered = runs.slice().sort((left: number, right: number): number => left - right);
      let projection = ordered[Math.trunc(ordered.length / 2)];
      if (linesPerMask > 1) {
        projection = Math.min(projection, (last - first + 1) / linesPerMask);
      }
      const component = MangaPageComposer.componentSpan(colors, rect.width, rect.height, bg, region.vertical, cjk);
      if (component !== null) {
        // 紧排的多行可能被并成一条投影；CJK 的偏旁又会把单字拆开，只有差异大时才采信连通域。
        projection = projection > Math.max(component * 1.7, component + 3) ? component
          : Math.max(projection, component);
      }
      sizes.push(projection);
    }
    if (sizes.length > 0) {
      sizes.sort((left: number, right: number): number => left - right);
      const thickness = sizes[Math.trunc(sizes.length / 2)];
      if (!region.vertical) {
        return thickness;
      }
      const rounded: number[] = [];
      for (const size of sizes) {
        rounded.push(mangaRoundInt(size));
      }
      const boxHeights: number[] = [];
      for (const box of region.eraseBoxes) {
        boxHeights.push(mangaTextBoxPixels(box, width, height).height);
      }
      return translationSourceGlyphHeight(rounded, mangaRoundInt(thickness),
        mangaNonWhitespaceCodePoints(region.original), boxHeights, thickness);
    }
    // 测不出墨迹时是低置信估计，不是「整块高度当一个字」的许可。
    const textRect = mangaTextBoxPixels(region.textBox, width, height);
    let longest = 1;
    const textLines = region.original.split('\n');
    for (const line of textLines) {
      if (mangaIsBlank(line)) {
        continue;
      }
      longest = Math.max(longest, mangaCodePointCount(line));
    }
    const extent = region.vertical ? textRect.height : textRect.width;
    const minor = region.vertical ? textRect.width : textRect.height;
    const estimate = Math.min(minor / sourceLineCount, extent / (longest * (cjk ? 1 : 0.6)));
    return Math.max(Math.min(estimate, Math.min(width, height) * 0.04), 0.5);
  }

  /**
   * 上游 private fun componentSpan（413-447）：8 邻域墨迹连通域，按跨度升序累加像素数，
   * 到总像素 75% 处返回该跨度；没有连通域返回 null。cjk 的「一 / 丨」特判：跨度 <= 3 且横向 >= 3 倍时取横向。
   */
  private static componentSpan(colors: number[], width: number, height: number, background: number,
    vertical: boolean, cjk: boolean): number | null {
    const seen = new Array<boolean>(colors.length).fill(false);
    const queue = new Array<number>(colors.length).fill(0);
    const spans: number[] = [];
    const pixels: number[] = [];
    for (let seed = 0; seed < colors.length; seed++) {
      if (seen[seed] || !mangaInkContrast(colors[seed], background, 48)) {
        continue;
      }
      let head = 0;
      let tail = 1;
      queue[0] = seed;
      seen[seed] = true;
      let left = width;
      let top = height;
      let right = 0;
      let bottom = 0;
      while (head < tail) {
        const index = queue[head];
        head++;
        const x = index % width;
        const y = Math.trunc(index / width);
        left = Math.min(left, x);
        right = Math.max(right, x + 1);
        top = Math.min(top, y);
        bottom = Math.max(bottom, y + 1);
        for (let dy = -1; dy <= 1; dy++) {
          for (let dx = -1; dx <= 1; dx++) {
            const nx = x + dx;
            const ny = y + dy;
            if (nx < 0 || nx >= width || ny < 0 || ny >= height) {
              continue;
            }
            const next = ny * width + nx;
            if (!seen[next] && mangaInkContrast(colors[next], background, 48)) {
              seen[next] = true;
              queue[tail] = next;
              tail++;
            }
          }
        }
      }
      if (tail < 2) {
        continue;
      }
      let span = vertical ? right - left : bottom - top;
      const cross = vertical ? bottom - top : right - left;
      if (cjk && span <= 3 && cross >= span * 3) {
        span = cross;
      }
      spans.push(span);
      pixels.push(tail);
    }
    if (spans.length === 0) {
      return null;
    }
    let total = 0;
    for (const count of pixels) {
      total += count;
    }
    const target = total * 0.75;
    const order: number[] = [];
    for (let index = 0; index < spans.length; index++) {
      order.push(index);
    }
    // 上游 sortedBy 是稳定排序：跨度相同的连通域保持发现顺序。
    order.sort((a: number, b: number): number => spans[a] === spans[b] ? a - b : spans[a] - spans[b]);
    let accumulated = 0;
    for (const index of order) {
      accumulated += pixels[index];
      if (accumulated >= target) {
        return spans[index];
      }
    }
    return spans[order[order.length - 1]];
  }

  /**
   * 上游 background（448-463）：在矩形**外扩 pad** 的边框上按 32 等分步进采样，取出现次数最多的
   * 0xFFF0F0F0 掩码桶（复色近似），返回该桶第一次出现时的原色；采不到样本返回白色。
   * 采样步长 max(1, len/32) 是 Int 整数除法；桶 key 是 color and 0xFFF0F0F0（不是 >> 4）。
   */
  static background(bitmap: image.PixelMap, rect: MangaShapeRect, samplePadding: number = 3): number {
    return MangaPageComposer.backgroundIn(mangaPixelBufferFromPixelMapSync(bitmap), rect, samplePadding);
  }

  /**
   * background 的**缓冲级入口**（本端附加，上游没有这个签名）：算法与采样口径完全一致，只是省掉一次
   * fromPixelMapSync，供已持有 MangaPixelBuffer 的调用方（attach / refineMangaLettering /
   * measureMangaSourceColumns / erase 内部路径）复用。不是替身，不改变任何判据。
   */
  static backgroundIn(buffer: MangaPixelBuffer, rect: MangaShapeRect, samplePadding: number = 3): number {
    return MangaPageComposer.backgroundOf(buffer, rect, samplePadding);
  }

  /** coerceIn(min, max) 的浮点版（min <= max 由调用点保证）。 */
  private static clampFloat(value: number, minimum: number, maximum: number): number {
    return Math.min(Math.max(value, minimum), maximum);
  }

  /** 上游 Bitmap.getPixel(x, y) or Color.BLACK：读单点并强制补上 alpha 位（Color.BLACK = 0xFF000000）。 */
  private static pixelAt(buffer: MangaPixelBuffer, x: number, y: number): number {
    return (mangaPixelBufferGetPixel(buffer, x, y) | mangaColorRgb(0, 0, 0)) | 0;
  }

  /** 上游 background 的缓冲级实现（decode 一次、多矩形复用；public background 只是它的取图包装）。 */
  private static backgroundOf(buffer: MangaPixelBuffer, rect: MangaShapeRect, samplePadding: number): number {
    const width = buffer.width;
    const height = buffer.height;
    const pad = samplePadding;
    const left = Math.max(rect.left - pad, 0);
    const right = Math.min(rect.right + pad, width - 1);
    const top = Math.max(rect.top - pad, 0);
    const bottom = Math.min(rect.bottom + pad, height - 1);
    const counts = new Map<number, number>();
    const representatives = new Map<number, number>();
    for (let x = left; x <= right; x += Math.max(1, Math.trunc((right - left) / 32))) {
      MangaPageComposer.collectSample(buffer, x, top, counts, representatives);
      MangaPageComposer.collectSample(buffer, x, bottom, counts, representatives);
    }
    for (let y = top; y <= bottom; y += Math.max(1, Math.trunc((bottom - top) / 32))) {
      MangaPageComposer.collectSample(buffer, left, y, counts, representatives);
      MangaPageComposer.collectSample(buffer, right, y, counts, representatives);
    }
    let bestKey = -1;
    let bestCount = -1;
    counts.forEach((count: number, key: number): void => {
      if (count > bestCount) {
        bestCount = count;
        bestKey = key;
      }
    });
    if (bestKey < 0) {
      return mangaColorRgb(255, 255, 255);
    }
    const representative = representatives.get(bestKey);
    return representative === undefined ? mangaColorRgb(255, 255, 255) : representative;
  }

  /** 上游 inner fun sample(x, y)：桶 key = color and 0xFFF0F0F0，代表色只记首次出现的原色。 */
  private static collectSample(buffer: MangaPixelBuffer, x: number, y: number, counts: Map<number, number>,
    representatives: Map<number, number>): void {
    const color = MangaPageComposer.pixelAt(buffer, x, y);
    const key = (color & 0xfff0f0f0) | 0;
    const previous = counts.get(key);
    counts.set(key, previous === undefined ? 1 : previous + 1);
    if (!representatives.has(key)) {
      representatives.set(key, color);
    }
  }

  /**
   * 上游 erase（242-255）的缓冲级实现：一次 decode 内按区域/擦除框逐块擦，供 erase 与
   * eraseSharedBackground 复用（后者对每个区域用一份原图副本，等价上游 Bitmap.createBitmap 的 layer）。
   */
  private static eraseBuffer(buffer: MangaPixelBuffer, plan: MangaTranslationPlan, patch: boolean,
    protectedRects: MangaShapeRect[], maskOnly: boolean[] | null, coverage: boolean[] | null): void {
    const width = buffer.width;
    const height = buffer.height;
    for (const region of plan.regions) {
      const neighbors: MangaShapeRect[] = [];
      for (const protectedRect of protectedRects) {
        neighbors.push(protectedRect);
      }
      for (const other of plan.regions) {
        if (other !== region) {
          neighbors.push(mangaTextBoxPixels(other.textBox, width, height));
        }
      }
      const areas = MangaPageComposer.eraseRects(region, width, height);
      const limit = Math.min(areas.length, region.eraseBoxes.length);
      for (let index = 0; index < limit; index++) {
        const area = areas[index];
        const anchorRect = mangaTextBoxPixels(region.eraseBoxes[index], width, height);
        let allowed: boolean[] | null = null;
        if (region.bubbleShape !== null) {
          allowed = MangaContainerGeometry.raster(region.bubbleShape, width, height, area);
        }
        const localAnchor = new MangaShapeRect(anchorRect.left - area.left, anchorRect.top - area.top,
          anchorRect.right - area.left, anchorRect.bottom - area.top);
        const sourceRect = mangaTextBoxPixels(region.textBox, width, height);
        const localSource = new MangaShapeRect(sourceRect.left - area.left, sourceRect.top - area.top,
          sourceRect.right - area.left, sourceRect.bottom - area.top);
        const protectedAreas: MangaShapeRect[] = [];
        for (const neighbor of neighbors) {
          if (MangaPixelRect.intersects(MangaPixelRect.of(neighbor), MangaPixelRect.of(area))) {
            protectedAreas.push(new MangaShapeRect(neighbor.left - area.left, neighbor.top - area.top,
              neighbor.right - area.left, neighbor.bottom - area.top));
          }
        }
        MangaPageComposer.eraseRect(buffer, area, localAnchor, localSource, region.vertical, allowed,
          protectedAreas, mangaCodePointCount(region.original), patch,
          MangaPageComposer.erasureGlyphSize(region, height), maskOnly, coverage);
      }
    }
  }

  /**
   * 上游 private fun eraseRect（257-309）：像素级擦除内核。
   * 四条出口（顺序与上游一致，改顺序会改变掩膜/覆盖率/落盘结果）：
   *  1. grown 全假 -> 直接返回（不动像素、不写 coverage/maskOnly）；
   *  2. coverage/maskOnly 只打标记不落盘；patch=true 时把选中像素涂成背景色；
   *  3. 多源填充：先收集「已知背景」像素（!grown 且 非墨迹），一个都没有就把 grown 全涂成 bg；
   *  4. 否则 4 邻域 BFS 把最近的非墨迹像素值传播到 grown 区域，再整块写回。
   * 静默数值差异：glyphSize != null 时已知像素判据的阈值是 64（不是 25），别混。
   */
  private static eraseRect(buffer: MangaPixelBuffer, rect: MangaShapeRect, anchor: MangaShapeRect,
    source: MangaShapeRect, vertical: boolean, allowed: boolean[] | null, protectedAreas: MangaShapeRect[],
    characters: number, patch: boolean, glyphSize: number | null, maskOnly: boolean[] | null,
    coverage: boolean[] | null): void {
    const w = rect.width;
    const h = rect.height;
    if (w <= 0 || h <= 0) {
      return;
    }
    const colors = new Array<number>(w * h).fill(0);
    mangaPixelBufferGetPixels(buffer, colors, 0, w, rect.left, rect.top, w, h);
    // 背景在源字形**紧邻外侧**采样（pad=1），不是在加过 pad 的搜索 ROI 外侧。
    const background = glyphSize === null ? MangaPageComposer.backgroundOf(buffer, rect, 3)
      : MangaPageComposer.backgroundOf(buffer, new MangaShapeRect(source.left + rect.left,
        source.top + rect.top, source.right + rect.left, source.bottom + rect.top), 1);
    const inkMask = new Array<boolean>(colors.length).fill(false);
    for (let index = 0; index < colors.length; index++) {
      inkMask[index] = mangaInkContrast(colors[index], background, 25);
    }
    const grown = mangaSourceInkCoverage(colors, w, h, background, anchor, source, vertical, allowed,
      protectedAreas, characters, patch, glyphSize);
    let anySelected = false;
    for (const selected of grown) {
      if (selected) {
        anySelected = true;
        break;
      }
    }
    if (!anySelected) {
      return;
    }
    if (coverage !== null) {
      for (let index = 0; index < grown.length; index++) {
        if (grown[index]) {
          coverage[(rect.top + Math.trunc(index / w)) * buffer.width + rect.left + index % w] = true;
        }
      }
    }
    if (maskOnly !== null) {
      for (let index = 0; index < grown.length; index++) {
        if (grown[index]) {
          maskOnly[(rect.top + Math.trunc(index / w)) * buffer.width + rect.left + index % w] = true;
        }
      }
      return;
    }
    if (patch) {
      for (let index = 0; index < colors.length; index++) {
        if (grown[index]) {
          colors[index] = background;
        }
      }
      mangaPixelBufferSetPixels(buffer, colors, 0, w, rect.left, rect.top, w, h);
      return;
    }
    const queue = new Array<number>(colors.length).fill(0);
    const visited = new Array<boolean>(grown.length).fill(false);
    for (let index = 0; index < grown.length; index++) {
      visited[index] = !grown[index];
    }
    let head = 0;
    let tail = 0;
    for (let index = 0; index < visited.length; index++) {
      if (visited[index] && (!inkMask[index] || (glyphSize !== null &&
        !mangaInkContrast(colors[index], background, 64)))) {
        queue[tail] = index;
        tail++;
      }
    }
    if (tail === 0) {
      // 紧裁的实心字块也没有「已知外背景」：整块涂成背景色，而不是按密度阈值放手不改。
      const replaced = new Array<number>(colors.length).fill(0);
      for (let index = 0; index < colors.length; index++) {
        replaced[index] = grown[index] ? background : colors[index];
      }
      mangaPixelBufferSetPixels(buffer, replaced, 0, w, rect.left, rect.top, w, h);
      return;
    }
    while (head < tail) {
      const index = queue[head];
      head++;
      const x = index % w;
      const y = Math.trunc(index / w);
      if (x > 0 && !visited[index - 1]) {
        visited[index - 1] = true;
        colors[index - 1] = colors[index];
        queue[tail] = index - 1;
        tail++;
      }
      if (x + 1 < w && !visited[index + 1]) {
        visited[index + 1] = true;
        colors[index + 1] = colors[index];
        queue[tail] = index + 1;
        tail++;
      }
      if (y > 0 && !visited[index - w]) {
        visited[index - w] = true;
        colors[index - w] = colors[index];
        queue[tail] = index - w;
        tail++;
      }
      if (y + 1 < h && !visited[index + w]) {
        visited[index + w] = true;
        colors[index + w] = colors[index];
        queue[tail] = index + w;
        tail++;
      }
    }
    mangaPixelBufferSetPixels(buffer, colors, 0, w, rect.left, rect.top, w, h);
  }
  /**
   * 上游 private fun luminance(color: Int)：(r*299 + g*587 + b*114) / 1000，整数除法。
   * 上游本文件内**没有任何调用点**（死函数），保留以对齐文件结构；同式在
   * MangaBubbleBackgroundStatistics.ets 已导出为 mangaBubbleLuminanceOfColor（上游同样两份私有实现）。
   */
  private static luminance(color: number): number {
    const value = color >>> 0;
    const red = (value >>> 16) & 0xff;
    const green = (value >>> 8) & 0xff;
    const blue = value & 0xff;
    return Math.floor((red * 299 + green * 587 + blue * 114) / 1000);
  }
}
/** Kotlin roundToInt()：floor(x + 0.5)（不是银行家舍入，也不是单边 floor/ceil）。 */
function mangaRoundInt(value: number): number {
  return Math.trunc(Math.floor(value + 0.5));
}

/** 上游 text.codePointCount(0, text.length)：代理对按 1 个码点计。 */
function mangaCodePointCount(text: string): number {
  let count = 0;
  let index = 0;
  while (index < text.length) {
    const code = text.codePointAt(index);
    index += code !== undefined && code > 0xffff ? 2 : 1;
    count++;
  }
  return count;
}

/** 上游 codePoints().filter { !Character.isWhitespace(it) }.count()（Java 口径）。 */
function mangaNonWhitespaceCodePoints(text: string): number {
  let count = 0;
  let index = 0;
  while (index < text.length) {
    const code = text.codePointAt(index);
    if (code === undefined) {
      break;
    }
    index += code > 0xffff ? 2 : 1;
    if (!mangaJavaIsWhitespace(code)) {
      count++;
    }
  }
  return count;
}

/**
 * java.lang.Character.isWhitespace 的常用子集：含 0x1C-0x1F 与 U+3000 / U+2000..U+200A / U+205F，
 * 排除 U+00A0 / U+2007 / U+202F 三个非断空格（上游此处用 isWhitespace，不是 Kotlin Char.isWhitespace）。
 */
function mangaJavaIsWhitespace(code: number): boolean {
  if (code === 0x20 || (code >= 0x09 && code <= 0x0d) || (code >= 0x1c && code <= 0x1f)) {
    return true;
  }
  if (code === 0x1680 || (code >= 0x2000 && code <= 0x2006) || (code >= 0x2008 && code <= 0x200a)) {
    return true;
  }
  return code === 0x2028 || code === 0x2029 || code === 0x205f || code === 0x3000;
}

/** Kotlin String.isBlank()：空串，或每个 UTF-16 单元都是 Java 空白。 */
function mangaIsBlank(text: string): boolean {
  if (text.length === 0) {
    return true;
  }
  for (let index = 0; index < text.length; index++) {
    if (!mangaJavaIsWhitespace(text.charCodeAt(index))) {
      return false;
    }
  }
  return true;
}

/** 上游 original.lines().count { it.isNotBlank() }：按 LF 切行后统计非空行数。 */
function mangaNonBlankLineCount(text: string): number {
  let count = 0;
  for (const line of text.split('\n')) {
    if (!mangaIsBlank(line)) {
      count++;
    }
  }
  return count;
}

