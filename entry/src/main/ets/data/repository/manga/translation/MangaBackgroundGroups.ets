/**
 * MangaBackgroundGroups —— 上游 MangaBackgroundGroups.kt（85 行）逐项复刻。
 * 只合并**相接触**的源字形，绝不因为上下文内边距重叠就合并组。
 *
 * 静默数值差异（不会报错只会计错，审计先看这里）：
 *  1. `Rect.inset(-2, -2)` 是**外扩 2 像素**（负 inset 即扩大），写成内缩会让相接的字形不再合并；
 *  2. `Rect.intersects(a, b)` 的语义是**严格重叠**（`a.left < b.right && b.left < a.right && a.top < b.bottom && b.top < a.bottom`），
 *     写成 `<=` 会让“贴边不算接触”变成“贴边算接触”；
 *  3. `a.size + b.size > 8` 与 `union.width * union.height > 1024 * 1024` 是**两个独立上限**，合并前后都要判；
 *  4. 合并后必须 `a.sort()`：组内下标升序是下游稳定遍历的前提，漏掉会让输出顺序随合并路径漂移；
 *  5. `(a + b)` 的并集遍历含 `a` 与 `b` 全部成员（不是只取首元素）；
 *  6. 每合并一次就 `break@outer` 重头再扫（do/while changed），改成一趟扫到底会漏掉传递合并；
 *  7. `width() = right - left`、`height() = bottom - top`，与像素坐标系一致（不是包含端点的 +1）。
 *
 * 形态差异：android.graphics.Rect -> 仓内 MangaTextBox（同名 left/top/right/bottom）；
 * `MutableList<MutableList<Int>>` -> `number[][]`；`Rect.intersects` -> 本文件的 mangaTextBoxIntersects。
 */
import { MangaTextBox } from '../../../../domain/model/manga/MangaTranslation';

function mangaTextBoxIntersects(a: MangaTextBox, b: MangaTextBox): boolean {
  return a.left < b.right && b.left < a.right && a.top < b.bottom && b.top < a.bottom;
}

function mangaTextBoxInset(box: MangaTextBox, dx: number, dy: number): MangaTextBox {
  // 上游 Rect.inset(dx, dy)：left += dx, top += dy, right -= dx, bottom -= dy；传负数即外扩
  return new MangaTextBox(box.left + dx, box.top + dy, box.right - dx, box.bottom - dy);
}

export function mangaBackgroundGroups(sources: MangaTextBox[], bounds: MangaTextBox[]): number[][] {
  if (sources.length !== bounds.length) {
    throw new Error('sources and bounds must have the same size');
  }
  const groups: number[][] = [];
  for (let i = 0; i < sources.length; i++) {
    groups.push([i]);
  }
  let changed = true;
  while (changed) {
    changed = false;
    let merged = false;
    for (let i = 0; i < groups.length && !merged; i++) {
      for (let j = i + 1; j < groups.length; j++) {
        const a = groups[i];
        const b = groups[j];
        // 两个上限：组内总数 ≤8
        if (a.length + b.length > 8) {
          continue;
        }
        // 接触判定：任一源字形在“外扩 2 像素”后与另一组的任一源字形重叠
        let touching = false;
        for (const x of a) {
          const near = mangaTextBoxInset(sources[x], -2, -2);
          for (const y of b) {
            if (mangaTextBoxIntersects(near, sources[y])) {
              touching = true;
              break;
            }
          }
          if (touching) {
            break;
          }
        }
        if (!touching) {
          continue;
        }
        // 第二个上限：并集面积 ≤1024×1024
        const members: number[] = a.concat(b);
        let left = bounds[members[0]].left;
        let top = bounds[members[0]].top;
        let right = bounds[members[0]].right;
        let bottom = bounds[members[0]].bottom;
        for (const index of members) {
          const box = bounds[index];
          left = Math.min(left, box.left);
          top = Math.min(top, box.top);
          right = Math.max(right, box.right);
          bottom = Math.max(bottom, box.bottom);
        }
        const area = (right - left) * (bottom - top);
        if (area > 1024 * 1024) {
          continue;
        }
        // `a += b; a.sort(); groups.removeAt(j)`
        for (const index of b) {
          a.push(index);
        }
        a.sort((x: number, y: number) => x - y);
        groups.splice(j, 1);
        changed = true;
        merged = true;
        break;
      }
    }
  }
  return groups;
}

