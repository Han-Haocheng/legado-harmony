/**
 * MangaBubbleGeometry —— 上游 data/repository/manga/translation/MangaBubbleGeometry.kt（219 行）逐项复刻。
 * 判据：本地轮廓推断（气泡掩膜 + 行跨段落）。**纯计算真实现 + 不变量 oracle；像素部分只留签名 + TODO**。
 * 上游注释（语义要保留）：An enclosed flat balloon is a stronger spatial anchor than a partial AI lettering box.
 *
 * 三层判类（docs/arkts-three-layer-spec.md §2 Q1：能脱离 UI 独立算 → 数据面 1:1 + oracle）：
 *  | 上游成员                                   | 判类                                       | 本文件状态                          |
 *  | recoverMangaBubbles(bitmap, plan, shapes)  | 像素（getPixels / background / anchor）     | 仍 TODO（只缺度量注入）              |
 *  | outlineBubbleShapes(bitmap, plan)          | 像素（复用 recoverMangaBubbles）            | 仍 TODO（同上一条）                  |
 *  | BubbleInterior.shape(id, w, h)             | 纯计算（行跨段落 runs 编码 + 归一化）       | 真实现（MangaBubbleInterior.shape）  |
 *  | BubbleInterior.lettering(bg, vertical)     | 纯计算（IntArray 扫描 + gap 合并 + 逐行贴合）| 真实现                             |
 *  | BubbleInterior.layout(region, imageHeight) | 纯计算（首尾细尾裁剪 + 候选面积/字号选择）   | 真实现（度量注入）                   |
 *  | findBubble(crop, pixels, ...)              | 纯计算（5x5 种子 + 4 邻域洪泛 + 打分）      | 真实现（mangaFindBubble）            |
 *  | recover 内局部 normalized(rect)            | 纯计算（left/top 加 0.01 的 0..1000 归一化）| 真实现（mangaNormalizeBubbleBox）    |
 *
 * TODO(像素层)：2 个公开成员仍留签名并抛 TODO。**像素能力已全部具备**（本轮接线后），只剩一条阻塞——
 *   ① getPixels 等价接口 —— 已具备：domain/reader/MangaPixelBuffer.ets 的
 *      mangaPixelBufferFromPixelMapSync + mangaPixelBufferGetPixels（同步、逐行 stride 口径同 Android）；
 *   ② MangaPageComposer.background —— 已接线（本轮）：getPixel 取样 + 0xFFF0F0F0 桶 + 32 等分边框采样；
 *   ③ MangaPageComposer.anchor —— 已接线（本轮）：内部走 sourceSize 的墨迹投影 + 连通域；
 *   ④ bitmap.width / bitmap.height —— 已具备：PixelMap getImageInfoSync().size；
 *   ⑤ recoverMangaBubbles 的 region.copy(...) —— 纯字段搬运，无平台依赖（见 MangaAiAnchors.ets 的私有助手判例）；
 *   ⑥ **仍缺（唯一阻塞）**：MangaBubbleInterior.layout 的 measurer —— 上游用进程级 textPaint()，本仓把字体
 *      度量抽成 MangaTextMeasurer 注入（MangaTextTypesetter.ets:92），atSize / fit 都必须吃度量对象；
 *      本函数签名 (bitmap, plan, withShapes) 里没有度量入口，加参数即改上游签名，故保持原签名 + TODO。
 * 纯内核（findBubble / lettering / layout / shape / normalized）已全部真实现；度量注入方案落地后，本文件只需
 * 补「取像素 + 搬字段」两段，不涉及任何算术改动。
 *
 * 静默数值差异（不报错只算错，审计先看这里）：
 *  1. `(rect.left + 0.01f) * 1000 / width` 的 +0.01f **只加在 left/top**，right/bottom 不加；
 *     两处归一化（掩膜包围盒与 layout 框）都必须同一口径，改成四边都加会让右/下边界偏移。
 *  2. 整数除法一律向零截断：`gap = (min(w,h) / 40)`、`edgeRows = min(w / 4, h / 20)`、
 *     `sx = seedLeft + (seedWidth - 1) * gx / 4 - crop.left`、`center = (bodyTop + bodyBottom) / 2`、
 *     `top = center - height / 2`。本文件所有操作数非负，trunc 与 floor 同值，但口径写 Math.trunc。
 *  3. `height = ((bodyBottom - bodyTop) * fraction).toInt()` 是 **Float 乘法后截断**，不是整数除法；
 *     写成 `(bodyBottom - bodyTop) / (1 / fraction)` 会在 0.3 / 0.7 这类分数上给出不同候选高度。
 *  4. `tail < bounds.width() * bounds.height() * 0.55f` 是 Int 与 Float 比较（不是整数乘法），
 *     漏掉小数会让气泡接受阈值从 55% 变成 55 倍这类静默错误。
 *  5. `ink > inside * 0.45f` 同样是整片墨迹占比的**严格大于**（等号放行），改 >= 会让满墨气泡被拒。
 *  6. `ink == 0` 与 `result.size > 128` 是两条独立拒绝条件，缺一条会产出空擦除或超量掩膜。
 *  7. `mask.inset(-1, -1)` 是**外扩**（负值即膨胀），外扩后必须逐行回检 `left[row] + 1` / `right[row] - 1`：
 *     弧形帽只有中间行过得去，漏掉逐行回检会把矩形掩膜盖到气泡外。
 *  8. `score = overlap / (1 + distance / hypot(global.w, global.h))` 的分母是 1 + 归一化距离，
 *     不是 distance / hypot 本身；两次 hypot 的自变量不同（中心距 vs 对角长）。
 *  9. `singleLetter` 的判据是 `codePoints().filter(Character.isLetterOrDigit).count() <= 2`：
 *     标点与空格不计入，且是**码点**计数（代理对算 1），不是 UTF-16 单元数。
 * 10. `maxByOrNull { width * height }` 取**首个**最大值（严格大于才换），JS 的 reduce 若用 >= 会取到最后一个。
 *
 * 形态差异：
 *  - private class BubbleInterior -> export class MangaBubbleInterior（ArkTS 无模块内可见性，导出仅为跨文件可见）；
 *    private fun BubbleInterior.shape 是该类的扩展函数 -> 同名方法 shape()；private fun findBubble ->
 *    export mangaFindBubble（加前缀避免与其它文件同名，沿用同目录 MangaBubbleMask* 的命名口径）；
 *  - android.graphics.Rect -> 对外 MangaShapeRect（只读）＋ 本文件私有 MangaBubbleRect（可变：上游在
 *    find / lettering 里对同一矩形原地 union / inset / offset / intersect，只读框无法照搬调用顺序）；
 *  - android.graphics.Bitmap -> image.PixelMap（平台替身口径见同目录 MangaPageComposer.ets 文件头）；
 *  - IntArray / BooleanArray -> number[] / boolean[]；`require(...)` -> throw new Error；
 *  - MangaTextTypesetter.atSize / fit 在本仓需**注入** MangaTextMeasurer（上游用进程级 paint），
 *    故 layout 多一个 measurer 参数：这是 C 类替身（度量绑定点），替身可证范围「拿到度量结果后的候选筛选」，
 *    替身失效范围「字体本身的行高/断行」，与 MangaAiTypesetter / MangaTextTypesetter 同一口径；
 *  - MangaTextTypesetter.vertical(...) -> 从 './MangaTextTypesetter' 导入同义导出 mangaTextVertical；
 *  - `checkNotNull(region.sourceFontSize)` -> 显式 null 检查 + throw（错误处理细节允许不同）；
 *  - 上游 layout 里 `(top until bottom).maxOf` 在空区间抛 NoSuchElementException，本端在候选高度 <= 0 时
 *    用 `continue` 跳过（A 类偏差，只影响上游本就会崩的退化输入）。
 */
