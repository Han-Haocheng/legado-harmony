import { relationalStore } from '@kit.ArkData';
import {
  BookInfoRule,
  BookSource,
  ContentRule,
  ExploreRule,
  ReviewRule,
  SearchRule,
  TocRule
} from '../model/BookSource';
import { BookSourceRepository } from './BookSourceRepository';
import { Logger } from '../common/Logger';

/**
 * book_sources 表。列与 model/BookSource.ets 的 33 个持久化字段逐项对应（camelCase → snake_case），
 * 主键 book_source_url 等价上游 @PrimaryKey(bookSourceUrl)。
 *
 * 六个规则列（rule_explore / rule_search / rule_book_info / rule_toc / rule_content / rule_review）
 * 存的是规则子实体的 JSON 字符串，对应上游 Room TypeConverters（GSON）的落库形态；读写都走
 * model/BookSource.ets 的 *Rule.parse / *Rule.toJson，null 表示该源没有这类规则。
 * 可空列（book_source_group / js_lib / header / ...）用 SQL NULL 表示「没有」，空串是有效值
 * （与上游 Room 的 String? 语义一致，不能把空串归一成 NULL）。
 */
const COLUMN_NAMES: string[] = [
  'book_source_url',
  'book_source_name',
  'book_source_group',
  'book_source_type',
  'book_url_pattern',
  'custom_order',
  'enabled',
  'enabled_explore',
  'js_lib',
  'enabled_cookie_jar',
  'concurrent_rate',
  'header',
  'login_url',
  'login_ui',
  'login_check_js',
  'cover_decode_js',
  'book_source_comment',
  'variable_comment',
  'last_update_time',
  'respond_time',
  'weight',
  'explore_url',
  'explore_screen',
  'rule_explore',
  'search_url',
  'rule_search',
  'rule_book_info',
  'rule_toc',
  'rule_content',
  'rule_review',
  'event_listener',
  'custom_button',
  'homepage_modules'
];

const COLUMNS: string = COLUMN_NAMES.join(', ');

/**
 * 写入占位符按列数生成，避免手写 33 个 ? 与列表脱节（多一个少一个都会让整批导入失败）。
 */
function writePlaceholders(): string {
  const parts: string[] = [];
  for (let i: number = 0; i < COLUMN_NAMES.length; i++) {
    parts.push('?');
  }
  return parts.join(', ');
}

const PLACEHOLDERS: string = writePlaceholders();

const SQL_QUERY_ALL: string =
  'SELECT ' + COLUMNS + ' FROM book_sources ORDER BY custom_order ASC, book_source_url ASC';

const SQL_QUERY_ENABLED: string =
  'SELECT ' + COLUMNS + ' FROM book_sources WHERE enabled = 1 ORDER BY custom_order ASC, book_source_url ASC';

const SQL_QUERY_BY_URL: string = 'SELECT ' + COLUMNS + ' FROM book_sources WHERE book_source_url = ?';

const SQL_UPSERT: string =
  'INSERT OR REPLACE INTO book_sources(' + COLUMNS + ') VALUES(' + PLACEHOLDERS + ')';

const SQL_DELETE: string = 'DELETE FROM book_sources WHERE book_source_url = ?';

const SQL_SET_ENABLED: string = 'UPDATE book_sources SET enabled = ? WHERE book_source_url = ?';

