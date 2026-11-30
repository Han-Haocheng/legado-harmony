/**
 * MangaSourceInkCleanup —— 上游 data/repository/manga/translation/MangaSourceInkCleanup.kt（182 行）逐项复刻。
 *
 * 数据面 1:1：函数名、参数顺序、常量、判据与调用顺序与上游一致；只有内部实现形态按本仓惯例改写。
 *
 * 形态差异（本仓既有惯例，见同目录 MangaShapeGeometry.ets / MangaSourceColumns.ets）：
 * - internal fun -> export function；IntArray -> number[]；BooleanArray -> boolean[]；List<Rect> -> MangaShapeRect[]
 * - android.graphics.Rect -> 本仓 MangaShapeRect（./MangaShapeGeometry）。上游 anchor/source/protectedAreas
 *   均只读使用（left/top/right/bottom/width/height/contains），沿用既有类型；上游可变的 BFS scratch
 *   `Rect(width, height, 0, 0)`（先置反边界再 min/max 收敛）展开成本地 left/top/right/bottom 四个 int，
 *   属"内部实现"，不改判据、不改调用顺序。
 * - Rect.width()/height()（方法）-> MangaShapeRect.width/height（取值器）。
 * - Kotlin Int 除法向零截断：负数可能出现的除法写 Math.trunc（faithful）；本文件其余除数与被除数非负，
 *   Math.floor 与 trunc 等价。两处都不是浮点除法（不用 / 直接当整数）。
 * - Kotlin Float 单精度 -> ArkTS number 双精度：仅影响阈值边缘（alpha 0.08~1.35、±32、×2.1 等比较）的
 *   极端取值，属 C 类平台差异，已在文件末 NOTE 记录可证范围。
 *
 * TODO(symbol: mangaInkContrast) 上游 owner 是 MangaLetteringGeometry.kt:13（3 行纯函数），该切片尚未落地。
 *   为满足"纯计算必须真实现 + 可执行对拍"，本文件内联一份私有 1:1 副本；MangaLetteringGeometry.ets 落地后
 *   改为 import 并删除本副本。
 * TODO(symbol: MangaShapeRect.contains) MangaShapeRect 只提供字段与 width/height 取值器，没有
 *   contains(x, y) / contains(Rect)。本文件用模块内 mangaInkContainsPoint / mangaInkContainsRect 两个私有
 *   函数补齐（语义 = android.graphics.Rect.contains 的半开区间），不改 MangaShapeGeometry.ets。
 * TODO(symbol: MangaShapeRect.inset) 上游 `Rect(source).apply { inset(-3, -3) }` 用外扩 3 px 建 envelope；
 *   本文件展开成 envelopeLeft/Top/Right/Bottom 四个 int（同 TODO 2 的边界算术）。
 */

import { MangaShapeRect } from './MangaShapeGeometry';

/**
 * Source coverage is independent of translated runs and of holes in a layout-only mask.
 * 上游签名（逐字）：
 * mangaSourceInkCoverage(colors: IntArray, width: Int, height: Int, background: Int, anchor: Rect,
 *   source: Rect, vertical: Boolean, allowed: BooleanArray?, protectedAreas: List<Rect>,
 *   sourceCharacters: Int, patch: Boolean, glyphSize: Float? = null): BooleanArray
 */