import { image } from '@kit.ImageKit';
import {
  MangaBubbleShape, MangaTextBox, MangaTranslatedRegion, MangaTranslationPlan
} from '../../../../domain/model/manga/MangaTranslation';
import { MangaShapeRect } from './MangaShapeGeometry';
import { MangaTextLayout, MangaTextMeasurer, MangaTextTypesetter, mangaTextVertical } from './MangaTextTypesetter';

/** 上游 kotlin.math.min / max（Int）。 */
function mangaMinInt(a: number, b: number): number {
  return a < b ? a : b;
}

function mangaMaxInt(a: number, b: number): number {
  return a > b ? a : b;
}

/** 上游 coerceIn(min, max)（本处 min <= max 恒成立时与上游同值）。 */
function mangaClamp(value: number, minimum: number, maximum: number): number {
  return Math.min(Math.max(value, minimum), maximum);
}

/**
 * TODO(symbol: kotlin.math.hypot)
 * 上游两次 hypot 都是 Math.hypot 口径；本端退化为 sqrt(dx*dx + dy*dy)。本文件坐标量级 < 8192，
 * 不会触发 hypot 的溢出缩放保护，差异只在双精度末位且不改变任何比较结果（score 比较间隔远大于末位）。
 */
function mangaHypot(dx: number, dy: number): number {
  return Math.sqrt(dx * dx + dy * dy);
}

