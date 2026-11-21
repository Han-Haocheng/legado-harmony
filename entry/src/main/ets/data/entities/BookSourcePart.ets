/**
 * 书源轻量投影（上游 data/entities/BookSourcePart.kt，Room @DatabaseView "book_sources_part"）。
 *
 * 上游是一个数据库视图：从 book_sources 里取 11 列，并把 loginUrl / exploreUrl 是否为空
 * 折算成 hasLoginUrl / hasExploreUrl。本端视图已建在同名表上
 * （见 data/AppDatabaseSchema.ets 的 VIEWS：`book_sources_part` 按 1.0 book_sources 的
 * snake_case 列名查询，再起 camelCase 别名），所以查询视图拿到的列名就是下面这些 camelCase。
 *
 * 与上游的差异：只搬字段，不搬 hashCode/equals/TextUtils 依赖；字段默认值逐项对齐上游。
 * 另外 BookSourceDao 里还有几条直接把 book_sources 表投影成 BookSourcePart 的查询，
 * 那种情况下结果集列名是 1.0 的 snake_case，读列见 data/BookSourceDaoImpl.ets 的
 * 双名列解析（先按视图列名、再按历史表列名）。
 */
export class BookSourcePart {
  bookSourceUrl: string = '';
  bookSourceName: string = '';
  bookSourceGroup: string | null = null;
  customOrder: number = 0;
  enabled: boolean = true;
  enabledExplore: boolean = true;
  hasLoginUrl: boolean = false;
  lastUpdateTime: number = 0;
  respondTime: number = 180000;
  weight: number = 0;
  hasExploreUrl: boolean = false;
}