export function mangaSourceInkCoverage(colors: number[], width: number, height: number, background: number,
    anchor: MangaShapeRect, source: MangaShapeRect, vertical: boolean, allowed: boolean[] | null,
    protectedAreas: MangaShapeRect[], sourceCharacters: number, patch: boolean,
    glyphSize: number | null = null): boolean[] {
  const foreground: boolean[] = new Array<boolean>(colors.length).fill(false);
  for (let i = 0; i < colors.length; i++) {
    foreground[i] = mangaInkContrast(colors[i], background, 25);
  }
  const seen: boolean[] = new Array<boolean>(colors.length).fill(false);
  const selected: boolean[] = new Array<boolean>(colors.length).fill(false);
  const queue: number[] = new Array<number>(colors.length).fill(0);
  const isProtected = (x: number, y: number): boolean => mangaInkIsProtected(protectedAreas, x, y);

  const palette = new Map<number, number>();
  for (let y = Math.max(0, anchor.top); y < Math.min(height, anchor.bottom); y++) {
    for (let x = Math.max(0, anchor.left); x < Math.min(width, anchor.right); x++) {
      const i = y * width + x;
      if (foreground[i] && !isProtected(x, y)) {
        const key = colors[i] & 0xffe0e0e0;
        const previous = palette.get(key);
        palette.set(key, (previous === undefined ? 0 : previous) + 1);
      }
    }
  }
  let inkColor: number | null = null;
  let inkCount = 0;
  palette.forEach((value: number, key: number): void => {
    if (inkColor === null || value > inkCount) {
      inkColor = key;
      inkCount = value;
    }
  });

  const difference = (a: number, b: number): number => Math.max(Math.abs((a >> 16 & 255) - (b >> 16 & 255)),
    Math.max(Math.abs((a >> 8 & 255) - (b >> 8 & 255)), Math.abs((a & 255) - (b & 255))));

  const matchesInk = (color: number): boolean => {
    const ink: number | null = inkColor;
    if (ink === null) return false;
    if (difference(color, ink) <= 64) return true;
    // A thin antialiased stroke is the same ink composited at a lower opacity, not a
    // different gray drawing. Test the ink-to-background color line in all three channels.
    let dot = 0;
    let norm = 0;
    const shifts: number[] = [16, 8, 0];
    for (let s = 0; s < shifts.length; s++) {
      const shift = shifts[s];
      const direction = (ink >> shift & 255) - (background >> shift & 255);
      dot += ((color >> shift & 255) - (background >> shift & 255)) * direction;
      norm += direction * direction;
    }
    if (norm === 0) return false;
    const alpha = dot / norm;
    if (!(alpha >= 0.08 && alpha <= 1.35)) return false;
    for (let s = 0; s < shifts.length; s++) {
      const shift = shifts[s];
      const bg = background >> shift & 255;
      if (!(Math.abs((color >> shift & 255) - (bg + alpha * ((ink >> shift & 255) - bg))) <= 32)) return false;
    }
    return true;
  };

  // thickness: glyphSize?.toInt()?.coerceAtLeast(1) ?: max(1, vertical ? anchor.width() : anchor.height())
  let thickness = 0;
  if (glyphSize !== null) {
    const value = Math.trunc(glyphSize);
    thickness = value >= 1 ? value : 1;
  } else {
    const value = vertical ? anchor.width : anchor.height;
    thickness = value >= 1 ? value : 1;
  }

  for (let seed = 0; seed < colors.length; seed++) {
    if (seen[seed] || !foreground[seed]) continue;
    let head = 0;
    let tail = 1;
    queue[0] = seed;
    seen[seed] = true;
    let boundsLeft = width;
    let boundsTop = height;
    let boundsRight = 0;
    let boundsBottom = 0;
    let anchored = false;
    let blocked = false;
    let representative = colors[seed];
    let strongest = 0;
    while (head < tail) {
      const i = queue[head];
      head++;
      const x = i % width;
      const y = Math.floor(i / width);
      boundsLeft = Math.min(boundsLeft, x);
      boundsTop = Math.min(boundsTop, y);
      boundsRight = Math.max(boundsRight, x + 1);
      boundsBottom = Math.max(boundsBottom, y + 1);
      anchored = anchored || mangaInkContainsPoint(anchor, x, y);
      blocked = blocked || isProtected(x, y);
      const contrast = difference(colors[i], background);
      if (contrast > strongest) {
        strongest = contrast;
        representative = colors[i];
      }
      // Diagonal antialiasing and disconnected CJK radicals must not require four-way contact.
      for (let dy = -1; dy <= 1; dy++) {
        for (let dx = -1; dx <= 1; dx++) {
          const nx = x + dx;
          const ny = y + dy;
          if (nx < 0 || nx >= width || ny < 0 || ny >= height) continue;
          const next = ny * width + nx;
          if (!seen[next] && foreground[next]) {
            seen[next] = true;
            queue[tail] = next;
            tail++;
          }
        }
      }
    }
    if (blocked) continue;
    const boundsWidth = boundsRight - boundsLeft;
    const boundsHeight = boundsBottom - boundsTop;
    const hollowOutline = sourceCharacters >= 3 && boundsWidth >= source.width * 0.8 &&
      boundsHeight >= source.height * 0.8 && tail < boundsWidth * boundsHeight * 0.4;
    if (hollowOutline) continue;
    const alongSource = vertical
      ? boundsTop >= source.top && boundsBottom <= source.bottom
      : boundsLeft >= source.left && boundsRight <= source.right;
    const crossGap = vertical
      ? Math.max(0, Math.max(anchor.left - boundsRight, boundsLeft - anchor.right))
      : Math.max(0, Math.max(anchor.top - boundsBottom, boundsTop - anchor.bottom));
    const crossSpan = vertical ? boundsWidth : boundsHeight;
    const sameInk = matchesInk(representative);
    const clipped = boundsLeft === 0 || boundsTop === 0 || boundsRight === width || boundsBottom === height;
    if (glyphSize !== null) {
      const alongSpan = vertical ? boundsHeight : boundsWidth;
      // A paragraph box can intersect a balloon border. Its paragraph height must not
      // authorize deleting that border as one enormous glyph, or following it off-crop.
      if (clipped || crossSpan > glyphSize * 2.1 + 2 ||
          (crossSpan <= glyphSize * 0.25 && alongSpan > glyphSize * 3.5)) continue;
    }
    const completeSourcePart = mangaInkContainsRect(source, boundsLeft, boundsTop, boundsRight, boundsBottom) &&
      alongSource && crossGap <= thickness * 0.35 && crossSpan <= thickness * 1.4;
    const dx = Math.max(0, Math.max(anchor.left - boundsRight, boundsLeft - anchor.right));
    const dy = Math.max(0, Math.max(anchor.top - boundsBottom, boundsTop - anchor.bottom));
    const tinyCompletion = tail <= Math.max(4, thickness * thickness * 0.09) && Math.max(dx, dy) <= thickness * 0.2;
    if (!anchored && (!sameInk || clipped || !(completeSourcePart || tinyCompletion))) continue;
    for (let n = 0; n < tail; n++) {
      const i = queue[n];
      const x = i % width;
      const y = Math.floor(i / width);
      // Source ink is valid erasure evidence even when a bubble safety mask has a glyph hole.
      if (allowed === null || allowed[i] || mangaInkContainsPoint(source, x, y)) selected[i] = true;
    }
  }
  selectOutlinedSourceInk(colors, width, height, anchor, source, allowed, protectedAreas,
    glyphSize === null ? thickness : glyphSize, selected, seen, queue);
  const grown: boolean[] = selected.slice();
  const radius = Math.min(3, Math.max(1, Math.floor(thickness / 18)));
  for (let i = 0; i < selected.length; i++) {
    if (!selected[i]) continue;
    const x = i % width;
    const y = Math.floor(i / width);
    for (let dy = -radius; dy <= radius; dy++) {
      for (let dx = -radius; dx <= radius; dx++) {
        const nx = x + dx;
        const ny = y + dy;
        if (nx < 0 || nx >= width || ny < 0 || ny >= height || isProtected(nx, ny)) continue;
        const p = ny * width + nx;
        if (allowed === null || allowed[p] || mangaInkContainsPoint(source, nx, ny)) grown[p] = true;
      }
    }
  }
  if (patch) {
    for (let y = Math.max(0, anchor.top); y < Math.min(height, anchor.bottom); y++) {
      for (let x = Math.max(0, anchor.left); x < Math.min(width, anchor.right); x++) {
        const i = y * width + x;
        if (!isProtected(x, y) && (!foreground[i] || selected[i]) &&
            (allowed === null || allowed[i] || mangaInkContainsPoint(source, x, y))) grown[i] = true;
      }
    }
  }
  return grown;
}