/**
 * TODO(symbol: mangaInkContrast) 上游 MangaLetteringGeometry.kt:13 的私有纯函数（该切片尚未落地）：
 * 单通道最大差 >= 阈值——不是三通道平均差，也不是亮度差（彩色字与背景等亮度时仍能判出）。
 * 与同目录 MangaAiTypesetter.ets / MangaSourceInkCleanup.ets 的私有同名副本同一口径；
 * 待 owner 切片导出后统一改 import（本卡片写域不含那两个文件）。
 */
function mangaInkContrast(color: number, background: number, threshold: number): boolean {
  const red = Math.abs(((color >>> 16) & 0xff) - ((background >>> 16) & 0xff));
  const green = Math.abs(((color >>> 8) & 0xff) - ((background >>> 8) & 0xff));
  const blue = Math.abs((color & 0xff) - (background & 0xff));
  return Math.max(red, Math.max(green, blue)) >= threshold;
}

/** TODO(symbol: Character.isLetterOrDigit) 码位区段的有界替身（拉丁 / 拉丁补充 / 希腊 / 西里尔 / 中日韩 / 韩文 / 全角 / 数字）。 */
function mangaIsLetterOrDigit(point: number): boolean {
  if ((point >= 0x41 && point <= 0x5a) || (point >= 0x61 && point <= 0x7a)) {
    return true;
  }
  if (point === 0xaa || point === 0xb5 || point === 0xba) {
    return true;
  }
  if ((point >= 0xc0 && point <= 0xd6) || (point >= 0xd8 && point <= 0xf6) || (point >= 0xf8 && point <= 0x2ff)) {
    return true;
  }
  if ((point >= 0x370 && point <= 0x3ff) || (point >= 0x400 && point <= 0x52f)) {
    return true;
  }
  if (point >= 0x1f00 && point <= 0x1fff) {
    return true;
  }
  if ((point >= 0x3400 && point <= 0x4dbf) || (point >= 0x4e00 && point <= 0x9fff) ||
    (point >= 0xf900 && point <= 0xfaff) || (point >= 0x20000 && point <= 0x2fa1f)) {
    return true;
  }
  if (point >= 0x3040 && point <= 0x309f) {
    return true;
  }
  if ((point >= 0x30a0 && point <= 0x30ff) || (point >= 0x31f0 && point <= 0x31ff) ||
    (point >= 0xff66 && point <= 0xff9d)) {
    return true;
  }
  if ((point >= 0x1100 && point <= 0x11ff) || (point >= 0x3130 && point <= 0x318f) ||
    (point >= 0xa960 && point <= 0xa97f) || (point >= 0xac00 && point <= 0xd7a3) ||
    (point >= 0xd7b0 && point <= 0xd7ff)) {
    return true;
  }
  if ((point >= 0xff21 && point <= 0xff3a) || (point >= 0xff41 && point <= 0xff5a)) {
    return true;
  }
  return (point >= 0x30 && point <= 0x39) || (point >= 0xff10 && point <= 0xff19);
}

