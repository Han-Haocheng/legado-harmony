import { BookChapter } from '../../../data/entities/BookChapter';

/**
 * 目录层级算法（纯计算，不碰 UI、不读存储）。
 * Kotlin 源: ui/book/toc/TocHierarchy.kt（filterCollapsedToc / reverseTocHierarchy）。
 *
 * 折叠（filterCollapsedToc）与反转（reverseTocHierarchy）在本端对应：
 *   - filterCollapsed —— 底栏卷行折叠（ui/common/TocSheet 卷行可点折叠头，上游 TocScreen.kt:771-793
 *     CollapsibleHeader 的折叠态）；消费方：ui/common/TocSheet.ets。
 *   - reverse —— 正/倒序切换（消费方：view/ReaderView.ets、ui/book/info/BookInfoRouteScreen.ets）。
 *
 * 2026-12-13 集成波曾删掉折叠（全屏目录页整链删除时一并删除）；2026-12-15 #325 按上游
 * CollapsibleHeader 口径补回：卷行折叠是目录页功能点，底栏共享版同样承载。
 */
export class TocHierarchy {
  /** 上游 tocLevel 有效范围 clamp（TocHierarchy.kt:38 用 lastOrNull 栈比较，缩进侧 clamp 见 TocScreen.kt:825） */
  static readonly MAX_LEVEL: number = 6;

  /**
   * 上游 filterCollapsedToc：过滤折叠后的目录列表，保留被折叠卷的标题、隐藏其子项。
   * 两种场景与上游逐行一致：
   *   ① 扁平 TXT 分卷（无 tocLevel > 0）：靠 isVolume 界定卷边界，折叠某卷后隐藏该卷到下一卷之间的章节；
   *   ② 多层级目录（存在 tocLevel > 0）：用栈记录被折叠的祖先层级，栈非空时跳过更深层子项。
   * collapsedIds 是 chapter.index 的集合（上游 Set<Int> 同口径）。
   */
  static filterCollapsed(chapters: BookChapter[], collapsedIds: number[]): BookChapter[] {
    const out: BookChapter[] = [];
    let layered: boolean = false;
    for (let i: number = 0; i < chapters.length; i++) {
      if (chapters[i].tocLevel > 0) {
        layered = true;
        break;
      }
    }
    if (!layered) {
      let collapsed: boolean = false;
      for (let i: number = 0; i < chapters.length; i++) {
        const c: BookChapter = chapters[i];
        if (c.isVolume) {
          out.push(c);
          collapsed = collapsedIds.indexOf(c.index) >= 0;
        } else if (!collapsed) {
          out.push(c);
        }
      }
      return out;
    }
    const collapsedAncestorLevels: number[] = [];
    for (let i: number = 0; i < chapters.length; i++) {
      const c: BookChapter = chapters[i];
      const level: number = c.tocLevel;
      while (collapsedAncestorLevels.length > 0 && collapsedAncestorLevels[collapsedAncestorLevels.length - 1] >= level) {
        collapsedAncestorLevels.pop();
      }
      if (collapsedAncestorLevels.length === 0) {
        out.push(c);
      }
      if (c.isVolume && collapsedIds.indexOf(c.index) >= 0) {
        collapsedAncestorLevels.push(level);
      }
    }
    return out;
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