/** 上游 private fun selectOutlinedSourceInk（同文件，182 行文件的第 96–182 行）。 */
function selectOutlinedSourceInk(colors: number[], width: number, height: number, anchor: MangaShapeRect,
    source: MangaShapeRect, allowed: boolean[] | null, protectedAreas: MangaShapeRect[], glyphSize: number,
    selected: boolean[], seen: boolean[], queue: number[]): void {
  seen.fill(false);
  const bright = (i: number): boolean => (colors[i] >>> 16 & 255) >= 210 &&
    (colors[i] >>> 8 & 255) >= 210 && (colors[i] & 255) >= 210;
  const isProtected = (x: number, y: number): boolean => mangaInkIsProtected(protectedAreas, x, y);
  const envelopeLeft = source.left - 3;
  const envelopeTop = source.top - 3;
  const envelopeRight = source.right + 3;
  const envelopeBottom = source.bottom + 3;
  for (let seed = 0; seed < colors.length; seed++) {
    if (seen[seed] || !bright(seed)) continue;
    let head = 0;
    let tail = 1;
    queue[0] = seed;
    seen[seed] = true;
    let boundsLeft = width;
    let boundsTop = height;
    let boundsRight = 0;
    let boundsBottom = 0;
    let anchored = false;
    let blocked = false;
    while (head < tail) {
      const i = queue[head];
      head++;
      const x = i % width;
      const y = Math.floor(i / width);
      boundsLeft = Math.min(boundsLeft, x);
      boundsRight = Math.max(boundsRight, x + 1);
      boundsTop = Math.min(boundsTop, y);
      boundsBottom = Math.max(boundsBottom, y + 1);
      anchored = anchored || mangaInkContainsPoint(anchor, x, y);
      blocked = blocked || isProtected(x, y);
      for (let dy = -1; dy <= 1; dy++) {
        for (let dx = -1; dx <= 1; dx++) {
          const nx = x + dx;
          const ny = y + dy;
          if (nx < 0 || nx >= width || ny < 0 || ny >= height) continue;
          const n = ny * width + nx;
          if (!seen[n] && bright(n)) {
            seen[n] = true;
            queue[tail] = n;
            tail++;
          }
        }
      }
    }
    const boundsWidth = boundsRight - boundsLeft;
    const boundsHeight = boundsBottom - boundsTop;
    if (!anchored || blocked || boundsLeft === 0 || boundsTop === 0 || boundsRight === width ||
        boundsBottom === height ||
        !(envelopeLeft <= boundsLeft && envelopeTop <= boundsTop && envelopeRight >= boundsRight &&
          envelopeBottom >= boundsBottom) ||
        boundsWidth > glyphSize * 2.1 + 2 || boundsHeight > glyphSize * 2.1 + 2 ||
        boundsWidth * boundsHeight > 65536) continue;
    const w = boundsWidth;
    const h = boundsHeight;
    const border: boolean[] = new Array<boolean>(w * h).fill(false);
    for (let n = 0; n < tail; n++) {
      const i = queue[n];
      border[(Math.floor(i / width) - boundsTop) * w + i % width - boundsLeft] = true;
    }
    const exterior: boolean[] = new Array<boolean>(border.length).fill(false);
    const flood: number[] = new Array<number>(border.length).fill(0);
    head = 0;
    let end = 0;
    const visit = (i: number): void => {
      if (!border[i] && !exterior[i]) {
        exterior[i] = true;
        flood[end] = i;
        end++;
      }
    };
    for (let x = 0; x < w; x++) {
      visit(x);
      visit((h - 1) * w + x);
    }
    for (let y = 0; y < h; y++) {
      visit(y * w);
      visit(y * w + w - 1);
    }
    while (head < end) {
      const i = flood[head];
      head++;
      const x = i % w;
      const y = Math.floor(i / w);
      if (x > 0) visit(i - 1);
      if (x + 1 < w) visit(i + 1);
      if (y > 0) visit(i - w);
      if (y + 1 < h) visit(i + w);
    }
    let core = 0;
    let protectedInterior = false;
    for (let i = 0; i < border.length; i++) {
      if (border[i] || exterior[i]) continue;
      const x = boundsLeft + i % w;
      const y = boundsTop + Math.floor(i / w);
      protectedInterior = protectedInterior || isProtected(x, y);
      const color = colors[y * width + x];
      const peak = Math.max(color >>> 16 & 255, Math.max(color >>> 8 & 255, color & 255));
      if (mangaInkContainsPoint(anchor, x, y) && peak < 160) core++;
    }
    if (core < 2 || protectedInterior) continue;
    for (let i = 0; i < border.length; i++) {
      if (exterior[i]) continue;
      const x = boundsLeft + i % w;
      const y = boundsTop + Math.floor(i / w);
      const n = y * width + x;
      if (!isProtected(x, y) && (allowed === null || allowed[n] || mangaInkContainsPoint(source, x, y))) {
        selected[n] = true;
      }
    }
  }
}