/** book_sources 表的 RDB 实现。写入顺序与 COLUMN_NAMES 严格一致。 */
export class BookSourceRepositoryImpl implements BookSourceRepository {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async queryAll(): Promise<BookSource[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_QUERY_ALL);
    const list: BookSource[] = [];
    try {
      while (rs.goToNextRow()) {
        list.push(BookSourceRepositoryImpl.readRow(rs));
      }
    } finally {
      rs.close();
    }
    return list;
  }

  async queryEnabled(): Promise<BookSource[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_QUERY_ENABLED);
    const list: BookSource[] = [];
    try {
      while (rs.goToNextRow()) {
        list.push(BookSourceRepositoryImpl.readRow(rs));
      }
    } finally {
      rs.close();
    }
    return list;
  }

  async getByUrl(bookSourceUrl: string): Promise<BookSource | null> {
    try {
      const rs: relationalStore.ResultSet = await this.store.querySql(SQL_QUERY_BY_URL, [bookSourceUrl]);
      try {
        if (rs.goToNextRow()) {
          return BookSourceRepositoryImpl.readRow(rs);
        }
        return null;
      } finally {
        rs.close();
      }
    } catch (err) {
      Logger.error('BookSourceRepositoryImpl.getByUrl failed: ' + (err as Error).message);
      throw err as Error;
    }
  }

  async upsert(source: BookSource): Promise<boolean> {
    try {
      // 先查存在性：INSERT OR REPLACE 本身不区分新增 / 覆盖，而导入统计需要这个区别
      const existing: BookSource | null = await this.getByUrl(source.bookSourceUrl);
      await this.store.executeSql(SQL_UPSERT, BookSourceRepositoryImpl.values(source));
      return existing === null;
    } catch (err) {
      Logger.error('BookSourceRepositoryImpl.upsert failed: ' + (err as Error).message);
      throw err as Error;
    }
  }

  async delete(bookSourceUrl: string): Promise<void> {
    try {
      await this.store.executeSql(SQL_DELETE, [bookSourceUrl]);
    } catch (err) {
      Logger.error('BookSourceRepositoryImpl.delete failed: ' + (err as Error).message);
      throw err as Error;
    }
  }

  async setEnabled(bookSourceUrl: string, enabled: boolean): Promise<void> {
    try {
      await this.store.executeSql(SQL_SET_ENABLED, [enabled ? 1 : 0, bookSourceUrl]);
    } catch (err) {
      Logger.error('BookSourceRepositoryImpl.setEnabled failed: ' + (err as Error).message);
      throw err as Error;
    }
  }

  /** 绑定参数，顺序必须与 COLUMN_NAMES 一一对应 */
  private static values(source: BookSource): relationalStore.ValueType[] {
    return [
      source.bookSourceUrl,
      source.bookSourceName,
      source.bookSourceGroup,
      source.bookSourceType,
      source.bookUrlPattern,
      source.customOrder,
      source.enabled ? 1 : 0,
      source.enabledExplore ? 1 : 0,
      source.jsLib,
      source.enabledCookieJar === null ? null : (source.enabledCookieJar ? 1 : 0),
      source.concurrentRate,
      source.header,
      source.loginUrl,
      source.loginUi,
      source.loginCheckJs,
      source.coverDecodeJs,
      source.bookSourceComment,
      source.variableComment,
      source.lastUpdateTime,
      source.respondTime,
      source.weight,
      source.exploreUrl,
      source.exploreScreen,
      source.ruleExplore === null ? null : ExploreRule.toJson(source.ruleExplore),
      source.searchUrl,
      source.ruleSearch === null ? null : SearchRule.toJson(source.ruleSearch),
      source.ruleBookInfo === null ? null : BookInfoRule.toJson(source.ruleBookInfo),
      source.ruleToc === null ? null : TocRule.toJson(source.ruleToc),
      source.ruleContent === null ? null : ContentRule.toJson(source.ruleContent),
      source.ruleReview === null ? null : ReviewRule.toJson(source.ruleReview),
      source.eventListener ? 1 : 0,
      source.customButton ? 1 : 0,
      source.homepageModules
    ];
  }

  private static readRow(rs: relationalStore.ResultSet): BookSource {
    const source = new BookSource();
    source.bookSourceUrl = BookSourceRepositoryImpl.getString(rs, 'book_source_url');
    source.bookSourceName = BookSourceRepositoryImpl.getString(rs, 'book_source_name');
    source.bookSourceGroup = BookSourceRepositoryImpl.getStringOrNull(rs, 'book_source_group');
    source.bookSourceType = BookSourceRepositoryImpl.getLong(rs, 'book_source_type');
    source.bookUrlPattern = BookSourceRepositoryImpl.getStringOrNull(rs, 'book_url_pattern');
    source.customOrder = BookSourceRepositoryImpl.getLong(rs, 'custom_order');
    source.enabled = BookSourceRepositoryImpl.getBoolean(rs, 'enabled');
    source.enabledExplore = BookSourceRepositoryImpl.getBoolean(rs, 'enabled_explore');
    source.jsLib = BookSourceRepositoryImpl.getStringOrNull(rs, 'js_lib');
    source.enabledCookieJar = BookSourceRepositoryImpl.getLongOrNull(rs, 'enabled_cookie_jar') === null
      ? null
      : BookSourceRepositoryImpl.getBoolean(rs, 'enabled_cookie_jar');
    source.concurrentRate = BookSourceRepositoryImpl.getStringOrNull(rs, 'concurrent_rate');
    source.header = BookSourceRepositoryImpl.getStringOrNull(rs, 'header');
    source.loginUrl = BookSourceRepositoryImpl.getStringOrNull(rs, 'login_url');
    source.loginUi = BookSourceRepositoryImpl.getStringOrNull(rs, 'login_ui');
    source.loginCheckJs = BookSourceRepositoryImpl.getStringOrNull(rs, 'login_check_js');
    source.coverDecodeJs = BookSourceRepositoryImpl.getStringOrNull(rs, 'cover_decode_js');
    source.bookSourceComment = BookSourceRepositoryImpl.getStringOrNull(rs, 'book_source_comment');
    source.variableComment = BookSourceRepositoryImpl.getStringOrNull(rs, 'variable_comment');
    source.lastUpdateTime = BookSourceRepositoryImpl.getLong(rs, 'last_update_time');
    source.respondTime = BookSourceRepositoryImpl.getLong(rs, 'respond_time');
    source.weight = BookSourceRepositoryImpl.getLong(rs, 'weight');
    source.exploreUrl = BookSourceRepositoryImpl.getStringOrNull(rs, 'explore_url');
    source.exploreScreen = BookSourceRepositoryImpl.getStringOrNull(rs, 'explore_screen');
    source.ruleExplore = ExploreRule.parse(BookSourceRepositoryImpl.getStringOrNull(rs, 'rule_explore'));
    source.searchUrl = BookSourceRepositoryImpl.getStringOrNull(rs, 'search_url');
    source.ruleSearch = SearchRule.parse(BookSourceRepositoryImpl.getStringOrNull(rs, 'rule_search'));
    source.ruleBookInfo = BookInfoRule.parse(BookSourceRepositoryImpl.getStringOrNull(rs, 'rule_book_info'));
    source.ruleToc = TocRule.parse(BookSourceRepositoryImpl.getStringOrNull(rs, 'rule_toc'));
    source.ruleContent = ContentRule.parse(BookSourceRepositoryImpl.getStringOrNull(rs, 'rule_content'));
    source.ruleReview = ReviewRule.parse(BookSourceRepositoryImpl.getStringOrNull(rs, 'rule_review'));
    source.eventListener = BookSourceRepositoryImpl.getBoolean(rs, 'event_listener');
    source.customButton = BookSourceRepositoryImpl.getBoolean(rs, 'custom_button');
    source.homepageModules = BookSourceRepositoryImpl.getStringOrNull(rs, 'homepage_modules');
    return source;
  }

  /** 可空整数列：NULL 保持 null（区分「没有设置」与 0） */
  private static getLongOrNull(rs: relationalStore.ResultSet, column: string): number | null {
    const index: number = rs.getColumnIndex(column);
    return rs.isColumnNull(index) ? null : rs.getLong(index);
  }

  /** 文本列：NULL 兜底成空串 */
  private static getString(rs: relationalStore.ResultSet, column: string): string {
    const index: number = rs.getColumnIndex(column);
    return rs.isColumnNull(index) ? '' : rs.getString(index);
  }

  /** 可空文本列：SQL NULL 保持 null，空串仍是空串 */
  private static getStringOrNull(rs: relationalStore.ResultSet, column: string): string | null {
    const index: number = rs.getColumnIndex(column);
    return rs.isColumnNull(index) ? null : rs.getString(index);
  }

  /** 整数列：NULL 兜底成 0 */
  private static getLong(rs: relationalStore.ResultSet, column: string): number {
    const index: number = rs.getColumnIndex(column);
    return rs.isColumnNull(index) ? 0 : rs.getLong(index);
  }

  /** RDB 没有布尔类型，按 0/1 落库（与上游 Room 的 Boolean → INTEGER 一致） */
  private static getBoolean(rs: relationalStore.ResultSet, column: string): boolean {
    return BookSourceRepositoryImpl.getLong(rs, column) !== 0;
  }
}
