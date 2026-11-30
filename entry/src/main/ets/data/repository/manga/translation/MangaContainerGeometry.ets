/**
 * MangaContainerGeometry —— 上游 data/repository/manga/translation/MangaContainerGeometry.kt（218 行）逐项复刻。
 * 判据：容器归属、掩码边界恢复与分析分辨率几何。**全成员真实现**：纯计算走不变量 oracle，像素读取走
 * domain/reader/MangaPixelBuffer.ets 的同步通道（与 Android Bitmap.getPixels 同语义）。
 *
 * 三层判类（docs/arkts-three-layer-spec.md §2 Q1：能脱离 UI 独立算 → 数据面 1:1 + oracle）：
 *  | 上游成员                     | 判类                          | 本文件状态        |
 *  | normalized(rect, w, h)       | 纯计算（归一化坐标换算）        | 已实现           |
 *  | owner(rect, bubbles)         | 纯计算（重叠比 + 二级比较）     | 已实现           |
 *  | regroup(w, h, regions, ...)  | 纯计算（分组 / 切分 / 支撑框）  | 已实现           |
 *  | encode(id, crop, w, h, mask) | 纯计算（包围盒 + 行程编码）     | 已实现           |
 *  | raster(shape, w, h, area)    | 纯计算（最近邻重采样）          | 已实现           |
 *  | attach(bitmap, plan, ...)    | 像素（读像素 + 掩码估计 + 劈分）| 已实现           |
 *  |   ├ aiContainerAccepted      | 纯计算（容器包住原文 + 面积比） | 已实现（本端拆出的出口，供 oracle）|
 *  |   ├ aiBubbleOverlapsDetection| 纯计算（模型框与检测框去重）    | 同上             |
 *  |   ├ ellipseInterior          | 纯计算（上游内联椭圆约束）      | 同上             |
 *  |   └ takenByNeighbor          | 纯计算（共享内部按中心劈分）    | 同上             |
 *
 * 静默数值差异（不报错只算错，审计先看这里）：
 *  1. `i % w` / `i / w` / `p % w` / `p / w` 全是 **Kotlin 整数除法** → 一律 Math.trunc。
 *     直接写 `/` 得到浮点下标，数组取值 undefined 且不抛错。
 *  2. `for (p in 0..w * h)` **含右端**（共 w*h+1 次）：右端恒为「不在内」，作用是把最后一串 run 收尾；
 *     写成 `p < w * h` 会丢掉最后一段行程。
 *  3. `runs.size > 65536` 的上限检查在**每次追加后**都要判（含收尾那次），漏判会让超大掩码通过。
 *  4. `sortedByDescending { it.second }` 是稳定排序；JS sort 自 ES2019 稳定，比较器只比 second，等价。
 *  5. `.72f` / `1.2f` / `.5f` / `20f` 是 Float 阈值，不要改写成百分比整数。
 *  6. `(rect.width() * rect.height())` 是 **Int 相乘**再当分母（分子 Float）；宽或高为 0 时上游得 Infinity/NaN，
 *     本端同值（JS 浮点除零同样是 Infinity/NaN），不要加保护改变语义。
 *  7. `it.layoutBox == it.textBox` 是 data class **结构化相等** → 本端逐字段比较（sameTextBox）。
 *  8. `raster` 里 `((x - left + .5f) * shape.width / bounds.width())` 分子是 Float，整体是**浮点除法**，
 *     末尾 `.toInt()` 向零截断 → Math.trunc；别误用整数除法。`coerceIn(0, shape.width - 1)` 在 width<=0 时
 *     上游会抛 IllegalArgumentException，本端按夹取处理（不抛），差异只影响退化输入。
 *  9. attach 的 `budget` 上游是 Long：`minOf(4L * 1024 * 1024, bitmap.width.toLong() * bitmap.height * 2)`，
 *     **min 的两个操作数都是 Long**，面积也按 `crop.width().toLong() * crop.height()` 先提 Long 再比。
 * 10. attach 的暗背景反转判据是 `((bg ushr 16 and 255) + (bg ushr 8 and 255) + (bg and 255)) < 384`：
 *     三通道**和**小于 384 才反转，且反转是 `xor 0x00ffffff`（保留 alpha），不是取反整型。
 * 11. 椭圆约束的分母是 `bounds.width / 2f - 2`：`width / 2f` 是**浮点**除法（7 -> 3.5），
 *     `.coerceAtLeast(1f)` 只夹下界；写成整数除法会让约束整体内缩。
 * 12. `x in bubbles[j].bounds.left until bubbles[j].bounds.right` 是**左闭右开**；写成 <= 会把边界像素错判给邻框。
 * 13. `distance(b) < ownDistance || distance(b) == ownDistance && j < index` 的优先级是
 *     `(d < own) || ((d == own) && (j < index))`；平手时下标小者赢，改成 <= 会让先到者被抢走。
 * 14. `covered < source.width().toFloat() * source.height() * .72f` 用的是**未裁剪的源框面积**当分母，
 *     不是裁剪后交集面积。
 * 15. `aiContainers.indexOfFirst { it.containerId == region.aiGeometry?.containerId }.takeIf { it >= 0 } ?: owner(...)`：
 *     AI 容器命中时**不再**跑像素归属；把两步都对会让 AI 框被本地证据改写。
 *
 * 形态差异：
 *  - object -> 全静态类；internal -> export（ArkTS 无模块内可见性）；
 *  - android.graphics.Rect -> MangaShapeRect（MangaShapeGeometry.ets；width()/height() -> width/height 取值器）；
 *  - android.graphics.Bitmap -> image.PixelMap（平台替身口径见 model/ReadSessionState.ets 文件头）；
 *  - IntArray / BooleanArray -> number[] / boolean[]；`require(...)` -> throw new Error（消息与上游逐字一致）；
 *  - 上游 MangaTextBox.pixels(width, height) 是 MangaPageComposer.kt 的顶层扩展函数 ->
 *    从 './MangaPageComposer' 导入同名同义导出函数 mangaTextBoxPixels；
 *  - MangaPageComposer.background(bitmap, rect) -> 本端附加的缓冲级入口 backgroundIn(buffer, rect, pad)
 *    （同一实现，只为已持有 buffer 时避免整图重复解码）；
 *  - Kotlin data class `copy(...)` -> 本文件私有助手 withRegion(...)（15 个字段逐项搬运，沿用 MangaAiSafety.ets 口径）；
 *  - regroup 内部局部函数 `fun support(index, members)` -> 私有静态方法 support(...)，捕捉的上下文改为显式参数；
 *  - attach 里的内联 lambda / filter / any 判据 -> 公开静态方法 aiContainerAccepted / aiBubbleOverlapsDetection /
 *    ellipseInterior / takenByNeighbor（**语义不变**，拆出来只为让纯算部分能被不变量 oracle 直接对拍）。
 *
 * 像素层状态：① 读写像素接口（MangaPixelBuffer 同步孪生）、② MangaBubbleMaskAnalyzer.estimateBubbleInterior、
 * ③ MangaPageComposer.backgroundIn 三项均已落地，attach 不再有平台缺口。
 *
 * 对拍：.tmp-work/geom-slices/（不进库）。owner / encode / raster / aiContainerAccepted /
 * aiBubbleOverlapsDetection / ellipseInterior / takenByNeighbor 与独立参考实现对拍；
 * attach 的编排另有端到端对拍（注入确定性解码与掩码分析器，逐区域比对结果字段）。
 */