/**
 * android.graphics.Rect 的私有可变替身。
 * 同目录 MangaPageComposer.ets 亦持有同类私有替身：上游对同一个 Rect 反复原地改写，只读的 MangaShapeRect
 * 无法照搬调用顺序，而 Android Rect 不是本仓可共用的导出类型。
 */
class MangaBubbleRect {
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

  width(): number {
    return this.right - this.left;
  }

  height(): number {
    return this.bottom - this.top;
  }

  exactCenterX(): number {
    return (this.left + this.right) / 2;
  }

  exactCenterY(): number {
    return (this.top + this.bottom) / 2;
  }

  /** 上游 Rect.union(other)：只在本文件内与另一条原始矩形合并（ArkTS 无结构类型，参数必须是同类实例）。 */
  union(other: MangaBubbleRect): void {
    this.left = mangaMinInt(this.left, other.left);
    this.top = mangaMinInt(this.top, other.top);
    this.right = mangaMaxInt(this.right, other.right);
    this.bottom = mangaMaxInt(this.bottom, other.bottom);
  }

  /** 上游 Rect.inset(dx, dy)：负值即外扩。 */
  inset(dx: number, dy: number): void {
    this.left += dx;
    this.top += dy;
    this.right -= dx;
    this.bottom -= dy;
  }

  offset(dx: number, dy: number): void {
    this.left += dx;
    this.top += dy;
    this.right += dx;
    this.bottom += dy;
  }

  /** 上游 Rect.intersect(other)：原地收紧并返回是否仍有面积（!isEmpty）。 */
  intersect(other: MangaShapeRect): boolean {
    this.left = mangaMaxInt(this.left, other.left);
    this.top = mangaMaxInt(this.top, other.top);
    this.right = mangaMinInt(this.right, other.right);
    this.bottom = mangaMinInt(this.bottom, other.bottom);
    return !(this.left >= this.right || this.top >= this.bottom);
  }

  toShapeRect(): MangaShapeRect {
    return new MangaShapeRect(this.left, this.top, this.right, this.bottom);
  }

  /** 上游 Rect.intersects(a, b)：四条严格不等式，不是 !isEmpty。 */
  static intersects(a: MangaShapeRect, b: MangaShapeRect): boolean {
    return a.left < b.right && b.left < a.right && a.top < b.bottom && b.top < a.bottom;
  }
}

/**
 * 上游 recoverMangaBubbles 内的局部函数 normalized(rect)：
 * (left + 0.01f) * 1000 / width，只有 left/top 加 0.01f（见静默数值差异 1）。
 * 导出是为了让 oracle 直接对拍这条归一化算术（上游逐次内联两个调用点）。
 */
export function mangaNormalizeBubbleBox(rect: MangaShapeRect, width: number, height: number): MangaTextBox {
  return new MangaTextBox((rect.left + 0.01) * 1000 / width, (rect.top + 0.01) * 1000 / height,
    rect.right * 1000 / width, rect.bottom * 1000 / height);
}

/** 上游 private class BubbleInterior：一次连通域发现的产物（crop 局部坐标）。 */
export class MangaBubbleInterior {
  readonly crop: MangaShapeRect;
  readonly pixels: number[];
  readonly bounds: MangaShapeRect;
  readonly left: number[];
  readonly right: number[];
  readonly score: number;

  constructor(crop: MangaShapeRect, pixels: number[], bounds: MangaShapeRect, left: number[], right: number[],
    score: number) {
    this.crop = crop;
    this.pixels = pixels;
    this.bounds = bounds;
    this.left = left;
    this.right = right;
    this.score = score;
  }