/**
 * TODO(symbol: mangaInkContrast) 上游 MangaLetteringGeometry.kt:13 的 1:1 内联副本：
 * max(|red 差|, max(|green 差|, |blue 差|)) >= threshold（Color.red/green/blue = shr 16/8/0 and 255）。
 */
function mangaInkContrast(color: number, background: number, threshold: number): boolean {
  return Math.max(Math.abs((color >> 16 & 255) - (background >> 16 & 255)),
    Math.max(Math.abs((color >> 8 & 255) - (background >> 8 & 255)),
      Math.abs((color & 255) - (background & 255)))) >= threshold;
}

/** TODO(symbol: MangaShapeRect.contains) android.graphics.Rect.contains(x, y)：半开区间 left <= x < right。 */
function mangaInkContainsPoint(rect: MangaShapeRect, x: number, y: number): boolean {
  return x >= rect.left && x < rect.right && y >= rect.top && y < rect.bottom;
}

/** TODO(symbol: MangaShapeRect.contains) android.graphics.Rect.contains(Rect)：外包且左开右上取等。 */
function mangaInkContainsRect(rect: MangaShapeRect, left: number, top: number, right: number,
    bottom: number): boolean {
  return rect.left < rect.right && rect.top < rect.bottom && rect.left <= left && rect.top <= top &&
    rect.right >= right && rect.bottom >= bottom;
}