import { image } from '@kit.ImageKit';
import { MangaAiGeometry } from '../../../../domain/model/manga/MangaAiGeometry';
import {
  MangaBubbleShape, MangaSourceLine, MangaTextBox, MangaTranslatedRegion, MangaTranslationPlan
} from '../../../../domain/model/manga/MangaTranslation';
import {
  MangaPixelBuffer, mangaPixelBufferFromPixelMapSync, mangaPixelBufferGetPixels
} from '../../../../domain/reader/MangaPixelBuffer';
import { MangaBubbleDetection } from './MangaBubbleDetection';
import {
  MangaBubbleMaskAnalyzer, MangaBubbleMaskBubbleInput, MangaBubbleMaskPoint, MangaBubbleMaskPolygon
} from './MangaBubbleMaskAnalyzer';
import { MangaInstanceMask, MangaShapeRect } from './MangaShapeGeometry';
import { MangaTextLineGrouping } from './MangaTextLineGrouping';
import { mangaTextBoxPixels, MangaPageComposer } from './MangaPageComposer';

/** 上游 data class 的结构化相等（仅本文件用到的 MangaTextBox 四字段）。 */
function sameTextBox(a: MangaTextBox, b: MangaTextBox): boolean {
  return a.left === b.left && a.top === b.top && a.right === b.right && a.bottom === b.bottom;
}

