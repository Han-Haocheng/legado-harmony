/**
 * MangaSourceColumns —— 上游 data/repository/manga/translation/MangaSourceColumns.kt（49 行）逐项复刻。
 * 判据：源列数只能从**源证据**数出来，不能从译文行数或气泡形状倒推。**两条路径都已是真实现**：
 * mangaSourceColumnCount 走源行元数据（纯计算），measureMangaSourceColumns 走原图像素投影（像素，读像素经
 * domain/reader/MangaPixelBuffer.ets 的同步通道，与 Android Bitmap.getPixels 同语义）。
 *
 * 三层判类（docs/arkts-three-layer-spec.md §2 Q1：能脱离 UI 独立算 → 数据面 1:1 + oracle）：
 *  | 上游成员                                  | 判类                                  | 本文件状态 |
 *  | mangaSourceColumnCount(region)            | 纯计算（源行/原文行数 -> 列数）        | 已实现 |
 *  | measureMangaSourceColumns(bitmap, region) | 像素（列投影计数）                    | 已实现 |
 *  |   └ mangaSourceColumnSpans(...)           | 纯计算（活跃列 -> span 计数）          | 已实现（本端附加出口，供 oracle 对拍）|
 *
 * 静默数值差异（不会报错只会计错，审计时先看这里）：
 *  1. `it.coerceAtMost(64)` -> Math.min(explicit, 64)：上限护栏丢了不会报错，只会让列数超界。
 *  2. `minOf(right - left, box.right - box.left) * .5f` 的重叠判据用 **较窄者的一半**，不是较宽者；
 *     改成「较宽者的一半」会让相邻列被误并。
 *  3. 并集扩展 `minOf(left…) to maxOf(right…)` 是**取并集**，不是取交集重叠区。
 *  4. `it in 1..64`（源列）与 `it in 1..8`（像素投影）是**两个不同上限**，别合并成一个常量。
 *  5. `region.original.lines()` 按行终止符切（\r\n / \r / \n 都算），不是只按 \n。
 *  6. `gap = maxOf(1, ((font ?: 16f) * .08f).roundToInt())`：roundToInt 是 **floor(x + 0.5)**，
 *     且 font 缺省值是 16f（不是 0）；gap 为 0 会让每个活跃列各自成 span。
 *  7. `rect.height() / 40` 是 **Int 整数除法** -> Math.trunc；活跃列门槛是 max(2, 高/40)，不是固定 2。
 *  8. `spans.any { it > font * 2.2f }` 只在 font != null 时判定；缺 font 时**不做**宽度护栏（别顺手加上）。
 *  9. `rect.width().toLong() * rect.height() > 1024 * 1024` 是先 Long 乘再比；大图直接放弃测量，不降采样。
 * 10. `font = typesetting?.fontSize?.let { it * bitmap.height / 1000 } ?: sourceFontSize?.let { … }`：
 *     typesetting **优先**，缺失才退到 sourceFontSize；两者都缺则 font = null。
 *
 * 形态差异：
 *  - object/顶层函数 -> 导出函数；`Pair<Float,Float>` 列表 -> number[] 两元组数组；
 *  - Kotlin `sortedBy { it.bounds.left }` -> 稳定排序副本（JS sort 自 ES2019 稳定，等值保持原序）；
 *  - MangaTextBox.pixels(width, height) -> 从 './MangaPageComposer' 导入同名同义导出函数 mangaTextBoxPixels；
 *  - MangaPageComposer.background(bitmap, rect, 1) -> 本端附加的缓冲级入口 backgroundIn(buffer, rect, 1)
 *    （同一实现，已持有 buffer 时避免整图重复解码）；
 *  - mangaInkContrast 从 owner 切片 './MangaLetteringGeometry' 导入（不再自留私有副本）。
 *
 * 对拍：.tmp-work/geom-slices/（不进库）。mangaSourceColumnCount 与 mangaSourceColumnSpans 与独立参考实现
 * 按随机源行/随机像素场对拍；measureMangaSourceColumns 的编排另有端到端对拍。
 */
import { image } from '@kit.ImageKit';
import { MangaTextBox, MangaTranslatedRegion } from '../../../../domain/model/manga/MangaTranslation';
import {
  MangaPixelBuffer, mangaPixelBufferFromPixelMapSync, mangaPixelBufferGetPixels
} from '../../../../domain/reader/MangaPixelBuffer';
import { mangaInkContrast } from './MangaLetteringGeometry';
import { mangaTextBoxPixels, MangaPageComposer } from './MangaPageComposer';

/** 按行终止符切分（\r\n / \r / \n），等价于 Kotlin 的 String.lines()。 */
export function mangaSplitLines(text: string): string[] {
  const parts: string[] = [];
  let start = 0;
  for (let i = 0; i < text.length; i++) {
    const c = text.charAt(i);
    if (c === '\r' || c === '\n') {
      parts.push(text.substring(start, i));
      if (c === '\r' && i + 1 < text.length && text.charAt(i + 1) === '\n') {
        i++;
      }
      start = i + 1;
    }
  }
  parts.push(text.substring(start));
  return parts;
}

