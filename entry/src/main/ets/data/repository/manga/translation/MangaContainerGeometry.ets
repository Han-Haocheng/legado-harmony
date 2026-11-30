/**
 * MangaContainerGeometry —— 上游 data/repository/manga/translation/MangaContainerGeometry.kt（218 行）逐项复刻。
 * 判据：容器归属、掩码边界恢复与分析分辨率几何。**纯计算真实现 + 不变量 oracle；像素部分只留签名 + TODO**。
 *
 * 三层判类（docs/arkts-three-layer-spec.md §2 Q1：能脱离 UI 独立算 → 数据面 1:1 + oracle）：
 *  | 上游成员                     | 判类                          | 本文件状态        |
 *  | normalized(rect, w, h)       | 纯计算（归一化坐标换算）        | 已实现           |
 *  | owner(rect, bubbles)         | 纯计算（重叠比 + 二级比较）     | 已实现           |
 *  | regroup(w, h, regions, ...)  | 纯计算（分组 / 切分 / 支撑框）  | 已实现           |
 *  | encode(id, crop, w, h, mask) | 纯计算（包围盒 + 行程编码）     | 已实现           |
 *  | raster(shape, w, h, area)    | 纯计算（最近邻重采样）          | 已实现           |
 *  | attach(bitmap, plan, ...)    | 像素（读像素 + 掩码估计）       | 只留签名 + TODO  |
 *
 * 静默数值差异（不报错只算错，审计先看这里）：
 *  1. `i % w` / `i / w` / `p % w` / `p / w` 全是 **Kotlin 整数除法** → 一律 Math.floor。
 *     直接写 `/` 得到浮点下标，数组取值 undefined 且不抛错。
 *  2. `for (p in 0..w * h)` **含右端**（共 w*h+1 次）：右端恒为「不在内」，作用是把最后一串 run 收尾；
 *     写成 `p < w * h` 会丢掉最后一段行程。
 *  3. `runs.size > 65536` 的上限检查在**每次追加后**都要判（含收尾那次），漏判会让超大掩码通过。
 *  4. `sortedByDescending { it.second }` 是稳定排序；JS sort 自 ES2019 稳定，比较器只比 second，等价。
 *  5. `.72f` 与 `1.2f` 是 Float 阈值，不要改写成百分比整数。
 *  6. `(rect.width() * rect.height())` 是 **Int 相乘**再当分母（分子 Float）；宽或高为 0 时上游得 Infinity/NaN，
 *     本端同值（JS 浮点除零同样是 Infinity/NaN），不要加保护改变语义。
 *  7. `it.layoutBox == it.textBox` 是 data class **结构化相等** → 本端逐字段比较（sameTextBox）；
 *     改成引用比较会让所有框都判不等，layoutBox 永远不跟随 sourceBounds。
 *  8. `raster` 里 `((x - left + .5f) * shape.width / bounds.width())` 分子是 Float，整体是**浮点除法**，
 *     末尾 `.toInt()` 向零截断 → Math.trunc；别误用整数除法。`coerceIn(0, shape.width - 1)` 在 width<=0 时
 *     上游会抛 IllegalArgumentException，本端按 Math.min/Math.max 夹取（不抛），差异只影响退化输入。
 *
 * 形态差异：
 *  - object -> 全静态类；internal -> export（ArkTS 无模块内可见性）；
 *  - android.graphics.Rect -> MangaShapeRect（MangaShapeGeometry.ets；width()/height() -> width/height 取值器）；
 *  - android.graphics.Bitmap -> image.PixelMap（平台替身口径见 model/ReadSessionState.ets 文件头）；
 *  - IntArray / BooleanArray -> number[] / boolean[]；`require(...)` -> throw new Error（消息与上游逐字一致）；
 *  - 上游 MangaTextBox.pixels(width, height) 是 MangaPageComposer.kt 的顶层扩展函数 ->
 *    从 './MangaPageComposer' 导入同名同义导出函数 mangaTextBoxPixels；
 *  - Kotlin data class `copy(...)` -> 本文件私有助手 withRegion(...)（15 个字段逐项搬运，沿用 MangaAiSafety.ets 口径）；
 *  - regroup 内部局部函数 `fun support(index, members)` -> 私有静态方法 support(...)，捕捉的上下文改为显式参数。
 *
 * TODO(像素层，见 attach)：缺口是**平台能力 + 未落地依赖**，不是算术——
 *   ① Bitmap.getPixels / setPixels 的等价读像素接口（PixelMap 走 readPixelsToBuffer + ArrayBuffer 视图）；
 *   ② MangaBubbleMaskAnalyzer.estimateBubbleInterior：已落地为 MangaBubbleMaskAnalyzer.ets（本批写时仍未被 git 跟踪），
 *      嵌套类型改名为 MangaBubbleMaskPoint / MangaBubbleMaskPolygon / MangaBubbleMaskBubbleInput，取用时按该文件的确切名；
 *   ③ MangaPageComposer.background（本批已留签名，实现依赖 ①）；
 *   ④ BooleanArray(size) { predicate } 的等价构造（本批只在纯计算处用显式循环，不需要它）。
 * 结论：attach 剩下的唯一硬阻塞是 ①（读写像素的平台接口）；② 已可引用，③ 的前置也是 ①。
 */
import { image } from '@kit.ImageKit';
import {
  MangaBubbleShape, MangaSourceLine, MangaTextBox, MangaTranslatedRegion, MangaTranslationPlan
} from '../../../../domain/model/manga/MangaTranslation';
import { MangaBubbleDetection } from './MangaBubbleDetection';
import { MangaShapeRect } from './MangaShapeGeometry';
import { MangaTextLineGrouping } from './MangaTextLineGrouping';
import { mangaTextBoxPixels } from './MangaPageComposer';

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
      const vertical = verticalCount > Math.floor(members.length / 2);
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
   * 上游 attach：模型气泡框复核、按气泡裁块、估计内部掩码、按检测中心劈开共享内部、编码成 MangaBubbleShape。
   * TODO(像素层)：见文件头 TODO ① ② ③；本条只留签名，不写自证替身。
   */
  static attach(bitmap: image.PixelMap, plan: MangaTranslationPlan, detections: MangaBubbleDetection[],
    acceptAiContainers: boolean = true): MangaTranslationPlan {
    throw new Error('TODO: MangaContainerGeometry.attach 缺 Bitmap.getPixels/setPixels 等价读像素接口（见文件头 ①）；' +
      'MangaBubbleMaskAnalyzer 与 MangaPageComposer.background 的签名已就位，background 同样等 ①' +
      `（acceptAiContainers=${acceptAiContainers}，detections=${detections.length}）`);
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
      const y = Math.floor(i / cropWidth);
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
      const inside = p < total && pixels[(Math.floor(p / w) + t) * cropWidth + p % w + l] === true;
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
      const y = Math.floor(p / areaWidth) + area.top;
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