/** 上游 `region.copy(id = ..., textBox = ..., layoutBox = ...)`：15 个字段逐项搬运，其余保持不变。 */
function withRegion(region: MangaTranslatedRegion, id: string, textBox: MangaTextBox,
  layoutBox: MangaTextBox): MangaTranslatedRegion {
  return new MangaTranslatedRegion(id, region.original, region.translation, textBox, layoutBox,
    region.eraseBoxes, region.vertical, region.sourceFontSize, region.recognitionBox, region.bubbleShape,
    region.sourceLines, region.aiGeometry, region.fontMeasurement, region.typesetting,
    region.sourceColumnCount);
}

export class MangaContainerGeometry {
  /** 上游 private fun normalized(rect, width, height)：左/上 +0.01f，右/下不偏。 */
  private static normalized(rect: MangaShapeRect, width: number, height: number): MangaTextBox {
    return new MangaTextBox((rect.left + 0.01) * 1000 / width, (rect.top + 0.01) * 1000 / height,
      rect.right * 1000 / width, rect.bottom * 1000 / height);
  }

  /** 容器归属：重叠够大、且与次优候选拉开 1.2 倍差距时才算唯一归属。 */
  static owner(rect: MangaShapeRect, bubbles: MangaBubbleDetection[]): number | null {
    // 上游 Pair<Int, Float> -> number[] 两元组 [index, score]
    const candidates: number[][] = [];
    for (let index = 0; index < bubbles.length; index++) {
      const b = bubbles[index].bounds;
      const overlap = Math.max(0, Math.min(rect.right, b.right) - Math.max(rect.left, b.left)) *
        Math.max(0, Math.min(rect.bottom, b.bottom) - Math.max(rect.top, b.top)) /
        (rect.width * rect.height);
      if (overlap < 0.72) {
        continue;
      }
      candidates.push([index, overlap / (b.width * b.height)]);
    }
    candidates.sort((x: number[], y: number[]): number => y[1] - x[1]);
    if (candidates.length > 1 && candidates[0][1] < candidates[1][1] * 1.2) {
      return null;
    }
    return candidates.length === 0 ? null : candidates[0][0];
  }