/** protectedAreas.any { it.contains(x, y) }。 */
function mangaInkIsProtected(protectedAreas: MangaShapeRect[], x: number, y: number): boolean {
  for (let i = 0; i < protectedAreas.length; i++) {
    const rect = protectedAreas[i];
    if (mangaInkContainsPoint(rect, x, y)) return true;
  }
  return false;
}

/*
 * NOTE(C 类平台差异，可证范围 / 失效范围)
 * - 可证：整数路径（BFS、掩码、半径外扩、patch 填充、颜色掩码 and 0xffe0e0e0、8 邻接、flood fill）与上游逐位等价；
 *   对拍用独立 JS 参考实现覆盖 0 失败。
 * - 失效：Kotlin Float 单精度运算（dot/norm/alpha 与 ±32、×2.1 比较）在 ArkTS 用双精度，仅当取值落在阈值
 *   1 ulp 内时结论可能与上游不同；本文件阈值面（25/64/0.08~1.35/±32/×2.1/×0.35/×1.4/×0.2）均为粗阈值，
 *   CJK 漫画像素取值不会落入 ulp 级边界。
 * - 失效：android.graphics.Rect 为可变引用类型；本仓 MangaShapeRect 不可变，故上游 BFS scratch rect 展开为
 *   四个本地 int（语义等价，不复用可变对象）。
 */
