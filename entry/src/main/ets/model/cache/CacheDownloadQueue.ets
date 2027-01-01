/**
 * 上游 model/cache/CacheDownloadQueue.kt（348 行）的 ArkTS 1:1 转写。
 *
 * 对齐口径：类名 / 公开方法名 / 行为逐行对齐；内部实现差异：
 *   - 上游私有嵌套类 IntRangeSet / RangeCursor → 本文件模块级私有类（IntSpan 承载 IntRange 的 inclusive 区间）；
 *   - Kotlin ArrayDeque<RangeCursor> → RangeCursor[]；linkedSetOf<Int> → Set<number>（两者都保持插入序）；
 *   - 上游 `synchronized(explicitIndices) { ... }` → ArkTS 单线程事件循环，去掉锁（不改变单线程可见行为）；
 *   - 上游重载 enqueue(request) / enqueue(selection)：ArkTS 不支持同名重载，按仓库惯例按参数形态分名，
 *     enqueue(request) 保留原名，selection 形态改名 enqueueSelection(selection)；调用语义与上游逐一对应。
 */
import {
  CacheDownloadCandidate,
  CacheDownloadQueueSnapshot,
  CacheDownloadRequest,
  CacheDownloadSource,
  ChapterSelection,
  ChapterSelectionIndices,
  ChapterSelectionRange,
  ChapterSelectionSingle,
} from './CacheDownloadModels';

/** 上游 kotlin.ranges.IntRange（inclusive 两端）的投影，仅本文件内部使用。 */
class IntSpan {
  readonly first: number;
  readonly last: number;

  constructor(first: number, last: number) {
    this.first = first;
    this.last = last;
  }

  contains(value: number): boolean {
    return value >= this.first && value <= this.last;
  }
}

/** 上游私有类 CacheDownloadQueue.IntRangeSet */
class IntRangeSet {
  private readonly ranges: IntSpan[] = [];

  contains(value: number): boolean {
    for (const range of this.ranges) {
      if (range.contains(value)) {
        return true;
      }
    }
    return false;
  }

  add(value: number): void {
    this.addRange(value, value);
  }

  addRange(start: number, end: number): void {
    if (end < start) {
      return;
    }
    let newStart: number = start;
    let newEnd: number = end;
    let index: number = 0;
    while (index < this.ranges.length) {
      const range: IntSpan = this.ranges[index];
      if (newEnd + 1 < range.first) {
        break;
      }
      if (newStart > range.last + 1) {
        index++;
        continue;
      }
      newStart = Math.min(newStart, range.first);
      newEnd = Math.max(newEnd, range.last);
      this.ranges.splice(index, 1);
    }
    this.ranges.splice(index, 0, new IntSpan(newStart, newEnd));
  }

  remove(value: number): void {
    let index: number = -1;
    for (let i = 0; i < this.ranges.length; i++) {
      if (this.ranges[i].contains(value)) {
        index = i;
        break;
      }
    }
    if (index < 0) {
      return;
    }
    const range: IntSpan = this.ranges[index];
    this.ranges.splice(index, 1);
    if (range.first < value) {
      this.ranges.splice(index, 0, new IntSpan(range.first, value - 1));
    }
    if (value < range.last) {
      this.ranges.splice(index + (range.first < value ? 1 : 0), 0, new IntSpan(value + 1, range.last));
    }
  }

  removeRange(start: number, end: number): void {
    if (end < start) {
      return;
    }
    let index: number = 0;
    while (index < this.ranges.length) {
      const range: IntSpan = this.ranges[index];
      if (range.last < start) {
        index++;
        continue;
      }
      if (range.first > end) {
        break;
      }
      this.ranges.splice(index, 1);
      if (range.first < start) {
        this.ranges.splice(index, 0, new IntSpan(range.first, start - 1));
        index++;
      }
      if (end < range.last) {
        this.ranges.splice(index, 0, new IntSpan(end + 1, range.last));
        break;
      }
    }
  }

  clear(): void {
    this.ranges.length = 0;
  }

  countInRange(start: number, end: number, excluding: IntRangeSet | null = null): number {
    if (end < start) {
      return 0;
    }
    let count: number = 0;
    for (const range of this.ranges) {
      const overlapStart: number = Math.max(start, range.first);
      const overlapEnd: number = Math.min(end, range.last);
      if (overlapEnd >= overlapStart) {
        count += overlapEnd - overlapStart + 1;
        if (excluding !== null) {
          count -= excluding.countInRange(overlapStart, overlapEnd);
        }
      }
    }
    return count;
  }
}

/** 上游私有 data class CacheDownloadQueue.RangeCursor（游标 next 可变）。 */
class RangeCursor {
  readonly start: number;
  readonly end: number;
  next: number;

  constructor(start: number, end: number, next: number = start) {
    this.start = start;
    this.end = end;
    this.next = next;
  }

  contains(index: number): boolean {
    return index >= this.next && index <= this.end;
  }