  /** 翻译前先按单个 OCR 行归属：相邻气泡绝不共用请求 ID。 */
  static regroup(width: number, height: number, regions: MangaTranslatedRegion[],
    detections: MangaBubbleDetection[], mergeLooseLines: boolean = false): MangaTranslatedRegion[] {
    const bubbles = detections.filter((detection: MangaBubbleDetection): boolean => detection.kind === 0);
    const pieces: MangaTranslatedRegion[] = [];
    for (const block of regions) {
      if (block.sourceLines.length === 0) {
        pieces.push(block);
        continue;
      }
      for (const line of block.sourceLines) {
        // 上游 block.copy(original = line.text, translation = line.text, textBox = line.bounds,
        //   layoutBox = line.bounds, eraseBoxes = listOf(line.bounds), sourceLines = listOf(line))
        pieces.push(new MangaTranslatedRegion(block.id, line.text, line.text, line.bounds, line.bounds,
          [line.bounds], block.vertical, block.sourceFontSize, block.recognitionBox, block.bubbleShape,
          [line], block.aiGeometry, block.fontMeasurement, block.typesetting, block.sourceColumnCount));
      }
    }
    // Kotlin linkedMapOf 保插入顺序 -> keys 数组 + Map
    const keys: string[] = [];
    const groups = new Map<string, MangaTranslatedRegion[]>();
    for (const region of pieces) {
      const container = MangaContainerGeometry.owner(
        mangaTextBoxPixels(region.textBox, width, height), bubbles);
      const key = container !== null ? `bubble:${container}` :
        (mergeLooseLines && region.sourceLines.length > 0 ? 'free:ocr' : `free:${region.id}`);
      const existing = groups.get(key);
      if (existing === undefined) {
        keys.push(key);
        groups.set(key, [region]);
      } else {
        existing.push(region);
      }
    }
    const partitions: MangaTranslatedRegion[][] = [];
    for (const key of keys) {
      const members = groups.get(key) as MangaTranslatedRegion[];
      if (key.startsWith('bubble:')) {
        partitions.push(MangaTextLineGrouping.order(members, width, height));
      } else {
        for (const group of MangaTextLineGrouping.split(members, width, height)) {
          partitions.push(group);
        }
      }
    }
    let preserveIds = partitions.every((members: MangaTranslatedRegion[]): boolean => members.length === 1);
    if (preserveIds) {
      const ids = new Set<string>();
      for (const members of partitions) {
        ids.add(members[0].id);
      }
      preserveIds = ids.size === partitions.length;
    }
    const originals = new Map<string, MangaTranslatedRegion>();
    for (const region of regions) {
      originals.set(region.id, region);
    }
    // 上游 partitions.map { it.map { r -> r.id }.toSet() }：JS Set 与 Kotlin LinkedHashSet 同为插入序
    const memberships: Set<string>[] = partitions.map((members: MangaTranslatedRegion[]): Set<string> => {
      const set = new Set<string>();
      for (const member of members) {
        set.add(member.id);
      }
      return set;
    });
    const result: MangaTranslatedRegion[] = [];
    for (let index = 0; index < partitions.length; index++) {
      const members = partitions[index];
      const sourceBounds = MangaContainerGeometry.support(index, members, memberships, originals, partitions);
      if (members.length === 1) {
        const single = members[0];
        const id = preserveIds ? single.id : `r${index}`;
        const layoutBox = sameTextBox(single.layoutBox, single.textBox) ? sourceBounds : single.layoutBox;
        result.push(withRegion(single, id, sourceBounds, layoutBox));
        continue;
      }
      let verticalCount = 0;
      for (const member of members) {
        if (member.vertical) {
          verticalCount++;
        }
      }
      // 上游 members.count { it.vertical } > members.size / 2（整数除法）
      const vertical = verticalCount > Math.trunc(members.length / 2);
      const ordered = MangaTextLineGrouping.order(members, width, height);
      const texts: string[] = ordered.map((member: MangaTranslatedRegion): string => member.original);
      const text = texts.join('\n');
      const erasures: MangaTextBox[] = [];
      const source: MangaSourceLine[] = [];
      for (const member of ordered) {
        for (const box of member.eraseBoxes) {
          erasures.push(box);
        }
        for (const line of member.sourceLines) {
          source.push(line);
        }
      }
      if (!(erasures.length <= 128 && source.length <= 128)) {
        throw new Error('Too many source lines in one text region');
      }
      result.push(new MangaTranslatedRegion(`r${index}`, text, text, sourceBounds, null, erasures,
        vertical, null, null, null, source, null, null, null, null));
    }
    return result;
  }

  /**
   * 上游 regroup 内的局部函数 `support(index, members)`：只在该分区独占该 OCR 块、且该块源框不与他人重叠时，
   * 才把整块源范围并进来。
   */
  private static support(index: number, members: MangaTranslatedRegion[], memberships: Set<string>[],
    originals: Map<string, MangaTranslatedRegion>, partitions: MangaTranslatedRegion[][]): MangaTextBox {
    const boxes: MangaTextBox[] = members.map((member: MangaTranslatedRegion): MangaTextBox => member.textBox);
    for (const id of memberships[index]) {
      let owners = 0;
      for (const membership of memberships) {
        if (membership.has(id)) {
          owners++;
        }
      }
      if (owners !== 1) {
        continue;
      }
      const original = originals.get(id);
      if (original === undefined) {
        continue;
      }
      const originalBox = original.textBox;
      let overlapsOther = false;
      for (let j = 0; j < partitions.length && !overlapsOther; j++) {
        if (j === index) {
          continue;
        }
        for (const other of partitions[j]) {
          const b = other.textBox;
          if (originalBox.left < b.right && originalBox.right > b.left &&
            originalBox.top < b.bottom && originalBox.bottom > b.top) {
            overlapsOther = true;
            break;
          }
        }
      }
      if (!overlapsOther) {
        boxes.push(originalBox);
      }
    }
    let left = boxes[0].left;
    let top = boxes[0].top;
    let right = boxes[0].right;
    let bottom = boxes[0].bottom;
    for (const box of boxes) {
      left = Math.min(left, box.left);
      top = Math.min(top, box.top);
      right = Math.max(right, box.right);
      bottom = Math.max(bottom, box.bottom);
    }
    return new MangaTextBox(left, top, right, bottom);
  }