  /**
   * 上游 private fun BubbleInterior.shape(id, width, height)：洪泛出来的行跨段落直接就是可写内区，
   * 编码成 MangaBubbleShape 的交替 start/count runs（行升序，无需排序）。裁剪或行表越界一律 null。
   */
  shape(id: string, width: number, height: number): MangaBubbleShape | null {
    const shapeWidth = this.bounds.width;
    const shapeHeight = this.bounds.height;
    if (shapeWidth <= 0 || shapeHeight <= 0 || shapeWidth * shapeHeight > 1024 * 1024) {
      return null;
    }
    const runs: number[] = [];
    for (let y = 0; y < shapeHeight; y++) {
      const row = this.bounds.top + y;
      if (row < 0 || row >= this.left.length) {
        return null;
      }
      const from = this.left[row];
      const to = this.right[row];
      if (to <= from) {
        continue;
      }
      runs.push(y * shapeWidth + (from - this.bounds.left));
      runs.push(to - from);
    }
    if (runs.length === 0 || runs.length > 65536) {
      return null;
    }
    return new MangaBubbleShape(id, mangaNormalizeBubbleBox(
      new MangaShapeRect(this.bounds.left + this.crop.left, this.bounds.top + this.crop.top,
        this.bounds.right + this.crop.left, this.bounds.bottom + this.crop.top), width, height),
      shapeWidth, shapeHeight, runs);
  }

  /**
   * 上游 fun BubbleInterior.lettering(background, vertical)：按书写轴聚合墨迹行跨（竖排按列聚合），
   * 行内 gap 超过 gap+1 就断开成两条掩膜；每条掩膜外扩 1 像素后必须逐行贴合气泡内区，否则整体放弃。
   * 返回矩形在 **crop 局部坐标**（offset(crop.left, crop.top) 已应用）。
   */
  lettering(background: number, vertical: boolean): MangaShapeRect[] | null {
    const width = this.crop.width;
    const length = vertical ? width : this.crop.height;
    const starts: number[] = [];
    const ends: number[] = [];
    for (let i = 0; i < length; i++) {
      starts.push(2147483647);
      ends.push(-1);
    }
    let ink = 0;
    let inside = 0;
    // 气泡轮廓与它的抗锯齿都不进擦除锚点：四周各留 3 像素。
    for (let y = this.bounds.top + 3; y < this.bounds.bottom - 3; y++) {
      for (let x = this.left[y] + 3; x < this.right[y] - 3; x++) {
        inside++;
        if (!mangaInkContrast(this.pixels[y * width + x], background, 25)) {
          continue;
        }
        ink++;
        const axis = vertical ? x : y;
        const cross = vertical ? y : x;
        starts[axis] = mangaMinInt(starts[axis], cross);
        ends[axis] = mangaMaxInt(ends[axis], cross + 1);
      }
    }
    if (ink === 0 || ink > inside * 0.45) {
      return null;
    }
    const result: MangaBubbleRect[] = [];
    let current: MangaBubbleRect | null = null;
    let last = -1;
    const gap = mangaClamp(Math.trunc(mangaMinInt(this.bounds.width, this.bounds.height) / 40), 1, 4);
    for (let axis = 0; axis < starts.length; axis++) {
      if (ends[axis] < 0) {
        continue;
      }
      const part = vertical ? new MangaBubbleRect(axis, starts[axis], axis + 1, ends[axis])
        : new MangaBubbleRect(starts[axis], axis, ends[axis], axis + 1);
      if (current === null || axis - last > gap + 1) {
        current = part;
        result.push(part);
      } else {
        current.union(part);
      }
      last = axis;
    }
    if (result.length > 128) {
      return null;
    }
    const masks: MangaShapeRect[] = [];
    for (const mask of result) {
      mask.inset(-1, -1);
      if (mask.top < this.bounds.top || mask.bottom > this.bounds.bottom) {
        return null;
      }
      // 矩形掩膜必须贴合弧形帽的每一行，而不只是中间那行。
      for (let row = mask.top; row < mask.bottom; row++) {
        if (mask.left < this.left[row] + 1 || mask.right > this.right[row] - 1) {
          return null;
        }
      }
      mask.offset(this.crop.left, this.crop.top);
      masks.push(mask.toShapeRect());
    }
    return masks;
  }