  remainingCount(emittedIndices: IntRangeSet, removedIndices: IntRangeSet): number {
    if (this.next > this.end) {
      return 0;
    }
    const rawCount: number = this.end - this.next + 1;
    const emittedCount: number = emittedIndices.countInRange(this.next, this.end);
    const removedCount: number = removedIndices.countInRange(this.next, this.end, emittedIndices);
    return rawCount - (emittedCount + removedCount);
  }
}

/** 上游 class CacheDownloadQueue */
export class CacheDownloadQueue {
  private readonly explicitIndices: IntRangeSet = new IntRangeSet();
  private readonly ranges: RangeCursor[] = [];
  private readonly indices: Set<number> = new Set<number>();
  private readonly emittedIndices: IntRangeSet = new IntRangeSet();
  private readonly removedIndices: IntRangeSet = new IntRangeSet();

  isExplicitDownload(index: number): boolean {
    // 上游 synchronized(explicitIndices) { explicitIndices.contains(index) }：ArkTS 单线程，无需加锁
    return this.explicitIndices.contains(index);
  }

  /** 上游 fun enqueue(request: CacheDownloadRequest) */
  enqueue(request: CacheDownloadRequest): void {
    if (request.source !== CacheDownloadSource.ReadPreload) {
      const selection: ChapterSelection = request.selection;
      if (selection instanceof ChapterSelectionRange) {
        this.explicitIndices.addRange(selection.start, selection.end);
      } else if (selection instanceof ChapterSelectionIndices) {
        selection.values.forEach((value: number) => {
          this.explicitIndices.add(value);
        });
      } else if (selection instanceof ChapterSelectionSingle) {
        this.explicitIndices.add(selection.index);
      }
    }
    this.enqueueSelection(request.selection);
  }

  /** 上游 fun enqueue(selection: ChapterSelection)（ArkTS 无同名重载，按参数形态分名） */
  enqueueSelection(selection: ChapterSelection): void {
    if (selection instanceof ChapterSelectionRange) {
      this.addRange(selection.start, selection.end);
    } else if (selection instanceof ChapterSelectionIndices) {
      this.addIndices(selection.values);
    } else if (selection instanceof ChapterSelectionSingle) {
      this.addIndex(selection.index);
    }
  }

  next(bookUrl: string, runningIndices: Set<number>): CacheDownloadCandidate | null {
    while (this.indices.size > 0) {
      // 再次请求正在执行的章节必须等完成后复核，不能被调度器吞掉。
      let index: number = -1;
      for (const candidate of this.indices) {
        if (!runningIndices.has(candidate)) {
          index = candidate;
          break;
        }
      }
      if (index < 0) {
        break;
      }
      this.indices.delete(index);
      // indices 为显式排队：即使 range 上有 remove 孔也要出队
      if (this.emittedIndices.contains(index)) {
        continue;
      }
      this.emittedIndices.add(index);
      return new CacheDownloadCandidate(bookUrl, index);
    }

    while (this.ranges.length > 0) {
      const cursor: RangeCursor = this.ranges[0];
      while (cursor.next <= cursor.end) {
        const index: number = cursor.next;
        cursor.next += 1;
        if (this.removedIndices.contains(index) || this.emittedIndices.contains(index)) {
          continue;
        }
        if (runningIndices.has(index)) {
          this.indices.add(index);
          continue;
        }
        this.emittedIndices.add(index);
        return new CacheDownloadCandidate(bookUrl, index);
      }
      this.ranges.shift();
    }
    return null;
  }

  hasLaunchableChapter(runningIndices: Set<number>): boolean {
    for (const index of this.indices) {
      if (!runningIndices.has(index) && !this.emittedIndices.contains(index)) {
        return true;
      }
    }
    for (const interval of this.mergedPendingRanges()) {
      const available: number = this.pendingCountIn(interval, null);
      if (available <= 0) {
        continue;
      }
      if (runningIndices.size === 0) {
        return true;
      }
      // running 里的章节若还落在区间内（再次请求正在下的章），它们只是排队等复核，不算可启动。
      let blocked: number = 0;
      runningIndices.forEach((index: number) => {
        if (interval.contains(index) && !this.emittedIndices.contains(index) && !this.removedIndices.contains(index)) {
          blocked++;
        }
      });
      if (available > blocked) {
        return true;
      }
    }
    return false;
  }

  removeChapter(index: number): boolean {
    const removed: boolean = this.indices.delete(index) || this.isWaiting(index);
    this.removedIndices.add(index);
    return removed;
  }

  clear(): void {
    this.explicitIndices.clear();
    this.ranges.length = 0;
    this.indices.clear();
    this.emittedIndices.clear();
    this.removedIndices.clear();
  }

  snapshot(): CacheDownloadQueueSnapshot {
    return new CacheDownloadQueueSnapshot(this.waitingCount());
  }

  waitingCount(): number {
    const indexSet: Set<number> = new Set<number>();
    this.indices.forEach((index: number) => {
      if (!this.emittedIndices.contains(index)) {
        indexSet.add(index);
      }
    });
    let count: number = indexSet.size;
    for (const interval of this.mergedPendingRanges()) {
      // 区间里已在 indexSet 中的位置由 indexSet.size 计入，这里扣掉避免重复
      count += this.pendingCountIn(interval, indexSet);
    }
    return count;
  }

