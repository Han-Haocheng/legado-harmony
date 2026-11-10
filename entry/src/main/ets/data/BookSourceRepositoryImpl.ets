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
import { BookSourceGroup, BookSourceRepository } from './BookSourceRepository';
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

const SQL_QUERY_DISABLED: string =
  'SELECT ' + COLUMNS + ' FROM book_sources WHERE enabled = 0 ORDER BY custom_order ASC, book_source_url ASC';

const SQL_QUERY_BY_URL: string = 'SELECT ' + COLUMNS + ' FROM book_sources WHERE book_source_url = ?';

/** 分组相关的批量读写只需要两列：整行（含 6 个规则 JSON 列）解出来再丢掉的代价没必要付 */
const SQL_QUERY_GROUPS: string =
  'SELECT book_source_url, book_source_group FROM book_sources ORDER BY custom_order ASC, book_source_url ASC';

const SQL_UPSERT: string =
  'INSERT OR REPLACE INTO book_sources(' + COLUMNS + ') VALUES(' + PLACEHOLDERS + ')';

const SQL_DELETE: string = 'DELETE FROM book_sources WHERE book_source_url = ?';

const SQL_SET_ENABLED: string = 'UPDATE book_sources SET enabled = ? WHERE book_source_url = ?';

const SQL_SET_EXPLORE_ENABLED: string = 'UPDATE book_sources SET enabled_explore = ? WHERE book_source_url = ?';

const SQL_UPDATE_CUSTOM_ORDER: string = 'UPDATE book_sources SET custom_order = ? WHERE book_source_url = ?';

const SQL_UPDATE_GROUP: string = 'UPDATE book_sources SET book_source_group = ? WHERE book_source_url = ?';

/** 分组串的读写单元：分组管理只关心这两列，避免整行反序列化 */
class GroupRow {
  url: string;
  group: string | null;

