import { BookChapter } from '../../../data/entities/BookChapter';

/**
 * 目录页的数据模型与层级算法。
 * Kotlin 源: ui/book/toc/TocHierarchy.kt（86 行，两个 internal 函数逐行对照）
 *            + TocViewModel.kt 的 TocDomainItem / DownloadState
 *            + TocScreen.kt 的折叠/缩进口径（与既有 view/ReaderView.ets 的目录面板保持一致）
 *
 * 只放纯计算，不碰 UI、不读存储：界面（BookTocScreen）负责取数、持有状态并调用这里。
 */

/** Kotlin 源: ui/book/toc/DownloadState.kt */
export class DownloadState {
  static readonly NONE: number = 0;
  static readonly DOWNLOADING: number = 1;
  static readonly SUCCESS: number = 2;
  static readonly ERROR: number = 3;
  static readonly LOCAL: number = 4;
}

/** 目录里的一行（上游 TocItemUi 的展示子集 + 折叠所需的归属信息） */
export class TocItem {
  chapter: BookChapter;
  /** 该行在完整章节数组里的下标（= 章节 index，折叠后可见行下标与它不再一致，跳转必须用它） */
  position: number;
  /** 缩进层级：tocLevel 归一到 0..6（与 ReaderView 的 tocLevelOf 同口径） */
  level: number;
  /** 卷行是否处于折叠状态；非卷恒 false */
  collapsed: boolean;
  /** 展示标题（已过 `getDisplayTitle`：去换行 + 简繁 + 替换规则） */
  displayTitle: string;
  /** 上游 DownloadState；缓存服务未移植前只有 LOCAL / NONE 两种真实值 */
  downloadState: number;
  /** 是否当前阅读章（上游 TocItemUi.isDur） */
  isDur: boolean;

  constructor(chapter: BookChapter, position: number, level: number, collapsed: boolean,
    displayTitle: string, downloadState: number, isDur: boolean) {
    this.chapter = chapter;
    this.position = position;
    this.level = level;
    this.collapsed = collapsed;
    this.displayTitle = displayTitle;
    this.downloadState = downloadState;
    this.isDur = isDur;
  }
}

/**
 * 目录层级算法。
 *
 * 折叠口径与上游 filterCollapsedToc 完全一致，分两种场景：
 *   1. 扁平 TXT 分卷（全目录 tocLevel 均为 0）：靠 isVolume 界定卷边界，
 *      折叠某卷后隐藏「该卷到下一卷之间」的所有非卷章节；
 *   2. 多层级目录（存在 tocLevel > 0）：用栈记被折叠卷的层级，栈非空时跳过更深层的子项。
 *
 * 反转口径与上游 reverseTocHierarchy 一致：按 tocLevel 重建树，**每个层级内**反转兄弟顺序，
 * 父节点仍在子节点之前（不是简单地把整个数组倒过来）。
 */
export class TocHierarchy {
  /** 缩进层级：tocLevel 归一到 0..6，避免脏数据把标题挤出屏幕 */
  static levelOf(chapter: BookChapter): number {
    if (chapter.tocLevel <= 0) {
      return 0;
    }
    return Math.min(chapter.tocLevel, 6);
  }

  /** 整本目录里是否存在层级（决定走扁平分卷口径还是多层级口径） */
  static hasLevels(chapters: BookChapter[]): boolean {
    for (let i: number = 0; i < chapters.length; i++) {
      if (chapters[i].tocLevel > 0) {
        return true;
      }
    }
    return false;
  }

  /**
   * 折叠过滤：返回「可见的章节下标序列」。
   * 上游返回的是过滤后的 List，这里只回下标，让界面层复用它已有的章节数组（省一次拷贝）。
   */
  static visiblePositions(chapters: BookChapter[], collapsedVolumes: number[]): number[] {
    const visible: number[] = [];
    if (!TocHierarchy.hasLevels(chapters)) {
      let collapsed: boolean = false;
      for (let i: number = 0; i < chapters.length; i++) {
        const chapter: BookChapter = chapters[i];
        if (chapter.isVolume) {
          visible.push(i);
          collapsed = TocHierarchy.contains(collapsedVolumes, chapter.index);
          continue;
        }
        if (!collapsed) {
          visible.push(i);
        }
      }
      return visible;
    }
    const collapsedLevels: number[] = [];
    for (let i: number = 0; i < chapters.length; i++) {
      const chapter: BookChapter = chapters[i];
      const level: number = TocHierarchy.levelOf(chapter);
      while (collapsedLevels.length > 0 && collapsedLevels[collapsedLevels.length - 1] >= level) {
        collapsedLevels.pop();
      }
      if (collapsedLevels.length === 0) {
        visible.push(i);
      }
      if (chapter.isVolume && TocHierarchy.contains(collapsedVolumes, chapter.index)) {
        collapsedLevels.push(level);
      }
    }
    return visible;
  }

