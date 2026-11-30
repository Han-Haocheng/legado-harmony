import { BookGroup } from '../entities/BookGroup';
import { BookShelfItem } from '../entities/BookShelfItem';

/**
 * 书架排序（纯计算）。上游：`app/src/main/java/io/legado/app/data/repository/BookshelfRepository.kt`（51 行）。
 *
 * 1:1 口径：排序键与分支顺序逐条一致（1 最新章节时间、2 书名、3 自定义 order、4 双时间取大可读性、
 * 5 作者、其它 阅读进度时间）；组覆盖 bookSort ≥ 0、sortOrder==1 为降序。
 *
 * TODO(依赖缺口)：上游 `String.cnCompare`（utils/StringUtils.kt，中文拼音序 Collator）尚未转写；
 *   这里用 `Intl.Collator('zh-Hans-CN')` 本地近似（语义：中文按拼音、同音按码位），
 *   补 cnCompare 后改一处即可。
 */
export class BookshelfRepository {
  private static readonly COLLATOR: Intl.Collator | null = new Intl.Collator('zh-Hans-CN');

  /** 上游 fun sortBooks(list, group: BookGroup?, sort: Int, sortOrder: Int): List<BookShelfItem> */
  sortBooks(list: BookShelfItem[], group: BookGroup | null, sort: number, sortOrder: number): BookShelfItem[] {
    const bookSort: number = group !== null && group.bookSort >= 0 ? group.bookSort : sort;
    const isDescending: boolean = sortOrder === 1;
    const copy: BookShelfItem[] = list.slice();
    const byNumber = (a: number, b: number): number => a - b;
    const byName = (a: BookShelfItem, b: BookShelfItem): number =>
      BookshelfRepository.cnCompare(isDescending ? b.name : a.name, isDescending ? a.name : b.name);
    const byAuthor = (a: BookShelfItem, b: BookShelfItem): number =>
      BookshelfRepository.cnCompare(isDescending ? b.author : a.author, isDescending ? a.author : b.author);
    if (bookSort === 1) {
      copy.sort((a: BookShelfItem, b: BookShelfItem) =>
        isDescending ? byNumber(b.latestChapterTime, a.latestChapterTime) : byNumber(a.latestChapterTime, b.latestChapterTime));
    } else if (bookSort === 2) {
      copy.sort(byName);
    } else if (bookSort === 3) {
      copy.sort((a: BookShelfItem, b: BookShelfItem) =>
        isDescending ? byNumber(b.order, a.order) : byNumber(a.order, b.order));
    } else if (bookSort === 4) {
      copy.sort((a: BookShelfItem, b: BookShelfItem) => {
        const left: number = Math.max(a.latestChapterTime, a.durChapterTime);
        const right: number = Math.max(b.latestChapterTime, b.durChapterTime);
        return isDescending ? byNumber(right, left) : byNumber(left, right);
      });
    } else if (bookSort === 5) {
      copy.sort(byAuthor);
    } else {
      copy.sort((a: BookShelfItem, b: BookShelfItem) =>
        isDescending ? byNumber(b.durChapterTime, a.durChapterTime) : byNumber(a.durChapterTime, b.durChapterTime));
    }
    return copy;
  }

  /** 中文比较（上游 utils cnCompare；见文件头 TODO） */
  private static cnCompare(left: string, right: string): number {
    const collator: Intl.Collator | null = BookshelfRepository.COLLATOR;
    if (collator !== null) return collator.compare(left, right);
    return left < right ? -1 : (left > right ? 1 : 0);
  }
}