  /**
   * 上游 attach 里的模型容器框复核（file:85-95）：容器必须**包住**原文（recognitionBox 优先），
   * 且面积不超过原文的 20 倍——幻觉大框一旦进遮罩分析，擦除范围会跟着错。
   */
  static aiContainerAccepted(container: MangaTextBox, text: MangaTextBox): boolean {
    const covers = container.left <= text.left && container.top <= text.top &&
      container.right >= text.right && container.bottom >= text.bottom;
    if (!covers) {
      return false;
    }
    const textArea = (text.right - text.left) * (text.bottom - text.top);
    const containerArea = (container.right - container.left) * (container.bottom - container.top);
    return !(containerArea / Math.max(textArea, 1) > 20);
  }

  /**
   * 上游 attach 的检测框去重（file:101-105）：模型框与检测框的重叠达到**检测框**面积一半时，
   * 检测框视为重复证据被丢弃（AI 实例即便相接也各自保留）。
   */
  static aiBubbleOverlapsDetection(ai: MangaShapeRect, detection: MangaShapeRect): boolean {
    const overlap = Math.max(0, Math.min(ai.right, detection.right) - Math.max(ai.left, detection.left)) *
      Math.max(0, Math.min(ai.bottom, detection.bottom) - Math.max(ai.top, detection.top));
    return overlap >= detection.width * detection.height * 0.5;
  }

  /**
   * 上游 attach 的椭圆约束（file:143-147）：裁剪区里到气泡中心归一化距离 < 1 的点。
   * 分母是 `bounds.width / 2f - 2` 再 `coerceAtLeast(1f)`：浮点除法，只夹下界。
   */
  static ellipseInterior(crop: MangaShapeRect, bounds: MangaShapeRect): boolean[] {
    const radiusX = Math.max(bounds.width / 2 - 2, 1);
    const radiusY = Math.max(bounds.height / 2 - 2, 1);
    const centerX = (bounds.left + bounds.right) / 2;
    const centerY = (bounds.top + bounds.bottom) / 2;
    const result: boolean[] = [];
    for (let p = 0; p < crop.width * crop.height; p++) {
      const x = (p % crop.width + crop.left - centerX) / radiusX;
      const y = (Math.trunc(p / crop.width) + crop.top - centerY) / radiusY;
      result.push(x * x + y * y < 1);
    }
    return result;
  }

  /**
   * 上游 attach 的共享内部劈分（file:154-166）：同一点被更近的检测框占据，或同距但下标更小的检测框占据时，
   * 该点归对方（连接颈不得把两个实例并成一个）。
   */
  static takenByNeighbor(x: number, y: number, index: number, ownBounds: MangaShapeRect,
    bubbles: MangaBubbleDetection[], owners: (number | null)[]): boolean {
    const ownDistance = MangaContainerGeometry.distanceSquared(x, y, ownBounds);
    for (let j = 0; j < bubbles.length; j++) {
      if (j === index) {
        continue;
      }
      let assigned = false;
      for (const owner of owners) {
        if (owner === j) {
          assigned = true;
          break;
        }
      }
      if (!assigned) {
        continue;
      }
      const other = bubbles[j].bounds;
      if (!(x >= other.left && x < other.right && y >= other.top && y < other.bottom)) {
        continue;
      }
      const distance = MangaContainerGeometry.distanceSquared(x, y, other);
      if (distance < ownDistance || (distance === ownDistance && j < index)) {
        return true;
      }
    }
    return false;
  }

  /** 上游 attach 局部 fun distance：按检测框宽高归一化的平方距离。 */
  private static distanceSquared(x: number, y: number, box: MangaShapeRect): number {
    const dx = (x - (box.left + box.right) / 2) / box.width;
    const dy = (y - (box.top + box.bottom) / 2) / box.height;
    return dx * dx + dy * dy;
  }

