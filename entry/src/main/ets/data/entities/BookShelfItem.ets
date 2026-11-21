/**
 * 书架投影行（上游 ui/main/bookshelf/BookShelfItem.kt）。
 *
 * 这不是一张表：上游把书架列表需要展示的 23 列从 books 里 SELECT 出来投影成它
 * （BookDao 的 flowBookShelf* 系列）。本端照抄字段，只做数据载体，不搬上游的展示派生
 * （getDisplayCover / isLocal / isNotShelf / groupId 换算等属于 UI 侧，落地书架页时再加）。
 *
 * 字段名与本端 books 表的列名不同：本端 books 是 1.0 历史表（snake_case，
 * group → group_id、order → order_num），所以读结果集时按 data/LegacyColumnMap.ets 的
 * 上游列 → 本端列映射取列；字段名保持上游 camelCase，方便和 DAO 签名逐项对照。
 *
 * 注意 `ifnull(customIntro, ifnull(listIntro, intro)) as intro` 这类表达式在 SQL 里已经别名成
 * camelCase，别名列名与字段名一致，不受上面的改写影响。
 */
export class BookShelfItem {
  bookUrl: string = '';
  name: string = '';
  author: string = '';
  origin: string = '';
  originName: string = '';
  coverUrl: string | null = null;
  customCoverUrl: string | null = null;
  durChapterTitle: string | null = null;
  durChapterTime: number = 0;
  durChapterPos: number = 0;
  latestChapterTitle: string | null = null;
  latestChapterTime: number = 0;
  lastCheckCount: number = 0;
  totalChapterNum: number = 0;
  durChapterIndex: number = 0;
  type: number = 0;
  /** 上游 books.group（1.0 历史表列名为 group_id） */
  group: number = 0;
  /** 上游 books.order（1.0 历史表列名为 order_num，且 order 本身是 SQL 关键字） */
  order: number = 0;
  canUpdate: boolean = true;
  intro: string | null = null;
  kind: string | null = null;
  customTag: string | null = null;
  wordCount: string | null = null;
}
