/**
 * MangaPageComposer —— 上游 data/repository/manga/translation/MangaPageComposer.kt（465 行）逐项复刻。
 * 判据：本地像素操作（擦除 / 绘制 / 背景估计）与布局几何。**纯计算真实现 + 不变量 oracle；像素部分只留签名 + TODO**。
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
 *  | prepare(bitmap, ...)              | 像素（attach / 排版器 / 像素细化）  | 只留签名 + TODO                    |
 *  | anchor(bitmap, plan)              | 像素（sourceSize 读像素）           | 只留签名 + TODO                    |
 *  | planLayout(bitmap, plan, scale)   | 像素（读空白条像素 + fitsAtSize）   | 只留签名 + TODO                    |
 *  | erasureMask(bitmap, plan, ...)    | 像素（走 erase 的 maskOnly）        | 只留签名 + TODO                    |
 *  | erase(bitmap, plan, ...)          | 像素（getPixels / setPixels）       | 只留签名 + TODO                    |
 *  | eraseRect(...)（private）         | 像素（填充传播 + 背景取样）         | 只在注释里保留签名与依赖            |
 *  | eraseSharedBackground(...)        | 像素（Bitmap.createBitmap 合成）    | 只留签名 + TODO                    |
 *  | draw(bitmap, plan, ...)           | 像素绘制（排版器画字）              | 只留签名 + TODO                    |
 *  | sourceSize(bitmap, region)        | 像素（读像素 + 连通域）             | 只留签名 + TODO                    |
 *  | componentSpan(...)（private）     | 纯计算，但唯一调用方是像素层        | 只在注释里保留签名与理由            |
 *  | background(bitmap, rect, pad)     | 像素（getPixel 取样）               | 只留签名 + TODO                    |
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
 * TODO(像素层)：9 个公开像素成员只留签名并抛 TODO，缺口是平台能力与未落地依赖，不是算术——
 *   ① Bitmap.getPixels / setPixels / getPixel 的等价读写像素接口（PixelMap readPixelsToBuffer + 写回）；
 *   ② MangaBubbleMaskAnalyzer（MangaBubbleMaskAnalyzer.kt 未落地）；
 *   ③ MangaAiTypesetter.draw 已落地（MangaAiTypesetter.ets:566，bitmap 参数在该文件里先按 object 占位）；
 *      MangaTextTypesetter.vertical 与 MangaOverlayTypesetter.fitsAtSize 仍未落地（无对应 .ets）；
 *   ④ translationSourceGlyphHeight（MangaOverlayFontPolicy.kt 未落地）；
 *   ⑤ mangaInkContrast（MangaLetteringGeometry.kt 的私有函数，本仓 MangaSourceInkCleanup.ets 内亦为模块私有，未导出）；
 *   ⑥ mangaSourceInkCoverage（MangaSourceInkCleanup.ets 已实现，签名兼容）；
 *   ⑦ MangaBackgroundContacts（MangaBackgroundGroups.ets 已实现）；
 *   ⑧ MangaContainerGeometry.attach / raster（本批：raster 已实现，attach 留 TODO）。
 */
