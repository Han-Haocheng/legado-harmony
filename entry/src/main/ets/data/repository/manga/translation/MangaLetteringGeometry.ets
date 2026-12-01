/**
 * MangaLetteringGeometry —— 上游 data/repository/manga/translation/MangaLetteringGeometry.kt（98 行）逐项复刻。
 * 判据：整块 AI 锚点在平背景上的像素细化，检测器已给的行掩膜必须保留。**纯计算真实现 + 不变量 oracle**；
 * 像素读取走 domain/reader/MangaPixelBuffer.ets 的同步通道（与 Android Bitmap.getPixel/getPixels 同语义）。
 *
 * 本文件同时是 mangaInkContrast 的 **owner 切片**（上游 file:13 的顶层函数）：同目录
 * MangaPageComposer.ets / MangaBubbleGeometry.ets / MangaAiTypesetter.ets / MangaSourceInkCleanup.ets
 * 的四份历史私有副本已于 2026-11-30 删除并改为 import 本文件（连同第 5 个调用方 MangaSourceColumns.ets）；
 * 全仓该函数的定义只剩本文件一处，指向它的 TODO 标记已清零。
 *
 * 三层判类（docs/arkts-three-layer-spec.md §2 Q1：能脱离 UI 独立算 → 数据面 1:1 + oracle）：
 *  | 上游成员                            | 判类                                    | 本文件状态 |
 *  | mangaInkContrast(color, bg, t)      | 纯计算（单通道最大差 >= 阈值）            | 已实现（导出）|
 *  | refineMangaLettering(bitmap, plan)  | 像素（读像素 + 连通域 -> 行掩膜）         | 已实现 |
 *  |   └ mangaLetteringLineBoxes(...)    | 纯计算（连通域 + 长条/空心排除 + 行归并） | 已实现（本端附加出口，供 oracle 对拍）|
 *  |   └ mangaLetterOrDigitCount(text)   | 纯计算（Character.isLetterOrDigit 计数）  | 已实现（本端附加出口）|
 *
 * 静默数值差异（不报错只算错，审计先看这里）：
 *  1. `area !in 16..1_048_576` 是**闭区间**（16 与 1048576 都放行），写成开区间会让 16 像素的小块被判掉。
 *  2. budget 上游是 Long：`bitmap.width.toLong() * bitmap.height * 2`。JS 数字无溢出，但乘法顺序照抄。
 *  3. `matching < samples * 0.85f` 上游是 Float 乘。本端整块用 double：样本数 <= 约 130、乘积 <= 110，
 *     远小于 2^24，double 与 float 在所有整数边界上同号。
 *  4. `max(1, source.width() / 32)` 的除法是 **Int 整数除法** -> Math.trunc；步长为 0 会死循环，max 不能省。
 *  5. `bounds.width() >= source.width() * 0.8f` 左边 Int、右边 Float，比较按 Float 提升。
 *  6. `thin = max(2, min(w, h) / 24)` 是 Int 除法（Math.trunc）。
 *  7. 长条/空心排除里 `tail < bounds.width() * bounds.height() * 0.4f` 上游是 Long * Float：面积可达 1e6，
 *     float32 尾数 24 位，边界值可能差 < 1；本端用 double 精确积。差异只出现在「刚好等于 0.4 倍面积」的极端输入。
 *  8. 行归并 `overlap >= max(1f, short * 0.3f)`：short 取**较窄者**；归并**首命中**（顺序敏感），
 *     components 先按 `vertical ? centerX : centerY` 稳定排序 —— 换成另一条轴会把行切碎。
 *  9. `samples < 8` 是硬门槛，且越界采样点**不计数**（上游 sample 先判越界再 samples++）。
 * 10. `region.eraseBoxes != listOf(region.textBox)` 是 data class **结构化相等** -> 长度 1 且逐字段相等；
 *     改成引用比较会让所有区域都被跳过（永远走「保留原锚点」分支）。
 * 11. `(left + 0.01f) * 1000 / width` 的 +0.01f **只加 left/top**，right/bottom 不加（与 normalized 同口径）。
 *
 * 形态差异：
 *  - 顶层函数 -> 导出函数；上游局部 fun sample / 局部 Rect 归并 -> 私有可变矩形 MangaLetteringRect + 显式参数；
 *  - android.graphics.Bitmap -> image.PixelMap；getPixel / getPixels -> MangaPixelBuffer 同步通道；
 *  - `region.original.codePoints().filter { Character.isLetterOrDigit(it) }` -> `\p{L}` ∪ `\p{Nd}`
 *    （Character.isLetterOrDigit 的定义正是这两类；ArkTS 属性转义可用，同仓 RuleBasedSpeechSegmenter.ets:35 有判例）；
 *  - MangaPageComposer.backgroundIn(buffer, rect, pad) 是本端给 composer 附加的**缓冲级入口**（同一实现），
 *    只为已持有 buffer 时避免整图重复解码，语义与 background(bitmap, rect, pad) 相同；
 *  - Kotlin data class `plan.copy / region.copy` -> 调用点显式构造（15 字段逐项搬运，沿用 MangaAiSafety.ets 口径）。
 *
 * 对拍：.tmp-work/geom-slices/（不进库）。纯核心 mangaLetteringLineBoxes / mangaInkContrast /
 * mangaLetterOrDigitCount 与独立参考实现按随机像素场对拍；refineMangaLettering 的编排另有端到端对拍。
 */