  /**
   * 各 range 游标剩余区间的并集（相邻区间一并合并）。
   *
   * 计数与可启动判定都按区间算，避免每次按章节数线性扫一遍：一条 3000 章的 Range
   * 每章成功都要重算好几次等待数，逐章扫就是 O(N²)。
   */
  private mergedPendingRanges(): IntSpan[] {
    if (this.ranges.length === 0) {
      return [];
    }
    if (this.ranges.length === 1) {
      const cursor: RangeCursor = this.ranges[0];
      return cursor.next <= cursor.end ? [new IntSpan(cursor.next, cursor.end)] : [];
    }
    const sorted: IntSpan[] = [];
    for (const cursor of this.ranges) {
      if (cursor.next <= cursor.end) {
        sorted.push(new IntSpan(cursor.next, cursor.end));
      }
    }
    if (sorted.length === 0) {
      return [];
    }
    sorted.sort((a: IntSpan, b: IntSpan): number => a.first - b.first);
    const merged: IntSpan[] = [];
    let start: number = sorted[0].first;
    let end: number = sorted[0].last;
    for (let index = 1; index < sorted.length; index++) {
      const range: IntSpan = sorted[index];
      if (range.first <= end + 1) {
        if (range.last > end) {
          end = range.last;
        }
      } else {
        merged.push(new IntSpan(start, end));
        start = range.first;
        end = range.last;
      }
    }
    merged.push(new IntSpan(start, end));
    return merged;
  }

  /** 区间内既未下发、也未被移除的位置数（excludedIndices 非空时一并扣掉）。 */
  private pendingCountIn(interval: IntSpan, excludedIndices: Set<number> | null = null): number {
    let excluded: number = this.emittedIndices.countInRange(interval.first, interval.last);
    excluded += this.removedIndices.countInRange(interval.first, interval.last, this.emittedIndices);
    if (excludedIndices !== null && excludedIndices.size > 0) {
      excludedIndices.forEach((index: number) => {
        if (interval.contains(index) && !this.emittedIndices.contains(index) && !this.removedIndices.contains(index)) {
          excluded++;
        }
      });
    }
    return (interval.last - interval.first + 1) - excluded;
  }

  isWaiting(index: number): boolean {
    if (this.emittedIndices.contains(index)) {
      return false;
    }
    // 显式 indices 优先：即使 range 上打了 remove 孔，仍视为等待
    if (this.indices.has(index)) {
      return true;
    }
    if (this.removedIndices.contains(index)) {
      return false;
    }
    for (const cursor of this.ranges) {
      if (cursor.contains(index)) {
        return true;
      }
    }
    return false;
  }

  /** 当前仍等待下载的章节（indices 在前，其次为 range 剩余），不消费队列。 */
  waitingIndices(): number[] {
    const result: Set<number> = new Set<number>();
    this.indices.forEach((index: number) => {
      if (!this.emittedIndices.contains(index)) {
        result.add(index);
      }
    });
    for (const cursor of this.ranges) {
      let i: number = cursor.next;
      while (i <= cursor.end) {
        if (!this.emittedIndices.contains(i) && !this.removedIndices.contains(i) && !result.has(i)) {
          result.add(i);
        }
        i++;
      }
    }
    return Array.from(result);
  }

  /** 将章节提到队首（indices 优先于 range），供「点某一章优先下载」使用。 */
  prioritize(index: number): void {
    // 从 range 挖孔，避免与 indices 双重计数；显式 indices 不受 removed 影响
    if (this.isInRange(index)) {
      this.removedIndices.add(index);
    }
    this.emittedIndices.remove(index);
    this.indices.delete(index);
    const rest: number[] = Array.from(this.indices);
    this.indices.clear();
    this.indices.add(index);
    rest.forEach((value: number) => {
      this.indices.add(value);
    });
  }

  private isInRange(index: number): boolean {
    for (const cursor of this.ranges) {
      if (cursor.contains(index)) {
        return true;
      }
    }
    return false;
  }

  private addRange(start: number, end: number): void {
    if (end < start) {
      return;
    }
    this.emittedIndices.removeRange(start, end);
    this.removedIndices.removeRange(start, end);
    this.ranges.push(new RangeCursor(start, end));
  }

  private addIndices(values: Set<number>): void {
    values.forEach((value: number) => {
      this.addIndex(value);
    });
  }

  private addIndex(index: number): void {
    this.emittedIndices.remove(index);
    // 若该章仍落在某个 range 游标内，保留 removed 孔以免 waitingCount 双计；
    // 仅当不在 range 内时清除 removed（失败重试等已从 range 消费过的场景）。
    if (!this.isInRange(index)) {
      this.removedIndices.remove(index);
    } else {
      this.removedIndices.add(index);
    }
    this.indices.add(index);
  }
}