import { image } from '@kit.ImageKit';
import {
  MangaBubbleSource, MangaTextBox, MangaTranslatedRegion, MangaTranslationPlan
} from '../../../../domain/model/manga/MangaTranslation';
import { MangaBubbleDetection } from './MangaBubbleDetection';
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
   * TODO(像素层)：见文件头 TODO ① ② ③ ⑤ ⑧。上游流程（供补齐时对照）：
   *  竖排且无 sourceColumnCount -> 补列数（mangaSourceColumnCount ?: measureMangaSourceColumns）；
   *  全部 region 都有 typesetting -> 只做气泡遮罩（attach + outlineBubbleShapes）+ 还原 AI layoutBox + separateLayouts；
   *  localGeometryVersion >= GEOMETRY_VERSION -> 原样返回；否则清 sourceFontSize / bubbleShape 后
   *  recoverMangaBubbles -> refineMangaLettering -> attach -> anchor -> planLayout -> constrainMangaAiSafety -> validate。
   */
  static prepare(bitmap: image.PixelMap, input: MangaTranslationPlan,
    containers: MangaBubbleDetection[] = [], fontScale: number = 1,
    bubbleSource: MangaBubbleSource = MangaBubbleSource.DEVICE): MangaTranslationPlan {
    throw new Error('TODO: MangaPageComposer.prepare 依赖 MangaContainerGeometry.attach + ' +
      'MangaBubbleMaskAnalyzer + MangaTextTypesetter + measureMangaSourceColumns，尚未落地');
  }

  /** TODO(像素层)：依赖 sourceSize（读像素）① ④ ⑤。 */
  static anchor(bitmap: image.PixelMap, plan: MangaTranslationPlan): MangaTranslationPlan {
    throw new Error('TODO: MangaPageComposer.anchor 依赖 MangaPageComposer.sourceSize（读像素 + 连通域），尚未落地');
  }

  /** TODO(像素层)：依赖 getPixels 空白条扫描 + MangaTextTypesetter.vertical + MangaOverlayTypesetter.fitsAtSize ③。 */
  static planLayout(bitmap: image.PixelMap, plan: MangaTranslationPlan,
    fontScale: number = 1): MangaTranslationPlan {
    throw new Error('TODO: MangaPageComposer.planLayout 依赖 Bitmap.getPixels 空白条扫描 + ' +
      'MangaTextTypesetter.vertical + MangaOverlayTypesetter.fitsAtSize，尚未落地');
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

  /** TODO(像素层)：依赖 erase(maskOnly) ①。 */
  static erasureMask(bitmap: image.PixelMap, plan: MangaTranslationPlan,
    protectedRects: MangaShapeRect[] = []): boolean[] {
    throw new Error('TODO: MangaPageComposer.erasureMask 依赖 erase(maskOnly) 的读像素实现，尚未落地');
  }

  /** TODO(像素层)：依赖 eraseRect（getPixels / setPixels / 背景填充传播）① ⑤ ⑥ ⑧。 */
  static erase(bitmap: image.PixelMap, plan: MangaTranslationPlan, patch: boolean = false,
    protectedRects: MangaShapeRect[] = [], maskOnly: boolean[] | null = null,
    coverage: boolean[] | null = null): void {
    throw new Error('TODO: MangaPageComposer.erase 依赖 Bitmap.getPixels/setPixels 等价接口 + ' +
      'mangaInkContrast + mangaSourceInkCoverage + MangaContainerGeometry.raster，尚未落地');
  }

  /** TODO(像素层)：依赖 Bitmap.createBitmap / getPixels / setPixels 与 MangaBackgroundContacts ⑦。 */
  static eraseSharedBackground(bitmap: image.PixelMap, plan: MangaTranslationPlan, patch: boolean,
    protectedRects: MangaShapeRect[]): void {
    throw new Error('TODO: MangaPageComposer.eraseSharedBackground 依赖 Bitmap.createBitmap 合成 + ' +
      'MangaBackgroundContacts.blend，尚未落地');
  }

  /** TODO(像素层绘制)：依赖 MangaAiTypesetter.draw / MangaOverlayTypesetter.draw ③。 */
  static draw(bitmap: image.PixelMap, plan: MangaTranslationPlan, patch: boolean, fontScale: number,
    protectedRects: MangaShapeRect[] = []): void {
    throw new Error('TODO: MangaPageComposer.draw 仍缺 MangaOverlayTypesetter.draw 与读像素接口（MangaAiTypesetter.draw 已落地）');
  }

  /** TODO(像素层)：依赖 getPixels + 连通域 + translationSourceGlyphHeight ① ④ ⑤。 */
  static sourceSize(bitmap: image.PixelMap, region: MangaTranslatedRegion): number {
    throw new Error('TODO: MangaPageComposer.sourceSize 依赖 Bitmap.getPixels 等价接口 + ' +
      'translationSourceGlyphHeight + mangaInkContrast，尚未落地');
  }

  /**
   * 上游 private fun componentSpan(colors, width, height, bg, vertical, cjk): Float?
   * 纯计算（IntArray 上的 8 邻域连通域 + 加权中位数），但**唯一调用方是像素层 sourceSize**，
   * 且内部逐像素用 mangaInkContrast——该函数在 MangaLetteringGeometry.kt 是私有，本仓 MangaSourceInkCleanup.ets
   * 里同样是模块私有且未导出。为不制造第二份墨迹判据（两份会静默分歧），此处只留签名与依赖，待 ⑤ 导出后补齐。
   */

  /** TODO(像素层)：依赖 Bitmap.getPixel ①；background 是 attach / eraseRect / planLayout / sourceSize 的公共前置。 */
  static background(bitmap: image.PixelMap, rect: MangaShapeRect, samplePadding: number = 3): number {
    throw new Error('TODO: MangaPageComposer.background 依赖 Bitmap.getPixel 等价接口，尚未落地');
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