import { image } from '@kit.ImageKit';
import { MangaTextBox, MangaTranslatedRegion, MangaTranslationPlan } from '../../../../domain/model/manga/MangaTranslation';
import {
  MangaPixelBuffer, mangaPixelBufferFromPixelMapSync, mangaPixelBufferGetPixel, mangaPixelBufferGetPixels
} from '../../../../domain/reader/MangaPixelBuffer';
import { MangaShapeRect } from './MangaShapeGeometry';
import { mangaTextBoxPixels, MangaPageComposer } from './MangaPageComposer';

/** `Character.isLetterOrDigit` 的字符类（L* 与 Nd）；ArkTS 无逐码点分类 API，用属性转义等价表达。 */
const MANGA_LETTER_OR_DIGIT: RegExp = new RegExp('[\\p{L}\\p{Nd}]', 'u');

/** 上游 mangaInkContrast（file:13）：**单通道**最大差 >= 阈值——不是三通道平均差，也不是亮度差。 */
export function mangaInkContrast(color: number, background: number, threshold: number): boolean {
  const red = Math.abs(((color >>> 16) & 0xff) - ((background >>> 16) & 0xff));
  const green = Math.abs(((color >>> 8) & 0xff) - ((background >>> 8) & 0xff));
  const blue = Math.abs((color & 0xff) - (background & 0xff));
  return Math.max(red, Math.max(green, blue)) >= threshold;
}

/** 上游 `region.original.codePoints().filter { Character.isLetterOrDigit(it) }.count()`：代理对按 1 个码点计。 */
export function mangaLetterOrDigitCount(text: string): number {
  let count = 0;
  let index = 0;
  while (index < text.length) {
    const code = text.codePointAt(index);
    if (code === undefined) {
      break;
    }
    const width = code > 0xffff ? 2 : 1;
    if (MANGA_LETTER_OR_DIGIT.test(text.substring(index, index + width))) {
      count++;
    }
    index += width;
  }
  return count;
}

/** android.graphics.Rect 的可变替身（本文件只需要 union 与 center 取值）。 */
class MangaLetteringRect {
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

  get centerX(): number {
    return (this.left + this.right) / 2;
  }

  get centerY(): number {
    return (this.top + this.bottom) / 2;
  }