  /**
   * 上游 attach：模型气泡框复核、按气泡裁块、估计内部掩码、按检测中心劈开共享内部、编码成 MangaBubbleShape。
   * 像素读取一次解码（MangaPixelBuffer），背景取样复用 composer 的 backgroundIn；掩码估计交
   * MangaBubbleMaskAnalyzer.estimateBubbleInterior（含椭圆约束重试）。
   */
  static attach(bitmap: image.PixelMap, plan: MangaTranslationPlan, detections: MangaBubbleDetection[],
    acceptAiContainers: boolean = true): MangaTranslationPlan {
    const buffer: MangaPixelBuffer = mangaPixelBufferFromPixelMapSync(bitmap);
    const width = buffer.width;
    const height = buffer.height;
    // 模型给的气泡框必须先被复核，再 distinctBy(containerId)（首次出现者胜）。
    const aiContainers: MangaAiGeometry[] = [];
    if (acceptAiContainers) {
      const containerIds: string[] = [];
      for (const region of plan.regions) {
        const geometry = region.aiGeometry;
        if (geometry === null) {
          continue;
        }
        const containerId = geometry.containerId;
        if (containerId === null || containerId.trim().length === 0) {
          continue;
        }
        const container = geometry.containerBox;
        if (container === null) {
          continue;
        }
        const text = region.recognitionBox !== null ? region.recognitionBox : region.textBox;
        if (!MangaContainerGeometry.aiContainerAccepted(container, text)) {
          continue;
        }
        let duplicate = false;
        for (const known of containerIds) {
          if (known === containerId) {
            duplicate = true;
            break;
          }
        }
        if (duplicate) {
          continue;
        }
        containerIds.push(containerId);
        aiContainers.push(geometry);
      }
    }
    const aiBubbles: MangaBubbleDetection[] = [];
    for (const geometry of aiContainers) {
      const container = geometry.containerBox;
      if (container === null) {
        continue;
      }
      const rect = mangaTextBoxPixels(container, width, height);
      aiBubbles.push(new MangaBubbleDetection(
        new MangaShapeRect(rect.left, rect.top, rect.right, rect.bottom), 1, 0));
    }
    // AI 实例即便相接也各自保留；本地检测框只作补充证据。
    const bubbles: MangaBubbleDetection[] = [];
    for (const bubble of aiBubbles) {
      bubbles.push(bubble);
    }
    for (const detection of detections) {
      if (detection.kind !== 0) {
        continue;
      }
      let duplicated = false;
      for (const ai of aiBubbles) {
        if (MangaContainerGeometry.aiBubbleOverlapsDetection(ai.bounds, detection.bounds)) {
          duplicated = true;
          break;
        }
      }
      if (!duplicated) {
        bubbles.push(detection);
      }
    }
    if (bubbles.length === 0 || plan.regions.length === 0) {
      return plan;
    }
    // AI 容器命中时直接采信它的下标；否则回到像素重叠归属。
    const owners: (number | null)[] = [];
    for (const region of plan.regions) {
      const containerId = region.aiGeometry === null ? null : region.aiGeometry.containerId;
      let found = -1;
      for (let index = 0; index < aiContainers.length; index++) {
        if (aiContainers[index].containerId === containerId) {
          found = index;
          break;
        }
      }
      if (found >= 0) {
        owners.push(found);
        continue;
      }
      const anchor = region.recognitionBox !== null ? region.recognitionBox : region.textBox;
      owners.push(MangaContainerGeometry.owner(mangaTextBoxPixels(anchor, width, height), bubbles));
    }
    let budget = Math.min(4 * 1024 * 1024, width * height * 2);
    const shapes = new Map<number, MangaBubbleShape | null>();
    for (let index = 0; index < bubbles.length; index++) {
      const members: MangaTranslatedRegion[] = [];
      for (let regionIndex = 0; regionIndex < plan.regions.length; regionIndex++) {
        if (owners[regionIndex] === index) {
          members.push(plan.regions[regionIndex]);
        }
      }
      if (members.length === 0) {
        shapes.set(index, null);
        continue;
      }
      const bounds = bubbles[index].bounds;
      const crop = new MangaShapeRect(Math.max(0, bounds.left - 12), Math.max(0, bounds.top - 12),
        Math.min(width, bounds.right + 12), Math.min(height, bounds.bottom + 12));
      const area = crop.width * crop.height;
      if (area > 1024 * 1024 || area > budget) {
        shapes.set(index, null);
        continue;
      }
      budget -= area;
      const pixels: number[] = new Array<number>(area).fill(0);
      mangaPixelBufferGetPixels(buffer, pixels, 0, crop.width, crop.left, crop.top, crop.width, crop.height);
      // 背景取第一个成员源框**外侧 pad=3** 的边框采样。
      const bg = MangaPageComposer.backgroundIn(buffer, mangaTextBoxPixels(members[0].textBox, width, height), 3);
      if ((((bg >>> 16) & 255) + ((bg >>> 8) & 255) + (bg & 255)) < 384) {
        for (let p = 0; p < pixels.length; p++) {
          pixels[p] = pixels[p] ^ 0x00ffffff;
        }
      }
      const polygons: MangaBubbleMaskPolygon[] = [];
      for (const member of members) {
        for (const box of member.eraseBoxes) {
          const rect = mangaTextBoxPixels(box, width, height);
          polygons.push(new MangaBubbleMaskPolygon([
            new MangaBubbleMaskPoint(rect.left - crop.left, rect.top - crop.top),
            new MangaBubbleMaskPoint(rect.right - crop.left, rect.top - crop.top),
            new MangaBubbleMaskPoint(rect.right - crop.left, rect.bottom - crop.top),
            new MangaBubbleMaskPoint(rect.left - crop.left, rect.bottom - crop.top)]));
        }
      }
      if (polygons.length === 0) {
        // 上游 polygons.minOf 在空集合上抛 NoSuchElementException；本端显式抛同义错误，不编默认框。
        throw new Error('NoSuchElementException: List is empty.');
      }
      let contentLeft = polygons[0].bounds.left;
      let contentTop = polygons[0].bounds.top;
      let contentRight = polygons[0].bounds.right;
      let contentBottom = polygons[0].bounds.bottom;
      for (const polygon of polygons) {
        const box = polygon.bounds;
        contentLeft = Math.min(contentLeft, box.left);
        contentTop = Math.min(contentTop, box.top);
        contentRight = Math.max(contentRight, box.right);
        contentBottom = Math.max(contentBottom, box.bottom);
      }
      const content = new MangaShapeRect(contentLeft, contentTop, contentRight, contentBottom);
      const memberIndices: number[] = [];
      for (let polygonIndex = 0; polygonIndex < polygons.length; polygonIndex++) {
        memberIndices.push(polygonIndex);
      }
      const output: boolean[] = new Array<boolean>(pixels.length).fill(false);
      const searchBounds = new MangaShapeRect(0, 0, crop.width, crop.height);
      const input = new MangaBubbleMaskBubbleInput(content, memberIndices, searchBounds, null, true);
      let result = MangaBubbleMaskAnalyzer.estimateBubbleInterior(crop.width, crop.height, pixels, polygons,
        input, output);
      if (!result.accepted) {
        // 椭圆只是搜索约束，绝不单独当作最终轮廓。
        const ellipse = MangaContainerGeometry.ellipseInterior(crop, bounds);
        output.fill(false);
        const constrained = new MangaBubbleMaskBubbleInput(content, memberIndices, searchBounds, null, true,
          new MangaInstanceMask(0, 0, crop.width, crop.height, ellipse));
        result = MangaBubbleMaskAnalyzer.estimateBubbleInterior(crop.width, crop.height, pixels, polygons,
          constrained, output);
      }
      if (!result.accepted) {
        shapes.set(index, null);
        continue;
      }
      // 共享内部按检测中心劈开：连接颈不得把两个实例并成一个。
      for (let p = 0; p < output.length; p++) {
        if (!output[p]) {
          continue;
        }
        const x = p % crop.width + crop.left;
        const y = Math.trunc(p / crop.width) + crop.top;
        if (MangaContainerGeometry.takenByNeighbor(x, y, index, bounds, bubbles, owners)) {
          output[p] = false;
        }
      }
      // 劈开后的内部只有在仍盖住该气泡源字时才有用（分母用未裁剪源框面积）。
      let lostSource = false;
      for (const member of members) {
        for (const box of member.eraseBoxes) {
          const source = mangaTextBoxPixels(box, width, height);
          let covered = 0;
          const top = Math.max(source.top, crop.top);
          const bottom = Math.min(source.bottom, crop.bottom);
          const leftEdge = Math.max(source.left, crop.left);
          const rightEdge = Math.min(source.right, crop.right);
          for (let y = top; y < bottom; y++) {
            for (let x = leftEdge; x < rightEdge; x++) {
              if (output[(y - crop.top) * crop.width + x - crop.left]) {
                covered++;
              }
            }
          }
          if (covered < source.width * source.height * 0.72) {
            lostSource = true;
            break;
          }
        }
        if (lostSource) {
          break;
        }
      }
      if (lostSource) {
        shapes.set(index, null);
        continue;
      }
      shapes.set(index, MangaContainerGeometry.encode(`bubble-${index}`, crop, width, height, output));
    }
    const regions: MangaTranslatedRegion[] = [];
    for (let index = 0; index < plan.regions.length; index++) {
      const region = plan.regions[index];
      const ownerIndex = owners[index];
      if (ownerIndex === null) {
        regions.push(region);
        continue;
      }
      const shape = shapes.get(ownerIndex);
      if (shape === undefined || shape === null) {
        regions.push(region);
        continue;
      }
      regions.push(new MangaTranslatedRegion(region.id, region.original, region.translation, region.textBox,
        shape.bounds, region.eraseBoxes, region.vertical, region.sourceFontSize, region.recognitionBox,
        shape, region.sourceLines, region.aiGeometry, region.fontMeasurement, region.typesetting,
        region.sourceColumnCount));
    }
    return new MangaTranslationPlan(regions, plan.terms, plan.noText, plan.localGeometryVersion,
      plan.geometrySource, plan.flows);
  }

