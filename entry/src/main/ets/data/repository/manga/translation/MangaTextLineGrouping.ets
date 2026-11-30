/**
 * MangaTextLineGrouping —— 上游 MangaTextLineGrouping.kt（116 行）逐项复刻。
 * 保守的行分组：邻近图 → 最小生成森林 → 长边切分 → 车道聚类排序。物理容器归属由调用方处理。
 *
 * 静默数值差异（不会报错只会计错，审计时先看这里）：
 *  1. `sizes[size / 2]`、`others[others.size / 2]`、`brightestCount / 2` 这类 **Kotlin 整数除法** -> 全部用 Math.floor；
 *     直接写 `/` 会得到浮点下标，数组取值变 undefined 且不抛错。
 *  2. `.coerceAtLeast(1f)` -> Math.max(x, 1)：厚度下限影响后面所有比值（1.6f / 2.5f / .35f / 1.1f 阈值）。
 *  3. `(0..3).map` + min()/max() -> 显式循环：Kotlin 的 min()/max() 在空集合上抛错，JS Math.min(...[]) 返回 Infinity，
 *     本文件用显式循环保持「非空时才有意义」的语义。
 *  4. `sortedWith(compareBy({gap},{a},{b}))` -> 三级比较器：**必须**保留 a/b 的次级排序，否则等距边顺序随引擎变化。
 *  5. `maxBy { it.gap }` 取**首个**最大值（Kotlin 语义），落成循环里的严格 `>` 更新，不能用 Math.max 后找下标（会取到末个）。
 *  6. Float 运算全程保持 number：上游中途没有 Float/Double 转换，这里也不引入。
 *
 * 形态差异：object -> 全静态类；`private data class` -> 私有 class；ArrayDeque -> 数组 + 头指针；
 * 并查集 `parent` 路径折半（path halving）按上游写法保留；`it !== longest` 的对象同一性比较 -> JS 引用比较（同一语义）。
 */
import { MangaTranslatedRegion } from '../../../../domain/model/manga/MangaTranslation';
import { mangaTextQuadEdgeLengths, mangaTextQuadPixelCorners } from './MangaSourceGeometry';

/** 上游 private data class Line。 */
class MangaTextLineGeom {
  readonly left: number;
  readonly top: number;
  readonly right: number;
  readonly bottom: number;
  readonly thickness: number;
  readonly vertical: boolean;
  readonly angle: number;
  readonly corners: number[];

  constructor(left: number, top: number, right: number, bottom: number, thickness: number,
    vertical: boolean, angle: number, corners: number[]) {
    this.left = left;
    this.top = top;
    this.right = right;
    this.bottom = bottom;
    this.thickness = thickness;
    this.vertical = vertical;
    this.angle = angle;
    this.corners = corners;
  }

  get cx(): number {
    return (this.left + this.right) / 2;
  }

  get cy(): number {
    return (this.top + this.bottom) / 2;
  }
}

/** 上游 private data class Edge。 */
class MangaTextLineCandidate {
  readonly a: number;
  readonly b: number;
  readonly gap: number;

  constructor(a: number, b: number, gap: number) {
    this.a = a;
    this.b = b;
    this.gap = gap;
  }
}

/** 上游 private fun line(region, width, height)。 */
function mangaTextLineOf(region: MangaTranslatedRegion, width: number, height: number): MangaTextLineGeom {
  const box = region.textBox;
  // 上游 sourceLines.singleOrNull()?.quad：恰好一条源行时取它的 quad
  const single = region.sourceLines.length === 1 ? region.sourceLines[0] : null;
  const quad = single === null ? null : single.quad;
  const corners = quad === null ? null : mangaTextQuadPixelCorners(quad, width, height);
  const edges = quad === null ? null : mangaTextQuadEdgeLengths(quad, width, height);
  const angle = corners === null ? 0 : Math.atan2(corners[3] - corners[1], corners[2] - corners[0]);
  const l = box.left * width / 1000;
  const r = box.right * width / 1000;
  const t = box.top * height / 1000;
  const b = box.bottom * height / 1000;
  let thickness: number;
  if (region.vertical) {
    thickness = edges === null ? (r - l) : edges[0];
  } else {
    thickness = edges === null ? (b - t) : edges[1];
  }
  thickness = Math.max(thickness, 1);
  const fallback: number[] = [l, t, r, t, r, b, l, b];
  return new MangaTextLineGeom(l, t, r, b, thickness, region.vertical, angle, corners === null ? fallback : corners);
}

/** 上游 private fun projected(line, angle)：返回 [minX, minY, maxX, maxY]。 */
function mangaTextLineProjected(line: MangaTextLineGeom, angle: number): number[] {
  const cos = Math.cos(angle);
  const sin = Math.sin(angle);
  let minX = Number.MAX_VALUE;
  let minY = Number.MAX_VALUE;
  let maxX = -Number.MAX_VALUE;
  let maxY = -Number.MAX_VALUE;
  for (let i = 0; i < 4; i++) {
    const x = line.corners[i * 2] * cos + line.corners[i * 2 + 1] * sin;
    const y = -line.corners[i * 2] * sin + line.corners[i * 2 + 1] * cos;
    if (x < minX) {
      minX = x;
    }
    if (y < minY) {
      minY = y;
    }
    if (x > maxX) {
      maxX = x;
    }
    if (y > maxY) {
      maxY = y;
    }
  }
  return [minX, minY, maxX, maxY];
}