  /**
   * 上游 fun BubbleInterior.layout(region, imageHeight)：先按最宽行宽裁掉首尾细尾/端点，再以中点为心
   * 取 8 档高度分数，逐档求可行宽（各行 left 取最大、right 取最小），最后先接受 atSize 装得下的候选，
   * 否则取 fit 字号最大的候选。返回 **crop 局部坐标已加回 crop 原点**。
   */
  layout(region: MangaTranslatedRegion, imageHeight: number, measurer: MangaTextMeasurer): MangaShapeRect | null {
    const candidates: MangaBubbleRect[] = [];
    let widest = 0;
    for (let row = this.bounds.top; row < this.bounds.bottom; row++) {
      widest = mangaMaxInt(widest, this.right[row] - this.left[row]);
    }
    // 先裁首尾细尾再居中，与书写方向无关。
    let bodyTop = this.bounds.top;
    let bodyBottom = this.bounds.bottom;
    while (bodyTop < bodyBottom && this.right[bodyTop] - this.left[bodyTop] < widest * 0.35) {
      bodyTop++;
    }
    while (bodyBottom > bodyTop && this.right[bodyBottom - 1] - this.left[bodyBottom - 1] < widest * 0.35) {
      bodyBottom--;
    }
    const center = Math.trunc((bodyTop + bodyBottom) / 2);
    const fractions: number[] = [0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9, 0.95];
    for (const fraction of fractions) {
      const height = Math.trunc((bodyBottom - bodyTop) * fraction);
      const top = center - Math.trunc(height / 2);
      const bottom = top + height;
      if (bottom <= top) {
        continue; // A 类偏差：上游此处 maxOf 空区间会抛 NoSuchElementException
      }
      let l = this.left[top];
      let r = this.right[top];
      for (let row = top + 1; row < bottom; row++) {
        l = mangaMaxInt(l, this.left[row]);
        r = mangaMinInt(r, this.right[row]);
      }
      l += 3;
      r -= 3;
      if (r - l > 12 && height > 12) {
        candidates.push(new MangaBubbleRect(l, top, r, bottom));
      }
    }
    const vertical = mangaTextVertical(region.translation, region.vertical);
    if (region.sourceFontSize === null) {
      throw new Error('Bubble layout requires a source font size');
    }
    const preferred = region.sourceFontSize * imageHeight / 1000;
    let best: MangaBubbleRect | null = null;
    let bestArea = -1;
    for (const area of candidates) {
      const value = area.width() * area.height();
      if (value > bestArea) {
        best = area;
        bestArea = value;
      }
    }
    if (best === null) {
      return null;
    }
    let size = 0;
    for (const area of candidates) {
      if (MangaTextTypesetter.atSize(region.translation, vertical, area.width(), area.height(), preferred,
        measurer) !== null) {
        return new MangaShapeRect(area.left + this.crop.left, area.top + this.crop.top,
          area.right + this.crop.left, area.bottom + this.crop.top);
      }
      let fit: MangaTextLayout | null = null;
      try {
        fit = MangaTextTypesetter.fit(region.translation, vertical, area.width(), area.height(), preferred, measurer);
      } catch (error) {
        fit = null; // 上游只捕 IllegalArgumentException；本端度量接缝的失败只有这一种
      }
      if (fit !== null && fit.fontSize > size) {
        best = area;
        size = fit.fontSize;
      }
    }
    return new MangaShapeRect(best.left + this.crop.left, best.top + this.crop.top,
      best.right + this.crop.left, best.bottom + this.crop.top);
  }
}

/**
 * 上游 private fun findBubble(crop, pixels, source, background, original, others)：
 * 在源框外扩 8 像素的种子上取 5x5 网格，对每个未命中墨迹的种子做 4 邻域洪泛，按
 * 「触边 / 最小尺寸 / 填充率 / 长宽比 / 单字放大 / 首尾行宽 / 与其它框相交 / 与源框重叠 / 距离」逐条筛选，
 * 最后按 score 排序，前两名过于接近（< 1.4 倍）视为歧义并放弃。全部是 IntArray 上的纯计算。
 */
