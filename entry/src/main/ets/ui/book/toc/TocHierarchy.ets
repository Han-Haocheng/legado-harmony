import { BookChapter } from '../../../data/entities/BookChapter';

/**
 * 目录层级算法（纯计算，不碰 UI、不读存储）。
 * Kotlin 源: ui/book/toc/TocHierarchy.kt 的 reverseTocHierarchy。
 *
 * 2026-12-13 集成波（feat/toc-sheet-integrate）：全屏目录页（BookTocScreen / BookTocRouteScreen /
 * ROUTE_TOC 路由链）已整链删除，目录弹层统一为 ui/common/TocSheet 共享底栏；本文件只保留底栏
 * 正/倒序切换用的 reverse（消费方：view/ReaderView.ets、ui/book/info/BookInfoRouteScreen.ets）。
 * 折叠口径（上游 filterCollapsedToc）随全屏目录页删除，不进底栏。
 */
export class TocHierarchy {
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
    const stack: number[] = [];
    for (let i: number = 0; i < chapters.length; i++) {
      childrenOf.push([]);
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
}