export class MangaTextLineGrouping {

  static split(regions: MangaTranslatedRegion[], width: number, height: number): MangaTranslatedRegion[][] {
    if (regions.length <= 1) {
      return [regions];
    }
    if (!(regions.length <= 256)) {
      throw new Error('Too many loose OCR lines');
    }
    const lines: MangaTextLineGeom[] = [];
    for (const region of regions) {
      lines.push(mangaTextLineOf(region, width, height));
    }
    const candidates: MangaTextLineCandidate[] = [];
    for (let i = 0; i < lines.length; i++) {
      for (let j = i + 1; j < lines.length; j++) {
        const a = lines[i];
        const b = lines[j];
        if (a.vertical !== b.vertical) {
          continue;
        }
        if (Math.max(a.thickness, b.thickness) / Math.min(a.thickness, b.thickness) > 1.6) {
          continue;
        }
        if (Math.abs(a.angle - b.angle) > 0.22) {
          continue;
        }
        const size = Math.min(a.thickness, b.thickness);
        const midAngle = (a.angle + b.angle) / 2;
        const aa = mangaTextLineProjected(a, midAngle);
        const bb = mangaTextLineProjected(b, midAngle);
        const overlapX = Math.min(aa[2], bb[2]) - Math.max(aa[0], bb[0]);
        const overlapY = Math.min(aa[3], bb[3]) - Math.max(aa[1], bb[1]);
        const gapX = Math.max(0, Math.max(aa[0], bb[0]) - Math.min(aa[2], bb[2]));
        const gapY = Math.max(0, Math.max(aa[1], bb[1]) - Math.min(aa[3], bb[3]));
        const sizeAlong = a.vertical ? Math.min(aa[3] - aa[1], bb[3] - bb[1]) : Math.min(aa[2] - aa[0], bb[2] - bb[0]);
        const across = a.vertical ? gapX : gapY;
        const overlapAlong = a.vertical ? overlapY : overlapX;
        const aligned = overlapAlong >= sizeAlong * 0.25 && across <= size * 2.5;
        let sameLane: boolean;
        if (a.vertical) {
          sameLane = Math.abs(aa[0] + aa[2] - bb[0] - bb[2]) / 2 <= size * 0.35 && gapY <= size * 1.1;
        } else {
          sameLane = Math.abs(aa[1] + aa[3] - bb[1] - bb[3]) / 2 <= size * 0.35 && gapX <= size * 1.1;
        }
        if (aligned || sameLane) {
          candidates.push(new MangaTextLineCandidate(i, j, aligned ? across : Math.max(gapX, gapY)));
        }
      }
    }
    const parent: number[] = [];
    for (let i = 0; i < regions.length; i++) {
      parent.push(i);
    }
    const root = (i: number): number => {
      let p = i;
      while (p !== parent[p]) {
        parent[p] = parent[parent[p]];
        p = parent[p];
      }
      return p;
    };
    // 上游 sortedWith(compareBy({gap},{a},{b}))：三级全序，等距边不依赖引擎排序稳定性
    const ordered = candidates.slice();
    ordered.sort((x: MangaTextLineCandidate, y: MangaTextLineCandidate) => {
      if (x.gap !== y.gap) {
        return x.gap < y.gap ? -1 : 1;
      }
      if (x.a !== y.a) {
        return x.a - y.a;
      }
      return x.b - y.b;
    });
    const tree: MangaTextLineCandidate[] = [];
    for (const edge of ordered) {
      const ra = root(edge.a);
      const rb = root(edge.b);
      if (ra === rb) {
        continue;
      }
      parent[ra] = rb;
      tree.push(edge);
    }
    // 上游 lines.indices.groupBy { root(it) }.values：按首现顺序分组
    const componentKeys: number[] = [];
    const componentMap = new Map<number, number[]>();
    for (let i = 0; i < lines.length; i++) {
      const key = root(i);
      const bucket = componentMap.get(key);
      if (bucket === undefined) {
        componentKeys.push(key);
        componentMap.set(key, [i]);
      } else {
        bucket.push(i);
      }
    }
    const parts: number[][] = [];
    for (const key of componentKeys) {
      const members = componentMap.get(key);
      if (members === undefined) {
        continue;
      }
      for (const part of MangaTextLineGrouping.cut(members, tree.filter((e: MangaTextLineCandidate) =>
        partContainsAll(members, e)), lines)) {
        parts.push(part);
      }
    }
    // 上游 .sortedBy { it.min() } 再逐组 order(...)：切分只产出下标，顺序在这一步定。
    parts.sort((x: number[], y: number[]) => Math.min(...x.slice()) - Math.min(...y.slice()));
    const result: MangaTranslatedRegion[][] = [];
    for (const part of parts) {
      const members: MangaTranslatedRegion[] = [];
      for (const index of part) {
        members.push(regions[index]);
      }
      result.push(MangaTextLineGrouping.order(members, width, height));
    }
    return result;
  }