  /** 掩码 -> 包围盒 + 行程编码（纯计算）。 */
  private static encode(id: string, crop: MangaShapeRect, width: number, height: number,
    pixels: boolean[]): MangaBubbleShape | null {
    const cropWidth = crop.width;
    let l = cropWidth;
    let r = 0;
    let t = crop.height;
    let b = 0;
    for (let i = 0; i < pixels.length; i++) {
      if (!pixels[i]) {
        continue;
      }
      const x = i % cropWidth;
      const y = Math.trunc(i / cropWidth);
      l = Math.min(l, x);
      r = Math.max(r, x + 1);
      t = Math.min(t, y);
      b = Math.max(b, y + 1);
    }
    if (r <= l || b <= t) {
      return null;
    }
    const w = r - l;
    const h = b - t;
    const total = w * h;
    const runs: number[] = [];
    let start = -1;
    // 上游 for (p in 0..w * h)：含右端，用来收尾最后一串
    for (let p = 0; p <= total; p++) {
      const inside = p < total && pixels[(Math.trunc(p / w) + t) * cropWidth + p % w + l] === true;
      if (inside && start < 0) {
        start = p;
      }
      if (!inside && start >= 0) {
        runs.push(start);
        runs.push(p - start);
        start = -1;
      }
      if (runs.length > 65536) {
        return null;
      }
    }
    return new MangaBubbleShape(id,
      MangaContainerGeometry.normalized(new MangaShapeRect(crop.left + l, crop.top + t, crop.left + r,
        crop.top + b), width, height), w, h, runs);
  }

