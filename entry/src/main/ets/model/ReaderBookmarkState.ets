/**
 * 上游 model/ReaderBookmarkState.kt（60 行）的 ArkTS 1:1 转写。
 *
 * 对齐口径（model 层 1:1）：object → 静态类；Snapshot 字段 / 分组口径 / 键失配判定 / 区间判定逐行对齐。
 * 形态差异：`@Volatile private var snapshot` 在 ArkTS 单线程模型下为普通静态字段；`groupBy` 用显式 Map 循环
 * 保持按书签出现顺序的 chapterPos 列表（与 Kotlin groupBy 的 LinkedHashMap 语义一致）。
 */
import { Bookmark } from '../data/entities/Bookmark';

/** 上游 private data class Snapshot */
class ReaderBookmarkSnapshot {
  readonly bookName: string;
  readonly bookAuthor: string;
  readonly positionsByChapter: Map<number, number[]>;

  constructor(bookName: string, bookAuthor: string, positionsByChapter: Map<number, number[]>) {
    this.bookName = bookName;
    this.bookAuthor = bookAuthor;
    this.positionsByChapter = positionsByChapter;
  }
}

/** 上游 object ReaderBookmarkState */
export class ReaderBookmarkState {
  private static snapshot: ReaderBookmarkSnapshot | null = null;

  /**
   * 上游 `hasBookmarkInRange(bookName, bookAuthor, chapterIndex, startPos, endPos)`：
   * 书键不一致视为无书签；命中判据 `position >= startPos && position < endPos`。
   */
  static hasBookmarkInRange(bookName: string, bookAuthor: string, chapterIndex: number,
    startPos: number, endPos: number): boolean {
    const snap: ReaderBookmarkSnapshot | null = ReaderBookmarkState.snapshot;
    if (snap === null) {
      return false;
    }
    if (snap.bookName !== bookName || snap.bookAuthor !== bookAuthor) {
      return false;
    }
    const positions: number[] | undefined = snap.positionsByChapter.get(chapterIndex);
    if (positions === undefined) {
      return false;
    }
    for (const position of positions) {
      if (position >= startPos && position < endPos) {
        return true;
      }
    }
    return false;
  }

  /** 上游 `update(bookName, bookAuthor, bookmarks)`：整体替换快照（chapterIndex → chapterPos 列表）。 */
  static update(bookName: string, bookAuthor: string, bookmarks: Bookmark[]): void {
    const positionsByChapter: Map<number, number[]> = new Map<number, number[]>();
    for (const bookmark of bookmarks) {
      const positions: number[] | undefined = positionsByChapter.get(bookmark.chapterIndex);
      if (positions === undefined) {
        positionsByChapter.set(bookmark.chapterIndex, [bookmark.chapterPos]);
      } else {
        positions.push(bookmark.chapterPos);
      }
    }
    ReaderBookmarkState.snapshot = new ReaderBookmarkSnapshot(bookName, bookAuthor, positionsByChapter);
  }

  /** 上游 `clear()` */
  static clear(): void {
    ReaderBookmarkState.snapshot = null;
  }
}