export function mangaFindBubble(crop: MangaShapeRect, pixels: number[], source: MangaShapeRect, background: number,
  original: string, others: MangaShapeRect[]): MangaBubbleInterior | null {
  const width = crop.width;
  const height = crop.height;
  const visited: boolean[] = [];
  const queue: number[] = [];
  for (let i = 0; i < pixels.length; i++) {
    visited.push(false);
    queue.push(0);
  }
  const candidates: MangaBubbleInterior[] = [];
  const seedArea = new MangaShapeRect(mangaMaxInt(crop.left, source.left - 8),
    mangaMaxInt(crop.top, source.top - 8), mangaMinInt(crop.right, source.right + 8),
    mangaMinInt(crop.bottom, source.bottom + 8));
  let letters = 0;
  let index = 0;
  while (index < original.length) {
    const code = original.codePointAt(index);
    const point = code === undefined ? 0 : code;
    if (mangaIsLetterOrDigit(point)) {
      letters++;
    }
    index += point > 0xffff ? 2 : 1;
  }
  const singleLetter = letters <= 2;
  for (let gy = 0; gy <= 4; gy++) {
    for (let gx = 0; gx <= 4; gx++) {
      const sx = seedArea.left + Math.trunc((seedArea.width - 1) * gx / 4) - crop.left;
      const sy = seedArea.top + Math.trunc((seedArea.height - 1) * gy / 4) - crop.top;
      const seed = sy * width + sx;
      if (visited[seed] || mangaInkContrast(pixels[seed], background, 25)) {
        continue;
      }
      const bounds = new MangaBubbleRect(width, height, 0, 0);
      const left: number[] = [];
      const right: number[] = [];
      for (let row = 0; row < height; row++) {
        left.push(width);
        right.push(0);
      }
      let head = 0;
      let tail = 1;
      let edge = false;
      queue[0] = seed;
      visited[seed] = true;
      while (head < tail) {
        const pixel = queue[head++];
        const x = pixel % width;
        const y = Math.trunc(pixel / width);
        if (x === 0 || y === 0 || x === width - 1 || y === height - 1) {
          edge = true;
        }
        bounds.left = mangaMinInt(bounds.left, x);
        bounds.right = mangaMaxInt(bounds.right, x + 1);
        bounds.top = mangaMinInt(bounds.top, y);
        bounds.bottom = mangaMaxInt(bounds.bottom, y + 1);
        left[y] = mangaMinInt(left[y], x);
        right[y] = mangaMaxInt(right[y], x + 1);
        const neighbours: number[] = [x > 0 ? pixel - 1 : -1, x + 1 < width ? pixel + 1 : -1,
          y > 0 ? pixel - width : -1, y + 1 < height ? pixel + width : -1];
        for (const next of neighbours) {
          if (next < 0 || visited[next] || mangaInkContrast(pixels[next], background, 25)) {
            continue;
          }
          visited[next] = true;
          queue[tail++] = next;
        }
      }
      if (edge || bounds.width() < 16 || bounds.height() < 24 ||
        tail < bounds.width() * bounds.height() * 0.55 ||
        tail < source.width * source.height * 0.5) {
        continue;
      }
      if (bounds.width() < source.width * 0.6 || bounds.height() < source.height * 0.6) {
        continue;
      }
      if (bounds.height() < bounds.width() * 1.4 && bounds.width() < bounds.height() * 1.4) {
        continue;
      }
      if (singleLetter && (bounds.width() < source.width * 1.2 || bounds.height() < source.height * 1.2)) {
        continue;
      }
      const edgeRows = mangaMinInt(Math.trunc(bounds.width() / 4), Math.trunc(bounds.height() / 20));
      const rows = edgeRows < 2 ? 2 : edgeRows;
      let widest = 0;
      for (let row = bounds.top; row < bounds.bottom; row++) {
        widest = mangaMaxInt(widest, right[row] - left[row]);
      }
      let topSum = 0;
      for (let row = bounds.top; row < bounds.top + rows; row++) {
        topSum += right[row] - left[row];
      }
      let bottomSum = 0;
      for (let row = bounds.bottom - rows; row < bounds.bottom; row++) {
        bottomSum += right[row] - left[row];
      }
      const topWidth = topSum / rows;
      const bottomWidth = bottomSum / rows;
      if (topWidth > widest * 0.9 || bottomWidth > widest * 0.9) {
        continue;
      }
      const global = new MangaShapeRect(bounds.left + crop.left, bounds.top + crop.top,
        bounds.right + crop.left, bounds.bottom + crop.top);
      let blocked = false;
      for (const other of others) {
        if (MangaBubbleRect.intersects(global, other)) {
          blocked = true;
          break;
        }
      }
      if (blocked) {
        continue;
      }
      const intersection = new MangaBubbleRect(global.left, global.top, global.right, global.bottom);
      if (!intersection.intersect(source)) {
        continue;
      }
      const overlap = intersection.width() * intersection.height() / (source.width * source.height);
      if (overlap < 0.15) {
        continue;
      }
      // 上游 hypot(exactCenterX 差, exactCenterY 差) / hypot(width, height)：两个自变量的量纲不同，别合并。
      const offsets = mangaHypot((global.left + global.right) / 2 - (source.left + source.right) / 2,
        (global.top + global.bottom) / 2 - (source.top + source.bottom) / 2);
      const score = overlap / (1 + offsets / mangaHypot(global.width, global.height));
      candidates.push(new MangaBubbleInterior(crop, pixels, bounds.toShapeRect(), left, right, score));
    }
  }
  const ordered = candidates.slice().sort((a: MangaBubbleInterior, b: MangaBubbleInterior) => b.score - a.score);
  if (ordered.length > 1 && ordered[0].score < ordered[1].score * 1.4) {
    return null;
  }
  return ordered.length === 0 ? null : ordered[0];
}