  /** android.graphics.Rect.union(rect)：AOSP 对空矩形（宽或高 <= 0）有特例，照抄。 */
  union(other: MangaLetteringRect): void {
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
}

/** 上游 data class 的结构化相等（仅 MangaTextBox 四字段）。 */
function sameTextBox(a: MangaTextBox, b: MangaTextBox): boolean {
  return a.left === b.left && a.top === b.top && a.right === b.right && a.bottom === b.bottom;
}

/**
 * 上游 refineMangaLettering 的纯核心：像素 -> 墨迹连通域 -> 排除长条/空心轮廓 -> 归并成行框。
 * 返回**绝对像素坐标**的行框；返回 null 表示上游会原样返回该 region（连通域为空 / 超 2048 / 行超 128）。
 * pixels 是 `source` 矩形内的紧排 ARGB（行优先，stride = width）。
 */
export function mangaLetteringLineBoxes(pixels: number[], width: number, height: number, background: number,
  source: MangaShapeRect, vertical: boolean, canExcludeOutline: boolean): MangaShapeRect[] | null {
  const area = pixels.length;
  const visited: boolean[] = new Array<boolean>(area).fill(false);
  const queue: number[] = new Array<number>(area).fill(0);
  const components: MangaShapeRect[] = [];
  const thin = Math.max(2, Math.trunc(Math.min(width, height) / 24));
  for (let seed = 0; seed < area; seed++) {
    if (visited[seed] || !mangaInkContrast(pixels[seed], background, 32)) {
      continue;
    }
    let head = 0;
    let tail = 1;
    queue[0] = seed;
    visited[seed] = true;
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
      top = Math.min(top, y);
      right = Math.max(right, x + 1);
      bottom = Math.max(bottom, y + 1);
      for (let dy = -1; dy <= 1; dy++) {
        for (let dx = -1; dx <= 1; dx++) {
          const nx = x + dx;
          const ny = y + dy;
          if (nx < 0 || nx >= width || ny < 0 || ny >= height) {
            continue;
          }
          const next = ny * width + nx;
          if (!visited[next] && mangaInkContrast(pixels[next], background, 32)) {
            visited[next] = true;
            queue[tail] = next;
            tail++;
          }
        }
      }
    }
    const spanX = right - left;
    const spanY = bottom - top;
    // 通栏细线（气泡边框/分隔线）不当作字形。
    const rule = (spanX >= width * 0.8 && spanY <= thin) || (spanY >= height * 0.8 && spanX <= thin);
    // 单个 CJK 字的包围偏旁（如「回」）只在源文本有 3 个以上字母数字时才当空心轮廓排除。
    const outline = canExcludeOutline && spanX >= width * 0.8 && spanY >= height * 0.8 &&
      tail < spanX * spanY * 0.4;
    if (!rule && !outline) {
      components.push(new MangaShapeRect(left + source.left, top + source.top,
        right + source.left, bottom + source.top));
    }
    if (components.length > 2048) {
      return null;
    }
  }
  if (components.length === 0) {
    return null;
  }
  // 上游 components.sortedBy { if (vertical) centerX else centerY }：稳定排序（JS sort 自 ES2019 稳定）。
  const ordered = components.slice();
  ordered.sort((a: MangaShapeRect, b: MangaShapeRect): number => vertical
    ? (a.left + a.right) / 2 - (b.left + b.right) / 2
    : (a.top + a.bottom) / 2 - (b.top + b.bottom) / 2);
  const lines: MangaLetteringRect[] = [];
  for (const component of ordered) {
    let match: MangaLetteringRect | null = null;
    for (const line of lines) {
      const overlap = vertical ? Math.min(line.right, component.right) - Math.max(line.left, component.left)
        : Math.min(line.bottom, component.bottom) - Math.max(line.top, component.top);
      const shorter = vertical ? Math.min(line.width, component.width)
        : Math.min(line.height, component.height);
      if (overlap >= Math.max(1, shorter * 0.3)) {
        match = line;
        break;
      }
    }
    if (match === null) {
      lines.push(new MangaLetteringRect(component.left, component.top, component.right, component.bottom));
    } else {
      match.union(new MangaLetteringRect(component.left, component.top, component.right, component.bottom));
    }
  }
  if (lines.length > 128) {
    return null;
  }
  const boxes: MangaShapeRect[] = [];
  for (const line of lines) {
    boxes.push(new MangaShapeRect(line.left, line.top, line.right, line.bottom));
  }
  return boxes;
}

/**
 * 上游 refineMangaLettering(file:18)：只处理「擦除框恰好就是整块源框」的区域（检测器没给行掩膜），
 * 且要求源框四周是平背景；否则原样返回该区域（有纹理的图保留 AI 给的锚点）。
 */
