import { BookGroup } from '../entities/BookGroup';
import { BookShelfItem } from '../entities/BookShelfItem';

/**
 * 书架排序契约 —— 上游 app/src/main/java/io/legado/app/data/repository/BookshelfRepository.kt（51 行）。
 * 唯一实现：BookshelfRepositoryImpl.ets（docs/facts/reuse-index.json 族 repositoryImplSplit）。
 *
 * 1:1 口径：排序键与分支顺序逐条一致（1 最新章节时间、2 书名、3 自定义 order、4 双时间取大可读性、
 * 5 作者、其它 阅读进度时间）；组覆盖 bookSort ≥ 0、sortOrder==1 为降序。
 * TODO(依赖缺口)：上游 `String.cnCompare`（utils/StringUtils.kt，中文拼音序 Collator）尚未转写；
 *   实现侧用 `Intl.Collator('zh-Hans-CN')` 本地近似（语义：中文按拼音、同音按码位），
 *   补 cnCompare 后改一处即可（C 类偏差已登记）。
 */
export interface BookshelfRepository {
  /** 上游 fun sortBooks(list, group: BookGroup?, sort: Int, sortOrder: Int): List<BookShelfItem> */
  sortBooks(list: BookShelfItem[], group: BookGroup | null, sort: number, sortOrder: number): BookShelfItem[];
}