  private static contains(values: number[], value: number): boolean {
    return values.indexOf(value) >= 0;
  }

  /** 上游 expandAllVolumes：清空折叠集合 */
  static expandAll(): number[] {
    return [];
  }

  /** 上游 collapseAllVolumes：把所有卷的 index 放进折叠集合 */
  static collapseAll(chapters: BookChapter[]): number[] {
    const volumes: number[] = [];
    for (const chapter of chapters) {
      if (chapter.isVolume) {
        volumes.push(chapter.index);
      }
    }
    return volumes;
  }

  /**
   * 上游 reverseTocHierarchy：按 tocLevel 重建树，每个层级内反转兄弟顺序，父在子前。
   * 只反转结构、不改章节自身字段。
   */
  static reverse(chapters: BookChapter[]): BookChapter[] {
    if (chapters.length < 2) {
      return chapters.slice();
    }
    const childrenOf: number[][] = [];
    const roots: number[] = [];
    const parentOf: number[] = [];
    const stack: number[] = [];
    for (let i: number = 0; i < chapters.length; i++) {
      childrenOf.push([]);
      parentOf.push(-1);
    }
    for (let i: number = 0; i < chapters.length; i++) {
      const level: number = chapters[i].tocLevel;
      while (stack.length > level) {
        stack.pop();
      }
      if (stack.length === 0) {
        roots.push(i);
      } else {
        const parent: number = stack[stack.length - 1];
        childrenOf[parent].push(i);
        parentOf[i] = parent;
      }
      stack.push(i);
    }
    const result: BookChapter[] = [];
    TocHierarchy.appendReversed(childrenOf, roots, chapters, result);
    return result;
  }

  private static appendReversed(childrenOf: number[][], nodes: number[], chapters: BookChapter[],
    result: BookChapter[]): void {
    for (let i: number = nodes.length - 1; i >= 0; i--) {
      const node: number = nodes[i];
      result.push(chapters[node]);
      TocHierarchy.appendReversed(childrenOf, childrenOf[node], chapters, result);
    }
  }

  /**
   * 把任意落点收敛到可读章节（上游阅读页同口径）：
   * 本身可读返回自身；是卷则先向后找卷内第一章，再向前兜底；整本没有可读章节返回 -1。
   */
  static normalizeReadableIndex(chapters: BookChapter[], position: number): number {
    if (position < 0 || position >= chapters.length) {
      return -1;
    }
    if (!chapters[position].isVolume) {
      return position;
    }
    const forward: number = TocHierarchy.findReadable(chapters, position, 1);
    return forward >= 0 ? forward : TocHierarchy.findReadable(chapters, position, -1);
  }

  private static findReadable(chapters: BookChapter[], from: number, delta: number): number {
    let target: number = from + delta;
    while (target >= 0 && target < chapters.length) {
      if (!chapters[target].isVolume) {
        return target;
      }
      target += delta;
    }
    return -1;
  }

  /** 可读章节数量（不含卷），上游目录标题里的「共 N 章」用它 */
  static readableCount(chapters: BookChapter[]): number {
    let count: number = 0;
    for (const chapter of chapters) {
      if (!chapter.isVolume) {
        count++;
      }
    }
    return count;
  }
}

/**
 * 全仓唯一目录行懒加载数据源（避免上千章一次性建组件）。
 *
 * 泛型承接各屏自己的行模型：BookTocScreen 用 TocItem（含 displayTitle/downloadState/isDur），
 * ReaderView 用自己的 TocItem（chapter/position/level/collapsed）；两份实现已合并到本类。
 */
export class TocDataSource<T> implements IDataSource {
  private data: T[] = [];
  private listeners: DataChangeListener[] = [];

  setData(data: T[]): void {
    this.data = data;
    for (let i: number = 0; i < this.listeners.length; i++) {
      this.listeners[i].onDataReloaded();
    }
  }

  totalCount(): number {
    return this.data.length;
  }

  getData(index: number): T {
    return this.data[index];
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (this.listeners.indexOf(listener) < 0) {
      this.listeners.push(listener);
    }
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const pos: number = this.listeners.indexOf(listener);
    if (pos >= 0) {
      this.listeners.splice(pos, 1);
    }
  }
}