export function mangaSourceColumnCount(region: MangaTranslatedRegion): number | null {
  if (!region.vertical) {
    return null;
  }
  if (region.sourceColumnCount !== null) {
    return region.sourceColumnCount;
  }
  let explicit = 0;
  for (const line of mangaSplitLines(region.original)) {
    if (line.trim().length > 0) {
      explicit++;
    }
  }
  if (explicit > 1) {
    return Math.min(explicit, 64);
  }
  if (region.sourceLines.length < 2) {
    return null;
  }
  // 列区间：元素是 [left, right]
  const columns: number[][] = [];
  const ordered = region.sourceLines.slice();
  ordered.sort((a: MangaTextBoxOwner, b: MangaTextBoxOwner) => a.bounds.left - b.bounds.left);
  for (const line of ordered) {
    const box = line.bounds;
    let match = -1;
    for (let index = 0; index < columns.length; index++) {
      const left = columns[index][0];
      const right = columns[index][1];
      const overlap = Math.min(right, box.right) - Math.max(left, box.left);
      const narrower = Math.min(right - left, box.right - box.left);
      if (overlap >= narrower * 0.5) {
        match = index;
        break;
      }
    }
    if (match < 0) {
      columns.push([box.left, box.right]);
    } else {
      columns[match] = [Math.min(columns[match][0], box.left), Math.max(columns[match][1], box.right)];
    }
  }
  return columns.length >= 1 && columns.length <= 64 ? columns.length : null;
}

/** 上游 region.sourceLines 元素类型的最小结构（MangaSourceLine 的 bounds）。 */
interface MangaTextBoxOwner {
  readonly bounds: MangaTextBox;
}

/**
 * 上游 measureMangaSourceColumns 的纯核心：紧排 ARGB（stride = width）-> 活跃列投影 -> span 计数。
 * 返回 null 表示上游会放弃测量（无可测列 / span 数不在 1..8 / 有 span 超过 font*2.2）。
 */
export function mangaSourceColumnSpans(pixels: number[], width: number, height: number,
  background: number, font: number | null): number | null {
  // Kotlin roundToInt()：floor(x + 0.5)；font 缺省 16f，gap 至少 1。
  const gap = Math.max(1, Math.trunc(Math.floor((font === null ? 16 : font) * 0.08 + 0.5)));
  const activeThreshold = Math.max(2, Math.trunc(height / 40));
  const active: boolean[] = [];
  for (let x = 0; x < width; x++) {
    let count = 0;
    for (let y = 0; y < height; y++) {
      if (mangaInkContrast(pixels[y * width + x], background, 64)) {
        count++;
      }
    }
    active.push(count >= activeThreshold);
  }
  const spans: number[] = [];
  let first = -1;
  let last = -1;
  for (let x = 0; x < active.length; x++) {
    if (!active[x]) {
      continue;
    }
    // 与上一段间隔超过 gap 才断列：gap + 1 是「允许的最大间隙数」，少 1 会把同一列切断。
    if (first >= 0 && x - last > gap + 1) {
      spans.push(last - first + 1);
      first = -1;
    }
    if (first < 0) {
      first = x;
    }
    last = x;
  }
  if (first >= 0) {
    spans.push(last - first + 1);
  }
  // 单列宽到 font*2.2 以上说明投影已经把多列并成一列，宁可放弃也不能报错列数。
  if (font !== null && spans.some((span: number): boolean => span > font * 2.2)) {
    return null;
  }
  return spans.length >= 1 && spans.length <= 8 ? spans.length : null;
}

/**
 * 上游 measureMangaSourceColumns：缺少源行元数据时的兜底，用原始像素投影数可供优化的列数。
 * 上游逐段：textBox 像素矩形 -> 面积护栏 -> 矩形外 pad=1 采样背景 -> 读像素 -> 定 font -> 列投影。
 */
export function measureMangaSourceColumns(bitmap: image.PixelMap, region: MangaTranslatedRegion): number | null {
  const buffer: MangaPixelBuffer = mangaPixelBufferFromPixelMapSync(bitmap);
  const width = buffer.width;
  const height = buffer.height;
  const rect = mangaTextBoxPixels(region.textBox, width, height);
  // 大图不扫：上游是 rect.width().toLong() * rect.height() > 1024 * 1024。
  if (rect.width * rect.height > 1024 * 1024) {
    return null;
  }
  const background = MangaPageComposer.backgroundIn(buffer, rect, 1);
  const pixels: number[] = new Array<number>(rect.width * rect.height).fill(0);
  mangaPixelBufferGetPixels(buffer, pixels, 0, rect.width, rect.left, rect.top, rect.width, rect.height);
  // typesetting 自带字号优先，缺失才退到源字号估计；两者都没有则不设字体护栏（见静默差异 8）。
  let font: number | null = null;
  if (region.typesetting !== null) {
    font = region.typesetting.fontSize * height / 1000;
  } else if (region.sourceFontSize !== null) {
    font = region.sourceFontSize * height / 1000;
  }
  return mangaSourceColumnSpans(pixels, rect.width, rect.height, background, font);
}