  constructor(url: string, group: string | null) {
    this.url = url;
    this.group = group;
  }
}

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

  /**
   * 分组聚合（纯派生，不落表）。
   *
   * 与上游 BookSourceDao.dealGroups 的对应关系：
   *  - 拆分：[,;，；]（上游 AppPattern.splitGroupRegex）后 trim、丢空；
   *  - 去重：分组串里同一个源重复写同名分组只算一次；
   *  - 排序：上游 cnCompare（Collator SIMPLIFIED_CHINESE），本端用 localeCompare('zh-Hans-CN')；
   *  - count / order 是本端为弹层补的派生字段（上游只有分组名列表）。
   */
  async queryGroups(): Promise<BookSourceGroup[]> {
    try {
      const rs: relationalStore.ResultSet = await this.store.querySql(SQL_QUERY_GROUPS);
      const counts: Map<string, number> = new Map<string, number>();
      try {
        while (rs.goToNextRow()) {
          const raw: string | null = BookSourceRepositoryImpl.getStringOrNull(rs, 'book_source_group');
          if (raw === null) {
            continue;
          }
          const names: string[] = BookSourceRepositoryImpl.splitGroupNames(raw);
          if (names.length === 0) {
            continue;
          }
          // 同一个源里重复写同名分组只计一次（上游 toHashSet 的等价去重）
          const seen: Set<string> = new Set<string>();
          for (const name of names) {
            if (seen.has(name)) {
              continue;
            }
            seen.add(name);
            const current: number | undefined = counts.get(name);
            counts.set(name, current === undefined ? 1 : current + 1);
          }
        }
      } finally {
        rs.close();
      }
      const names: string[] = [];
      counts.forEach((count: number, name: string) => {
        names.push(name);
      });
      names.sort((a: string, b: string): number => a.localeCompare(b, 'zh-Hans-CN'));
      const groups: BookSourceGroup[] = [];
      for (let i: number = 0; i < names.length; i++) {
        const count: number | undefined = counts.get(names[i]);
        const group: BookSourceGroup = {
          groupName: names[i],
          order: i,
          count: count === undefined ? 0 : count
        };
        groups.push(group);
      }
      return groups;
    } catch (err) {
      Logger.error('BookSourceRepositoryImpl.queryGroups failed: ' + (err as Error).message);
      throw err as Error;
    }
  }

  async queryByGroup(group: string): Promise<BookSource[]> {
    try {
      const all: BookSource[] = await this.queryAll();
      const list: BookSource[] = [];
      if (group.length === 0) {
        return list;
      }
      for (const source of all) {
        if (BookSourceRepositoryImpl.containsGroup(source.bookSourceGroup, group)) {
          list.push(source);
        }
      }
      return list;
    } catch (err) {
      Logger.error('BookSourceRepositoryImpl.queryByGroup failed: ' + (err as Error).message);
      throw err as Error;
    }
  }

  /**
   * 列表页筛选组合。enabled 未传 = 全部；group 未传 = 不限分组，group 传空串 = 「未分组」。
   * 分组判定走内存拆串（与 queryGroups / 分组管理同一套 [,;，；] + trim 语义），
   * 不用 SQL LIKE：LIKE 会把 "a2" 命中到 "a"（上游 groupSearch 的子串问题）。
   */
  async queryFiltered(enabled?: boolean, group?: string): Promise<BookSource[]> {
    try {
      const list: BookSource[] = enabled === undefined
        ? await this.queryAll()
        : await this.queryByEnabledFlag(enabled);
      if (group === undefined) {
        return list;
      }
      const filtered: BookSource[] = [];
      for (const source of list) {
        const names: string[] = BookSourceRepositoryImpl.splitGroupNames(source.bookSourceGroup);
        if (group.length === 0) {
          if (names.length === 0) {
            filtered.push(source);
          }
        } else if (names.indexOf(group) >= 0) {
          filtered.push(source);
        }
      }
      return filtered;
    } catch (err) {
      Logger.error('BookSourceRepositoryImpl.queryFiltered failed: ' + (err as Error).message);
      throw err as Error;
    }
  }

  async setEnabledBatch(urls: string[], enabled: boolean): Promise<void> {
    const argsList: relationalStore.ValueType[][] = [];
    for (const url of urls) {
      argsList.push([enabled ? 1 : 0, url]);
    }
    await this.executeBatch('setEnabledBatch', SQL_SET_ENABLED, argsList);
  }

  async setExploreEnabledBatch(urls: string[], enabled: boolean): Promise<void> {
    const argsList: relationalStore.ValueType[][] = [];
    for (const url of urls) {
      argsList.push([enabled ? 1 : 0, url]);
    }
    await this.executeBatch('setExploreEnabledBatch', SQL_SET_EXPLORE_ENABLED, argsList);
  }

  async deleteMany(urls: string[]): Promise<void> {
    const argsList: relationalStore.ValueType[][] = [];
    for (const url of urls) {
      argsList.push([url]);
    }
    await this.executeBatch('deleteMany', SQL_DELETE, argsList);
  }

  async updateCustomOrder(orders: Map<string, number>): Promise<void> {
    const urls: string[] = [];
    const values: number[] = [];
    orders.forEach((order: number, url: string) => {
      urls.push(url);
      values.push(order);
    });
    const argsList: relationalStore.ValueType[][] = [];
    for (let i: number = 0; i < urls.length; i++) {
      argsList.push([values[i], urls[i]]);
    }
    await this.executeBatch('updateCustomOrder', SQL_UPDATE_CUSTOM_ORDER, argsList);
  }

  async addGroup(urls: string[], group: string): Promise<void> {
    const additions: string[] = BookSourceRepositoryImpl.splitGroupNames(group);
    if (urls.length === 0 || additions.length === 0) {
      return;
    }
    await this.updateGroupsOf(urls, (current: string | null): string | null => {
      const merged: string = BookSourceRepositoryImpl.mergeAdd(current, additions);
      return merged === current ? null : merged;
    }, 'addGroup');
  }

  async removeGroup(urls: string[], group: string): Promise<void> {
    const removals: string[] = BookSourceRepositoryImpl.splitGroupNames(group);
    if (urls.length === 0 || removals.length === 0) {
      return;
    }
    await this.updateGroupsOf(urls, (current: string | null): string | null => {
      if (current === null) {
        return null;
      }
      const merged: string = BookSourceRepositoryImpl.mergeRemove(current, removals);
      return merged === current ? null : merged;
    }, 'removeGroup');
  }

  async updateGroup(oldGroup: string, newGroup: string): Promise<void> {
    const oldName: string = oldGroup.trim();
    if (oldName.length === 0) {
      return;
    }
    const newName: string = newGroup.trim();
    try {
      const rows: GroupRow[] = await this.readGroupRows(null);
      const changes: relationalStore.ValueType[][] = [];
      for (const row of rows) {
        if (row.group === null) {
          continue;
        }
        if (!BookSourceRepositoryImpl.containsGroup(row.group, oldName)) {
          continue;
        }
        const merged: string = BookSourceRepositoryImpl.replaceGroup(row.group, oldName, newName);
        if (merged !== row.group) {
          changes.push([merged, row.url]);
        }
      }
      await this.executeBatch('updateGroup', SQL_UPDATE_GROUP, changes);
    } catch (err) {
      Logger.error('BookSourceRepositoryImpl.updateGroup failed: ' + (err as Error).message);
      throw err as Error;
    }
  }

  /** 按启用位取全量（queryFiltered 的 SQL 分支） */
  private async queryByEnabledFlag(enabled: boolean): Promise<BookSource[]> {
    const rs: relationalStore.ResultSet =
      await this.store.querySql(enabled ? SQL_QUERY_ENABLED : SQL_QUERY_DISABLED);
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

  /** 批量读取指定 URL 的分组串；urls 为 null 表示全量（分组改名的扫描范围） */
  private async readGroupRows(urls: string[] | null): Promise<GroupRow[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_QUERY_GROUPS);
    const rows: GroupRow[] = [];
    const wanted: Set<string> | null = urls === null ? null : new Set<string>(urls);
    try {
      while (rs.goToNextRow()) {
        const url: string = BookSourceRepositoryImpl.getString(rs, 'book_source_url');
        if (wanted !== null && !wanted.has(url)) {
          continue;
        }
        rows.push(new GroupRow(url, BookSourceRepositoryImpl.getStringOrNull(rs, 'book_source_group')));
      }
    } finally {
      rs.close();
    }
    return rows;
  }

  /**
   * 分组增删的公共写路径：transform 返回 null 表示这一行不需要写。
   * 只更新真正变化的行，避免多选 2000 个源时每行都触发一次写。
   */
  private async updateGroupsOf(
    urls: string[],
    transform: (current: string | null) => string | null,
    op: string
  ): Promise<void> {
    try {
      const wanted: Set<string> = new Set<string>(urls);
      const rows: GroupRow[] = await this.readGroupRows(urls);
      const changes: relationalStore.ValueType[][] = [];
      for (const row of rows) {
        if (!wanted.has(row.url)) {
          continue;
        }
        const next: string | null = transform(row.group);
        if (next !== null) {
          changes.push([next, row.url]);
        }
      }
      await this.executeBatch(op, SQL_UPDATE_GROUP, changes);
    } catch (err) {
      Logger.error('BookSourceRepositoryImpl.' + op + ' failed: ' + (err as Error).message);
      throw err as Error;
    }
  }

  /** 同一 SQL + 多组参数的批量写，放在一个事务里；空列表直接返回（不白开事务） */
  private async executeBatch(
    op: string,
    sql: string,
    argsList: relationalStore.ValueType[][]
  ): Promise<void> {
    if (argsList.length === 0) {
      return;
    }
    let txId: number = 0;
    try {
      txId = await this.store.beginTrans();
      for (const args of argsList) {
        await this.store.executeSql(sql, args);
      }
      await this.store.commit(txId);
    } catch (err) {
      await this.rollbackQuietly(txId);
      Logger.error('BookSourceRepositoryImpl.' + op + ' failed: ' + (err as Error).message);
      throw err as Error;
    }
  }

  private async rollbackQuietly(txId: number): Promise<void> {
    if (txId === 0) {
      return;
    }
    try {
      await this.store.rollback(txId);
    } catch (rollbackErr) {
      Logger.error('BookSourceRepositoryImpl rollback failed: ' + (rollbackErr as Error).message);
    }
  }

  /** 上游 AppPattern.splitGroupRegex = [,;，；]；splitNotBlank 的 trim + 丢空语义 */
  private static splitGroupNames(raw: string | null): string[] {
    if (raw === null) {
      return [];
    }
    const names: string[] = [];
    let start: number = 0;
    for (let i: number = 0; i <= raw.length; i++) {
      let isSeparator: boolean = i === raw.length;
      if (!isSeparator) {
        const code: number = raw.charCodeAt(i);
        isSeparator = code === 0x2C || code === 0x3B || code === 0xFF0C || code === 0xFF1B;
      }
      if (isSeparator) {
        const token: string = raw.substring(start, i).trim();
        if (token.length > 0) {
          names.push(token);
        }
        start = i + 1;
      }
    }
    return names;
  }

  /** 拆分后的名字去重（保留首次出现顺序；上游用 HashSet，顺序本就不保证） */
  private static uniqueNames(names: string[]): string[] {
    const set: Set<string> = new Set<string>();
    const out: string[] = [];
    for (const name of names) {
      if (!set.has(name)) {
        set.add(name);
        out.push(name);
      }
    }
    return out;
  }

  /** 合并分组：现有 + 新增（去重），以逗号 join。current 为 null / 空串等价于空集。 */
  private static mergeAdd(current: string | null, additions: string[]): string {
    const names: string[] = BookSourceRepositoryImpl.uniqueNames(
      BookSourceRepositoryImpl.splitGroupNames(current).concat(additions)
    );
    return names.join(',');
  }

  /** 移除分组：按精确成员过滤后以逗号 join（全移除 → 空串，对齐 TextUtils.join(",", emptySet())） */
  private static mergeRemove(current: string | null, removals: string[]): string {
    const removeSet: Set<string> = new Set<string>(removals);
    const names: string[] = BookSourceRepositoryImpl.uniqueNames(
      BookSourceRepositoryImpl.splitGroupNames(current)
    );
    const kept: string[] = [];
    for (const name of names) {
      if (!removeSet.has(name)) {
        kept.push(name);
      }
    }
    return kept.join(',');
  }

  /** 分组改名：移除 old，若非空再追加 new（对齐上游 remove(old) + add(new)） */
  private static replaceGroup(current: string, oldName: string, newName: string): string {
    const names: string[] = BookSourceRepositoryImpl.uniqueNames(
      BookSourceRepositoryImpl.splitGroupNames(current)
    );
    const kept: string[] = [];
    for (const name of names) {
      if (name !== oldName) {
        kept.push(name);
      }
    }
    if (newName.length > 0 && kept.indexOf(newName) < 0) {
      kept.push(newName);
    }
    return kept.join(',');
  }

  /** 精确分组成员判定（拆串 + trim 后比较；不区分大小写是上游 SQL LIKE 的行为，本端保持大小写敏感） */
  private static containsGroup(raw: string | null, group: string): boolean {
    return BookSourceRepositoryImpl.splitGroupNames(raw).indexOf(group) >= 0;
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