/**
 * 上游 recoverMangaBubbles(bitmap, plan, withShapes)：逐条区域在源框外扩的裁剪里找闭合气泡，
 * 用它改写 textBox / eraseBoxes / layoutBox，并在 withShapes 时持久化轮廓掩膜。
 *
 * 依赖盘点（本轮接线后）：
 *  ① getPixels 等价接口 —— **已具备**：domain/reader/MangaPixelBuffer.ets 的
 *     mangaPixelBufferFromPixelMapSync + mangaPixelBufferGetPixels（逐行 stride 口径同 Android）；
 *  ② MangaPageComposer.background —— **已接线**（本轮，getPixel 取样 + 0xFFF0F0F0 桶）；
 *  ③ MangaPageComposer.anchor —— **已接线**（本轮，内部走 sourceSize）；
 *  ④ 仍缺：MangaBubbleInterior.layout(region, imageHeight, measurer) 的首参 MangaTextMeasurer。
 *     上游此处用进程级 textPaint()，本仓把字体度量抽成注入接口（MangaTextTypesetter.ets:92），
 *     atSize / fit 都必须吃一个度量对象。本函数签名 (bitmap, plan, withShapes) 里没有度量入口，
 *     加参数就是改上游签名，故保持原样 + TODO，等统一度量注入方案落地后按上游 14-44 逐段补齐。
 */
export function recoverMangaBubbles(bitmap: image.PixelMap, plan: MangaTranslationPlan,
  withShapes: boolean = false): MangaTranslationPlan {
  throw new Error('TODO: MangaBubbleGeometry.recoverMangaBubbles 只差 MangaTextMeasurer 注入 '
    + '（MangaBubbleInterior.layout 的 atSize/fit 首参）；像素接口与 background/anchor 已就绪');
}

/**
 * 上游 outlineBubbleShapes(bitmap, plan)：AI 排版路径只补一张本地可证掩膜，其它字段不动（复用 recover）。
 * 阻塞点与 recoverMangaBubbles 完全相同且只有一条：MangaTextMeasurer 注入（见上）。
 */
export function outlineBubbleShapes(bitmap: image.PixelMap, plan: MangaTranslationPlan): MangaTranslationPlan {
  throw new Error('TODO: MangaBubbleGeometry.outlineBubbleShapes 复用 recoverMangaBubbles，'
    + '同样只差 MangaTextMeasurer 注入；像素接口 / background / anchor 均已就绪');
}