/**
 * 上游 MangaBackgroundContacts：只平滑接触缝周围的**修复像素**，原始墨迹不参与。
 * 判据：owner 图（每次 add 一个 mask 就分配一个新 owner）+ 缝检测 + BFS 距离 + 12 轮加权混合。
 *
 * 静默数值差异：
 *  1. `similar` 三通道各自 ≤48（含等于）才是相似，改成 `<` 会少一层可混合像素；
 *  2. BFS 只在 `distance[i] < 5` 时继续扩展（起点 0，最远到 5），写成 `<= 5` 会多扩一圈；
 *  3. `weight = (6 - distance[i]) / 6f`：distance=6 时权重为 0（完全保留原像素），用整数除法会得到 0 或 1 的跳变；
 *  4. 邻居求和用的是 `original[i]` 与 `original[j]` 的相似性，但累加的是**当前** `colors[j]`（12 轮迭代生效）；
 *  5. 每轮结束把 `next` 写回 `colors`，`original` 始终是首轮快照；
 *  6. `.toInt()` 是向零截断（Math.trunc），不是四舍五入；
 *  7. 邻居访问顺序固定为 左→右→上→下（影响 BFS 同层到达顺序），别改成 Set 遍历。
 */
export class MangaBackgroundContacts {
  private readonly width: number;
  private readonly height: number;
  private readonly owner: number[];
  private nextOwner: number = 0;

  constructor(width: number, height: number) {
    this.width = width;
    this.height = height;
    this.owner = new Array<number>(width * height).fill(0);
  }

  private similar(a: number, b: number): boolean {
    return Math.abs(((a >>> 16) & 255) - ((b >>> 16) & 255)) <= 48 &&
      Math.abs(((a >>> 8) & 255) - ((b >>> 8) & 255)) <= 48 &&
      Math.abs((a & 255) - (b & 255)) <= 48;
  }

  add(mask: boolean[]): void {
    if (mask.length !== this.owner.length) {
      throw new Error('mask size does not match the contact grid');
    }
    this.nextOwner++;
    for (let i = 0; i < mask.length; i++) {
      if (mask[i]) {
        this.owner[i] = this.nextOwner;
      }
    }
  }

  blend(colors: number[]): void {
    if (colors.length !== this.owner.length) {
      throw new Error('colors size does not match the contact grid');
    }
    const size = this.owner.length;
    const width = this.width;
    const owner = this.owner;
    const distance: number[] = new Array<number>(size).fill(-1);
    const queue: number[] = new Array<number>(size).fill(0);
    let tail = 0;
    const near = (i: number, visit: (j: number) => void): void => {
      const x = i % width;
      if (x > 0) {
        visit(i - 1);
      }
      if (x + 1 < width) {
        visit(i + 1);
      }
      if (i >= width) {
        visit(i - width);
      }
      if (i + width < owner.length) {
        visit(i + width);
      }
    };
    for (let i = 0; i < size; i++) {
      if (owner[i] === 0) {
        continue;
      }
      let seam = false;
      near(i, (j: number) => {
        if (owner[j] !== 0 && owner[i] !== owner[j] && this.similar(colors[i], colors[j])) {
          seam = true;
        }
      });
      if (seam) {
        distance[i] = 0;
        queue[tail] = i;
        tail++;
      }
    }
    if (tail === 0) {
      return;
    }
    let head = 0;
    while (head < tail) {
      const i = queue[head];
      head++;
      if (distance[i] >= 5) {
        continue;
      }
      near(i, (j: number) => {
        if (owner[j] !== 0 && distance[j] < 0) {
          distance[j] = distance[i] + 1;
          queue[tail] = j;
          tail++;
        }
      });
    }
    const original = colors.slice();
    const next = colors.slice();
    for (let round = 0; round < 12; round++) {
      for (let k = 0; k < tail; k++) {
        const i = queue[k];
        let red = 0;
        let green = 0;
        let blue = 0;
        let count = 0;
        near(i, (j: number) => {
          if (owner[j] !== 0 && this.similar(original[i], original[j])) {
            red += (colors[j] >>> 16) & 255;
            green += (colors[j] >>> 8) & 255;
            blue += colors[j] & 255;
            count++;
          }
        });
        if (count > 0) {
          const weight = (6 - distance[i]) / 6;
          const channel = (sum: number, shift: number): number => {
            return Math.trunc((sum / count) * weight + (((original[i] >>> shift) & 255) * (1 - weight)));
          };
          next[i] = ((original[i] & -0x1000000) | (channel(red, 16) << 16) |
            (channel(green, 8) << 8) | channel(blue, 0));
        }
      }
      for (let k = 0; k < tail; k++) {
        colors[queue[k]] = next[queue[k]];
      }
    }
  }
}