export function refineMangaLettering(bitmap: image.PixelMap, plan: MangaTranslationPlan): MangaTranslationPlan {
  const buffer: MangaPixelBuffer = mangaPixelBufferFromPixelMapSync(bitmap);
  const width = buffer.width;
  const height = buffer.height;
  let budget = width * height * 2;
  const regions: MangaTranslatedRegion[] = [];
  for (const region of plan.regions) {
    if (!(region.eraseBoxes.length === 1 && sameTextBox(region.eraseBoxes[0], region.textBox))) {
      regions.push(region);
      continue;
    }
    const source = mangaTextBoxPixels(region.textBox, width, height);
    const area = source.width * source.height;
    if (!(area >= 16 && area <= 1048576) || area > budget) {
      regions.push(region);
      continue;
    }
    budget -= area;
    const background = MangaPageComposer.backgroundIn(buffer, source, 3);
    let samples = 0;
    let matching = 0;
    // 上游局部 fun sample(x, y)：越界直接返回（**不计数**），非墨迹才算 matching。
    const sampleAt = (x: number, y: number): void => {
      if (x < 0 || x >= width || y < 0 || y >= height) {
        return;
      }
      samples++;
      if (!mangaInkContrast(mangaPixelBufferGetPixel(buffer, x, y), background, 25)) {
        matching++;
      }
    };
    const stepX = Math.max(1, Math.trunc(source.width / 32));
    for (let x = source.left; x < source.right; x += stepX) {
      sampleAt(x, source.top - 3);
      sampleAt(x, source.bottom + 2);
    }
    const stepY = Math.max(1, Math.trunc(source.height / 32));
    for (let y = source.top; y < source.bottom; y += stepY) {
      sampleAt(source.left - 3, y);
      sampleAt(source.right + 2, y);
    }
    // 有纹理的图保留 AI 给的锚点：平背景采样不够就整块跳过。
    if (samples < 8 || matching < samples * 0.85) {
      regions.push(region);
      continue;
    }
    const pixels: number[] = new Array<number>(area).fill(0);
    mangaPixelBufferGetPixels(buffer, pixels, 0, source.width, source.left, source.top, source.width,
      source.height);
    const canExcludeOutline = mangaLetterOrDigitCount(region.original) >= 3;
    const lineBoxes = mangaLetteringLineBoxes(pixels, source.width, source.height, background, source,
      region.vertical, canExcludeOutline);
    if (lineBoxes === null) {
      regions.push(region);
      continue;
    }
    const masks: MangaTextBox[] = [];
    for (const line of lineBoxes) {
      const left = Math.max(source.left, line.left - 1);
      const top = Math.max(source.top, line.top - 1);
      const right = Math.min(source.right, line.right + 1);
      const bottom = Math.min(source.bottom, line.bottom + 1);
      masks.push(new MangaTextBox((left + 0.01) * 1000 / width, (top + 0.01) * 1000 / height,
        right * 1000 / width, bottom * 1000 / height));
    }
    let letteringLeft = lineBoxes[0].left;
    let letteringTop = lineBoxes[0].top;
    let letteringRight = lineBoxes[0].right;
    let letteringBottom = lineBoxes[0].bottom;
    for (let index = 1; index < lineBoxes.length; index++) {
      letteringLeft = Math.min(letteringLeft, lineBoxes[index].left);
      letteringTop = Math.min(letteringTop, lineBoxes[index].top);
      letteringRight = Math.max(letteringRight, lineBoxes[index].right);
      letteringBottom = Math.max(letteringBottom, lineBoxes[index].bottom);
    }
    const tight = new MangaTextBox(
      (Math.max(source.left, letteringLeft - 1) + 0.01) * 1000 / width,
      (Math.max(source.top, letteringTop - 1) + 0.01) * 1000 / height,
      Math.min(source.right, letteringRight + 1) * 1000 / width,
      Math.min(source.bottom, letteringBottom + 1) * 1000 / height);
    // layoutBox 与 textBox 结构化相等时才跟随收紧后的字块，否则保留作者给的排版框。
    const layoutBox = sameTextBox(region.layoutBox, region.textBox) ? tight : region.layoutBox;
    regions.push(new MangaTranslatedRegion(region.id, region.original, region.translation, region.textBox,
      layoutBox, masks, region.vertical, region.sourceFontSize, region.recognitionBox, region.bubbleShape,
      region.sourceLines, region.aiGeometry, region.fontMeasurement, region.typesetting,
      region.sourceColumnCount));
  }
  return new MangaTranslationPlan(regions, plan.terms, plan.noText, plan.localGeometryVersion,
    plan.geometrySource, plan.flows);
}
