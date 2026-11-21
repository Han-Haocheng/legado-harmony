/**
 * 双页拼版 —— 上游 ui/book/manga/MangaPageSpread.kt（98 行）的逐函数移植。
 *
 * 保留上游的全部判定：
 *  - 只有「双页开启 或 拆分宽页」才走拼版；否则每项单 spread；
 *  - 宽页（宽高比 > 1）在 splitWidePages 下拆成 左右两半（splitRightToLeft 时先右后左）；
 *  - 封面单页（coverSingle 且 pageIndex == 0）、切割换章（shiftPairing 且上一张属于别的章）保持单页；
 *  - 同章的两张相邻非宽页才配对。
 * 与上游一致不处理「两张页属于不同章」的配对。
 */
import { MangaPageItem } from './MangaReaderContract';

export class MangaPageSlice {
  static readonly FULL: string = 'FULL';
  static readonly LEFT: string = 'LEFT';
  static readonly RIGHT: string = 'RIGHT';
}

export class MangaPageSlot {
  itemIndex: number;
  slice: string;

  constructor(itemIndex: number, slice: string) {
    this.itemIndex = itemIndex;
    this.slice = slice;
  }
}

export class MangaPageSpread {
  key: string;
  slots: MangaPageSlot[];

  constructor(key: string, slots: MangaPageSlot[]) {
    this.key = key;
    this.slots = slots;
  }

  itemIndices(): number[] {
    const out: number[] = [];
    for (let i = 0; i < this.slots.length; i++) {
      out.push(this.slots[i].itemIndex);
    }
    return out;
  }

  contains(itemIndex: number): boolean {
    return this.itemIndices().indexOf(itemIndex) >= 0;
  }
}

/** 上游 mangaSpreadReconcileTarget：尺寸重排后优先按 spread key 定位，失效再按原页定位 */
export function mangaSpreadReconcileTarget(spreads: MangaPageSpread[], itemIndex: number,
  previousKey: string | null): number {
  if (previousKey !== null) {
    for (let i = 0; i < spreads.length; i++) {
      if (spreads[i].key === previousKey) {
        return i;
      }
    }
  }
  for (let i = 0; i < spreads.length; i++) {
    if (spreads[i].contains(itemIndex)) {
      return i;
    }
  }
  return -1;
}

/** 上一张 Page 项是否属于别的章（切割换章的单页起点判定） */
function previousPageIsDifferentChapter(items: MangaPageItem[], index: number): boolean {
  const current: MangaPageItem | undefined = items[index];
  if (current === undefined) {
    return false;
  }
  for (let i = index - 1; i >= 0; i--) {
    return items[i].chapterIndex !== current.chapterIndex;
  }
  return false;
}

function singleSpread(items: MangaPageItem[], index: number): MangaPageSpread {
  return new MangaPageSpread('spread:' + items[index].key, [new MangaPageSlot(index, MangaPageSlice.FULL)]);
}

/**
 * 上游 buildMangaSpreads(items, doublePage, aspectRatios, coverSingle, shiftPairing, splitWidePages, splitRightToLeft)
 * aspectRatios: key -> 宽高比（>1 表示宽页）；没有比例数据时按非宽页处理（与上游 aspectRatios[key]?.let 一致）。
 */
export function buildMangaSpreads(items: MangaPageItem[], doublePage: boolean,
  aspectRatios: Map<string, number>, coverSingle: boolean, shiftPairing: boolean,
  splitWidePages: boolean, splitRightToLeft: boolean): MangaPageSpread[] {
  const result: MangaPageSpread[] = [];
  if (!doublePage && !splitWidePages) {
    for (let i = 0; i < items.length; i++) {
      result.push(singleSpread(items, i));
    }
    return result;
  }
  let index: number = 0;
  while (index < items.length) {
    const first: MangaPageItem = items[index];
    const second: MangaPageItem | undefined = index + 1 < items.length ? items[index + 1] : undefined;
    const firstRatio: number | undefined = aspectRatios.get(first.key);
    const firstIsWide: boolean = firstRatio !== undefined && firstRatio > 1;
    let secondIsWide: boolean = false;
    if (second !== undefined) {
      const secondRatio: number | undefined = aspectRatios.get(second.key);
      secondIsWide = secondRatio !== undefined && secondRatio > 1;
    }
    if (firstIsWide && splitWidePages) {
      const firstSlice: string = splitRightToLeft ? MangaPageSlice.RIGHT : MangaPageSlice.LEFT;
      const secondSlice: string = splitRightToLeft ? MangaPageSlice.LEFT : MangaPageSlice.RIGHT;
      result.push(new MangaPageSpread('spread:' + first.key + ':' + firstSlice,
        [new MangaPageSlot(index, firstSlice)]));
      result.push(new MangaPageSpread('spread:' + first.key + ':' + secondSlice,
        [new MangaPageSlot(index, secondSlice)]));
      index++;
      continue;
    }
    const firstMustStaySingle: boolean =
      (coverSingle && first.pageIndex === 0) ||
      (shiftPairing && previousPageIsDifferentChapter(items, index));
    if (second !== undefined && !firstMustStaySingle && !firstIsWide && !secondIsWide &&
      second.chapterIndex === first.chapterIndex) {
      result.push(new MangaPageSpread('spread:' + first.key + '|' + second.key,
        [new MangaPageSlot(index, MangaPageSlice.FULL),
          new MangaPageSlot(index + 1, MangaPageSlice.FULL)]));
      index += 2;
    } else {
      result.push(singleSpread(items, index));
      index++;
    }
  }
  return result;
}

/**
 * 双页是否启用（上游 MangaReaderScreen.kt isDoublePageActive）：横屏模式要求视口宽 > 高。
 * 视口用 vp 值（px/density 的差异不影响宽高比较）。
 */
export function isDoublePageActive(mode: number, viewportWidth: number, viewportHeight: number): boolean {
  if (mode === 2) {
    return true;
  }
  if (mode === 1) {
    return viewportWidth > viewportHeight;
  }
  return false;
}

/**
 * 缩放起始横向偏移（上游 MangaReaderScreen.kt zoomStartOffset 的意图版）：
 * AUTOMATIC 时按翻页方向决定（右到左→右对齐，左到右→左对齐，上到下→居中），
 * 再夹到 [0, 内容宽度-视口宽度]。
 *
 * 差异：上游按 zoomStartPosition 与 actual scale 计算像素偏移并考虑双页 spread 的左右半页；
 * 本端只做单页，公式取同样的目标位置语义，见 PORTING.md「渲染差异」。
 */
export function zoomStartOffset(position: number, scale: number, viewportWidth: number,
  contentWidth: number, reverse: boolean): number {
  const scaled: number = contentWidth * scale;
  const max: number = Math.max(0, scaled - viewportWidth);
  let target: number = 0;
  if (position === 0) {
    target = reverse ? max : 0;
  } else if (position === 1) {
    target = 0;
  } else if (position === 2) {
    target = max;
  } else {
    target = max / 2;
  }
  return Math.min(max, Math.max(0, target));
}

/** 平移夹取：内容比视口小则居中为 0，否则限制在 [视口-内容, 0]（上游 clampZoomPan 语义） */
export function clampZoomPan(offset: number, viewportSize: number, contentSize: number): number {
  if (contentSize <= viewportSize) {
    return 0;
  }
  return Math.min(0, Math.max(viewportSize - contentSize, offset));
}