  private static cut(members: number[], edges: MangaTextLineCandidate[],
    lines: MangaTextLineGeom[]): number[][] {
    if (edges.length === 0) {
      return members.map((m: number) => [m]);
    }
    let longest = edges[0];
    for (const edge of edges) {
      if (edge.gap > longest.gap) {
        longest = edge;
      }
    }
    const others: number[] = [];
    for (const edge of edges) {
      if (edge !== longest) {
        others.push(edge.gap);
      }
    }
    others.sort((x: number, y: number) => x - y);
    const typical = others.length === 0 ? 0 : others[Math.floor(others.length / 2)];
    const sizes: number[] = members.map((m: number) => lines[m].thickness);
    sizes.sort((x: number, y: number) => x - y);
    const median = sizes[Math.floor(sizes.length / 2)];
    if (longest.gap <= Math.max(median * 1.15, typical * 1.8)) {
      return [members];
    }
    const remaining = edges.filter((edge: MangaTextLineCandidate) => edge !== longest);
    const visited = new Set<number>();
    const result: number[][] = [];
    for (const seed of members) {
      if (visited.has(seed)) {
        continue;
      }
      visited.add(seed);
      const part: number[] = [seed];
      const queue: number[] = [seed];
      let head = 0;
      while (head < queue.length) {
        const current = queue[head];
        head++;
        for (const edge of remaining) {
          let next = -1;
          if (edge.a === current) {
            next = edge.b;
          } else if (edge.b === current) {
            next = edge.a;
          } else {
            continue;
          }
          if (!visited.has(next)) {
            visited.add(next);
            part.push(next);
            queue.push(next);
          }
        }
      }
      const partSet = new Set<number>(part);
      const inner = remaining.filter((e: MangaTextLineCandidate) => partSet.has(e.a) && partSet.has(e.b));
      for (const sub of MangaTextLineGrouping.cut(part, inner, lines)) {
        result.push(sub);
      }
    }
    return result;
  }

  /** 先按车道聚类再排序，避免小框抖动打乱同一车道的顺序。 */
  static order(regions: MangaTranslatedRegion[], width: number, height: number): MangaTranslatedRegion[] {
    if (regions.length <= 1) {
      return regions;
    }
    let verticalCount = 0;
    for (const region of regions) {
      if (region.vertical) {
        verticalCount++;
      }
    }
    // 上游 regions.count { it.vertical } > regions.size / 2（整数除法）
    const vertical = verticalCount > Math.floor(regions.length / 2);
    const metrics: MangaTextLineGeom[] = regions.map((r: MangaTranslatedRegion) => mangaTextLineOf(r, width, height));
    let angleSum = 0;
    for (const m of metrics) {
      angleSum += m.angle;
    }
    const angle = angleSum / metrics.length;
    const cos = Math.cos(angle);
    const sin = Math.sin(angle);
    const across = (i: number): number => {
      return vertical ? metrics[i].cx * cos + metrics[i].cy * sin : -metrics[i].cx * sin + metrics[i].cy * cos;
    };
    const along = (i: number): number => {
      return vertical ? -metrics[i].cx * sin + metrics[i].cy * cos : metrics[i].cx * cos + metrics[i].cy * sin;
    };
    const sizes: number[] = metrics.map((m: MangaTextLineGeom) => m.thickness);
    sizes.sort((x: number, y: number) => x - y);
    const tolerance = sizes[Math.floor(sizes.length / 2)] * 0.6;
    const lanes: number[][] = [];
    const indices: number[] = [];
    for (let i = 0; i < metrics.length; i++) {
      indices.push(i);
    }
    indices.sort((x: number, y: number) => {
      const ax = vertical ? -across(x) : across(x);
      const ay = vertical ? -across(y) : across(y);
      if (ax === ay) {
        return 0;
      }
      return ax < ay ? -1 : 1;
    });
    for (const i of indices) {
      let target: number[] | null = null;
      if (lanes.length > 0) {
        const last = lanes[lanes.length - 1];
        if (Math.abs(across(last[0]) - across(i)) <= tolerance) {
          target = last;
        }
      }
      if (target === null) {
        target = [];
        lanes.push(target);
      }
      target.push(i);
    }
    const ordered: MangaTranslatedRegion[] = [];
    for (const lane of lanes) {
      const sorted = lane.slice();
      sorted.sort((x: number, y: number) => {
        const ax = along(x);
        const ay = along(y);
        if (ax === ay) {
          return 0;
        }
        return ax < ay ? -1 : 1;
      });
      for (const index of sorted) {
        ordered.push(regions[index]);
      }
    }
    return ordered;
  }
}

/** 上游 `tree.filter { it.a in part && it.b in part }` 的等价判定。 */
function partContainsAll(members: number[], edge: MangaTextLineCandidate): boolean {
  return members.indexOf(edge.a) >= 0 && members.indexOf(edge.b) >= 0;
}