  /** 行程编码掩码 -> 任意矩形区域的最近邻重采样（纯计算）。 */
  static raster(shape: MangaBubbleShape, width: number, height: number, area: MangaShapeRect): boolean[] {
    const source: boolean[] = [];
    for (let i = 0; i < shape.width * shape.height; i++) {
      source.push(false);
    }
    // 上游 source.fill(true, runs[i], runs[i] + runs[i + 1])
    for (let i = 0; i < shape.runs.length; i += 2) {
      const from = shape.runs[i];
      const to = shape.runs[i] + shape.runs[i + 1];
      for (let j = from; j < to; j++) {
        source[j] = true;
      }
    }
    const bounds = mangaTextBoxPixels(shape.bounds, width, height);
    const areaWidth = area.width;
    const result: boolean[] = [];
    for (let p = 0; p < areaWidth * area.height; p++) {
      const x = p % areaWidth + area.left;
      const y = Math.trunc(p / areaWidth) + area.top;
      if (!(x >= bounds.left && x < bounds.right && y >= bounds.top && y < bounds.bottom)) {
        result.push(false);
        continue;
      }
      const sourceX = Math.min(Math.max(Math.trunc((x - bounds.left + 0.5) * shape.width / bounds.width),
        0), shape.width - 1);
      const sourceY = Math.min(Math.max(Math.trunc((y - bounds.top + 0.5) * shape.height / bounds.height),
        0), shape.height - 1);
      result.push(source[sourceY * shape.width + sourceX]);
    }
    return result;
  }
}
