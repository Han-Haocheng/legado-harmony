/**
 * MangaSourceColumns —— 上游 MangaSourceColumns.kt（49 行）逐项复刻。
 * 判据：源列数只能从**源证据**数出来，不能从译文行数或气泡形状倒推。
 *
 * 静默数值差异（不会报错只会计错，审计时先看这里）：
 *  1. `it.coerceAtMost(64)` -> Math.min(explicit, 64)：上限护栏丢了不会报错，只会让列数超界。
 *  2. `minOf(right - left, box.right - box.left) * .5f` 的重叠判据用 **较窄者的一半**，不是较宽者；
 *     改成 /2 只是同一件事，改成「较宽者的一半」会让相邻列被误并。
 *  3. 并集扩展 `minOf(left…) to maxOf(right…)` 是**取并集**，不是取交集重叠区。
 *  4. `it in 1..64`（源列）与 `it in 1..8`（像素投影）是**两个不同上限**，别合并成一个常量。
 *  5. `region.original.lines()` 按行终止符切（\r\n / \r / \n 都算），不是只按 \n。
 *
 * 形态差异：object/顶层函数 -> 导出函数；`Pair<Float,Float>` 列表 -> number[] 两元组数组；
 * Kotlin `sortedBy { it.bounds.left }` -> 稳定排序副本（slice + sort，sort 在等值时保持原顺序不保证语义差异：
 * 上游 sortedBy 是稳定排序；JS sort 自 ES2019 起也是稳定排序，故等价）。
 *
 * TODO(依赖像素层)：measureMangaSourceColumns 依赖三样产品侧还没有的东西——
 *   ① MangaPageComposer.background(bitmap, rect, 1)（区块背景估计，整个 MangaPageComposer 尚未落地）
 *   ② mangaInkContrast(pixel, background, 64)（墨迹对比判据）
 *   ③ MangaTextBox.pixels(width, height)（归一化框转像素 Rect）
 * 以及 android Bitmap.getPixels 的等价位图读像素接口。缺任何一个都会写成一个自证替身，故只留签名与 TODO，
 * 不猜实现；这三样落地后本函数可直接补齐（上游实现逻辑见文件末注释）。
 */
import { image } from '@kit.ImageKit';
import { MangaTranslatedRegion } from '../../../../domain/model/manga/MangaTranslation';
import { MangaTextBox } from '../../../../domain/model/manga/MangaTranslation';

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
 * 上游 measureMangaSourceColumns：缺少源行元数据时的兜底，用原始像素投影数可供优化的列数。
 * 见文件头 TODO：依赖像素层三件套（MangaPageComposer.background / mangaInkContrast / MangaTextBox.pixels）尚未落地。
 * 上游行为（供补齐时对照）：
 *  - 取 textBox 像素矩形；面积 > 1024*1024 直接返回 null（大图不扫）；
 *  - background = MangaPageComposer.background(bitmap, rect, 1)；读矩形内像素；
 *  - font = typesetting.fontSize 或 sourceFontSize 归一化 × 图高，缺省 16；gap = max(1, round(font*0.08))；
 *  - 每列统计墨迹对比 ≥ 64 的行数，达到 max(2, 高/40) 记为活跃列；
 *  - 活跃列按 gap 合并成 spans；若 spans 里任一段 > font*2.2 则返回 null；
 *  - 返回 spans.size，仅当落在 1..8。
 */
export function measureMangaSourceColumns(bitmap: image.PixelMap, region: MangaTranslatedRegion): number | null {
  throw new Error('TODO: measureMangaSourceColumns 依赖 MangaPageComposer / mangaInkContrast / MangaTextBox.pixels，尚未落地');
}

