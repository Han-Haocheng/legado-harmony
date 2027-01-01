import { relationalStore } from '@kit.ArkData';
import { BookSource } from './entities/BookSource';
import { BookInfoRule } from './entities/rule/BookInfoRule';
import { ContentRule } from './entities/rule/ContentRule';
import { ExploreRule } from './entities/rule/ExploreRule';
import { ReviewRule } from './entities/rule/ReviewRule';
import { SearchRule } from './entities/rule/SearchRule';
import { TocRule } from './entities/rule/TocRule';
import { BookSourcePart } from './entities/BookSourcePart';
import { Logger } from '../utils/AppLog';
import { BookSourceDao } from './dao/BookSourceDao';

/**
 * BookSourceDao 的 RDB 实现（上游 data/dao/BookSourceDao.kt）。
 *
 * SQL 常量都由上游 @Query 经「Kotlin 常量内联 → 1.0 历史表列名改写 → 命名参数换 ? 」生成，
 * 不要在方法体里另写 SQL：改了上游查询就重跑 .agents 里的生成器。
 * 历史表的结果集列名是 snake_case，read() 按 LegacyColumnMap 的上游列 → 本端列取列；
 * book_sources_part 视图是 camelCase，两者都可能是 BookSourcePart 的来源，所以按双名列解析。
 */

const SQL_FLOW_ALL: string = "select * from book_sources_part order by customOrder asc";

const SQL_FLOW_SEARCH: string = "select bp.* from book_sources b join book_sources_part bp on b.book_source_url = bp.bookSourceUrl where b.book_source_name like '%' || ? || '%' or b.book_source_group like '%' || ? || '%' or b.book_source_url like '%' || ? || '%' or b.book_source_comment like '%' || ? || '%' order by b.custom_order asc";

const SQL_SEARCH: string = "select * from book_sources where book_source_name like '%' || ? || '%' or book_source_group like '%' || ? || '%' or book_source_url like '%' || ? || '%' or book_source_comment like '%' || ? || '%' order by custom_order asc";

const SQL_FLOW_SEARCH_ENABLED: string = "select bp.* from book_sources b join book_sources_part bp on b.book_source_url = bp.bookSourceUrl where b.enabled = 1 and (b.book_source_name like '%' || ? || '%' or b.book_source_group like '%' || ? || '%' or b.book_source_url like '%' || ? || '%' or b.book_source_comment like '%' || ? || '%') order by b.custom_order asc";

const SQL_FLOW_GROUP_SEARCH: string = "select * from book_sources_part where bookSourceGroup = ? or bookSourceGroup like ? || ',%' or bookSourceGroup like '%,' || ? or bookSourceGroup like '%,' || ? || ',%' order by customOrder asc";

const SQL_GROUP_SEARCH: string = "select * from book_sources where book_source_group = ? or book_source_group like ? || ',%' or book_source_group like '%,' || ? or book_source_group like '%,' || ? || ',%' order by custom_order asc";

const SQL_FLOW_ENABLED: string = "select * from book_sources_part where enabled = 1 order by customOrder asc";

const SQL_FLOW_DISABLED: string = "select * from book_sources_part where enabled = 0 order by customOrder asc";

const SQL_FLOW_HOMEPAGE_MODULES: string = "select * from book_sources where enabled = 1 and enabled_explore = 1 and homepage_modules is not null order by custom_order asc";

const SQL_FLOW_EXPLORE_SOURCES: string = "select * from book_sources where enabled = 1 and enabled_explore = 1 order by custom_order asc";

const SQL_FLOW_EXPLORE_SOURCE_PARTS: string = "select * from book_sources_part where enabled = 1 and enabledExplore = 1 order by customOrder asc";

const SQL_FLOW_EXPLORE: string = "select * from book_sources_part where enabledExplore = 1 and hasExploreUrl = 1 order by customOrder asc";

const SQL_FLOW_LOGIN: string = "select * from book_sources_part where hasLoginUrl = 1 order by customOrder asc";

const SQL_FLOW_NO_GROUP: string = "select * from book_sources_part where bookSourceGroup is null or bookSourceGroup = '' or bookSourceGroup like '%未分组%' order by customOrder asc";

const SQL_FLOW_ENABLED_EXPLORE: string = "select * from book_sources_part where enabledExplore = 1 order by customOrder asc";

const SQL_FLOW_DISABLED_EXPLORE: string = "select * from book_sources_part where enabledExplore = 0 order by customOrder asc";

const SQL_FLOW_EXPLORE_BY_KEY: string = "select * from book_sources_part where enabledExplore = 1 and hasExploreUrl = 1 and (bookSourceGroup like '%' || ? || '%' or bookSourceName like '%' || ? || '%') order by customOrder asc";

const SQL_FLOW_GROUP_EXPLORE: string = "select * from book_sources_part where enabledExplore = 1 and hasExploreUrl = 1 and (bookSourceGroup = ? or bookSourceGroup like ? || ',%' or bookSourceGroup like '%,' || ? or bookSourceGroup like '%,' || ? || ',%') order by customOrder asc";

const SQL_FLOW_GROUPS_UN_PROCESSED: string = "select distinct book_source_group from book_sources where trim(book_source_group) <> ''";

const SQL_FLOW_ENABLED_GROUPS_UN_PROCESSED: string = "select distinct book_source_group from book_sources where enabled = 1 and trim(book_source_group) <> ''";

const SQL_FLOW_EXPLORE_GROUPS_UN_PROCESSED: string = "select distinct book_source_group from book_sources where enabled_explore = 1 and trim(explore_url) <> '' and trim(book_source_group) <> '' order by custom_order";

const SQL_GET_BY_GROUP: string = "select * from book_sources where book_source_group like '%' || ? || '%' order by custom_order asc";

const SQL_GET_ENABLED_BY_GROUP: string = "select * from book_sources where enabled = 1 and (book_source_group = ? or book_source_group like ? || ',%' or book_source_group like '%,' || ? or book_source_group like '%,' || ? || ',%') order by custom_order asc";

const SQL_GET_ENABLED_PART_BY_GROUP: string = "select * from book_sources_part where enabled = 1 and (bookSourceGroup = ? or bookSourceGroup like ? || ',%' or bookSourceGroup like '%,' || ? or bookSourceGroup like '%,' || ? || ',%') order by customOrder asc";

const SQL_GET_PART_BY_GROUP: string = "select * from book_sources_part where bookSourceGroup = ? or bookSourceGroup like ? || ',%' or bookSourceGroup like '%,' || ? or bookSourceGroup like '%,' || ? || ',%' order by customOrder asc";

const SQL_GET_ENABLED_BY_TYPE: string = "select * from book_sources where book_url_pattern != 'NONE' and book_source_type = ? order by custom_order asc";

const SQL_GET_BOOK_SOURCE_ADD_BOOK: string = "select * from book_sources where enabled = 1 and book_source_url = ?";

const SQL_GET_BOOK_SOURCE: string = "select * from book_sources where book_source_url = ?";

const SQL_GET_BOOK_SOURCE_PART: string = "select * from book_sources_part where bookSourceUrl = ?";

const SQL_ALL_COUNT: string = "select count(*) from book_sources";

const SQL_HAS: string = "SELECT EXISTS(select 1 from book_sources where book_source_url = ?)";

const SQL_DELETE_BY_KEY: string = "delete from book_sources where book_source_url = ?";

const SQL_ENABLE: string = "update book_sources set enabled = ? where book_source_url = ?";

const SQL_ENABLE_EXPLORE: string = "update book_sources set enabled_explore = ? where book_source_url = ?";

const SQL_UP_ORDER: string = "update book_sources set custom_order = ? where book_source_url = ?";

const SQL_UP_GROUP: string = "update book_sources set book_source_group = ? where book_source_url = ?";

const SQL_HAS_BOOK_URL_PATTERN: string = "select bp.* from book_sources b join book_sources_part bp on b.book_source_url = bp.bookSourceUrl where b.enabled = 1 and trim(b.book_url_pattern) <> '' and trim(b.book_url_pattern) <> 'NONE' order by b.custom_order";

const SQL_NO_GROUP: string = "select * from book_sources where book_source_group is null or book_source_group = ''";

const SQL_ALL: string = "select * from book_sources order by custom_order asc";

const SQL_ALL_PART: string = "select * from book_sources_part order by customOrder asc";

const SQL_ALL_ENABLED: string = "select * from book_sources where enabled = 1 order by custom_order";

const SQL_ALL_ENABLED_PART: string = "select * from book_sources_part where enabled = 1 order by customOrder asc";

const SQL_ALL_DISABLED: string = "select * from book_sources where enabled = 0 order by custom_order";

const SQL_ALL_NO_GROUP: string = "select * from book_sources where book_source_group is null or book_source_group = '' or book_source_group like '%未分组%'";

const SQL_ALL_ENABLED_EXPLORE: string = "select * from book_sources where enabled_explore = 1 order by custom_order";

const SQL_ALL_DISABLED_EXPLORE: string = "select * from book_sources where enabled_explore = 0 order by custom_order";

const SQL_ALL_LOGIN: string = "select * from book_sources where login_url is not null and login_url != ''";

const SQL_ALL_TEXT_ENABLED_PART: string = "select bp.* from book_sources b join book_sources_part bp on b.book_source_url = bp.bookSourceUrl where b.enabled = 1 and b.book_source_type = 0 order by b.custom_order";

const SQL_ALL_GROUPS_UN_PROCESSED: string = "select distinct book_source_group from book_sources where trim(book_source_group) <> ''";

const SQL_ALL_ENABLED_GROUPS_UN_PROCESSED: string = "select distinct book_source_group from book_sources where enabled = 1 and trim(book_source_group) <> ''";

const SQL_MIN_ORDER: string = "select min(custom_order) from book_sources";

const SQL_MAX_ORDER: string = "select max(custom_order) from book_sources";

const SQL_HAS_DUPLICATE_ORDER: string = "select exists (select 1 from book_sources group by custom_order having count(custom_order) > 1)";

export class BookSourceDaoImpl implements BookSourceDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async flowAll(): Promise<BookSourcePart[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_ALL, []);
    try {
      const list: BookSourcePart[] = [];
      while (rs.goToNextRow()) {
        list.push(BookSourceDaoImpl.read("BookSourcePart", rs) as BookSourcePart);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowSearch(searchKey: string): Promise<BookSourcePart[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_SEARCH, [searchKey, searchKey, searchKey, searchKey]);
    try {
      const list: BookSourcePart[] = [];
      while (rs.goToNextRow()) {
        list.push(BookSourceDaoImpl.read("BookSourcePart", rs) as BookSourcePart);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async search(searchKey: string): Promise<BookSource[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_SEARCH, [searchKey, searchKey, searchKey, searchKey]);
    try {
      const list: BookSource[] = [];
      while (rs.goToNextRow()) {
        list.push(BookSourceDaoImpl.read("BookSource", rs) as BookSource);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowSearchEnabled(searchKey: string): Promise<BookSourcePart[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_SEARCH_ENABLED, [searchKey, searchKey, searchKey, searchKey]);
    try {
      const list: BookSourcePart[] = [];
      while (rs.goToNextRow()) {
        list.push(BookSourceDaoImpl.read("BookSourcePart", rs) as BookSourcePart);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowGroupSearch(searchKey: string): Promise<BookSourcePart[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_GROUP_SEARCH, [searchKey, searchKey, searchKey, searchKey]);
    try {
      const list: BookSourcePart[] = [];
      while (rs.goToNextRow()) {
        list.push(BookSourceDaoImpl.read("BookSourcePart", rs) as BookSourcePart);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async groupSearch(searchKey: string): Promise<BookSource[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_GROUP_SEARCH, [searchKey, searchKey, searchKey, searchKey]);
    try {
      const list: BookSource[] = [];
      while (rs.goToNextRow()) {
        list.push(BookSourceDaoImpl.read("BookSource", rs) as BookSource);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowEnabled(): Promise<BookSourcePart[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_ENABLED, []);
    try {
      const list: BookSourcePart[] = [];
      while (rs.goToNextRow()) {
        list.push(BookSourceDaoImpl.read("BookSourcePart", rs) as BookSourcePart);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowDisabled(): Promise<BookSourcePart[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_DISABLED, []);
    try {
      const list: BookSourcePart[] = [];
      while (rs.goToNextRow()) {
        list.push(BookSourceDaoImpl.read("BookSourcePart", rs) as BookSourcePart);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowHomepageModules(): Promise<BookSource[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_HOMEPAGE_MODULES, []);
    try {
      const list: BookSource[] = [];
      while (rs.goToNextRow()) {
        list.push(BookSourceDaoImpl.read("BookSource", rs) as BookSource);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowExploreSources(): Promise<BookSource[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_EXPLORE_SOURCES, []);
    try {
      const list: BookSource[] = [];
      while (rs.goToNextRow()) {
        list.push(BookSourceDaoImpl.read("BookSource", rs) as BookSource);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowExploreSourceParts(): Promise<BookSourcePart[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_EXPLORE_SOURCE_PARTS, []);
    try {
      const list: BookSourcePart[] = [];
      while (rs.goToNextRow()) {
        list.push(BookSourceDaoImpl.read("BookSourcePart", rs) as BookSourcePart);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowExplore(): Promise<BookSourcePart[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_EXPLORE, []);
    try {
      const list: BookSourcePart[] = [];
      while (rs.goToNextRow()) {
        list.push(BookSourceDaoImpl.read("BookSourcePart", rs) as BookSourcePart);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowLogin(): Promise<BookSourcePart[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_LOGIN, []);
    try {
      const list: BookSourcePart[] = [];
      while (rs.goToNextRow()) {
        list.push(BookSourceDaoImpl.read("BookSourcePart", rs) as BookSourcePart);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowNoGroup(): Promise<BookSourcePart[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_NO_GROUP, []);
    try {
      const list: BookSourcePart[] = [];
      while (rs.goToNextRow()) {
        list.push(BookSourceDaoImpl.read("BookSourcePart", rs) as BookSourcePart);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowEnabledExplore(): Promise<BookSourcePart[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_ENABLED_EXPLORE, []);
    try {
      const list: BookSourcePart[] = [];
      while (rs.goToNextRow()) {
        list.push(BookSourceDaoImpl.read("BookSourcePart", rs) as BookSourcePart);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowDisabledExplore(): Promise<BookSourcePart[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_DISABLED_EXPLORE, []);
    try {
      const list: BookSourcePart[] = [];
      while (rs.goToNextRow()) {
        list.push(BookSourceDaoImpl.read("BookSourcePart", rs) as BookSourcePart);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowExploreByKey(key: string): Promise<BookSourcePart[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_EXPLORE_BY_KEY, [key, key]);
    try {
      const list: BookSourcePart[] = [];
      while (rs.goToNextRow()) {
        list.push(BookSourceDaoImpl.read("BookSourcePart", rs) as BookSourcePart);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowGroupExplore(key: string): Promise<BookSourcePart[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_GROUP_EXPLORE, [key, key, key, key]);
    try {
      const list: BookSourcePart[] = [];
      while (rs.goToNextRow()) {
        list.push(BookSourceDaoImpl.read("BookSourcePart", rs) as BookSourcePart);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowGroupsUnProcessed(): Promise<string[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_GROUPS_UN_PROCESSED, []);
    try {
      const list: string[] = [];
      while (rs.goToNextRow()) {
        list.push(rs.getString(0));
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowEnabledGroupsUnProcessed(): Promise<string[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_ENABLED_GROUPS_UN_PROCESSED, []);
    try {
      const list: string[] = [];
      while (rs.goToNextRow()) {
        list.push(rs.getString(0));
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowExploreGroupsUnProcessed(): Promise<string[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_EXPLORE_GROUPS_UN_PROCESSED, []);
    try {
      const list: string[] = [];
      while (rs.goToNextRow()) {
        list.push(rs.getString(0));
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async getByGroup(group: string): Promise<BookSource[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_GET_BY_GROUP, [group]);
    try {
      const list: BookSource[] = [];
      while (rs.goToNextRow()) {
        list.push(BookSourceDaoImpl.read("BookSource", rs) as BookSource);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async getEnabledByGroup(group: string): Promise<BookSource[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_GET_ENABLED_BY_GROUP, [group, group, group, group]);
    try {
      const list: BookSource[] = [];
      while (rs.goToNextRow()) {
        list.push(BookSourceDaoImpl.read("BookSource", rs) as BookSource);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async getEnabledPartByGroup(group: string): Promise<BookSourcePart[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_GET_ENABLED_PART_BY_GROUP, [group, group, group, group]);
    try {
      const list: BookSourcePart[] = [];
      while (rs.goToNextRow()) {
        list.push(BookSourceDaoImpl.read("BookSourcePart", rs) as BookSourcePart);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async getPartByGroup(group: string): Promise<BookSourcePart[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_GET_PART_BY_GROUP, [group, group, group, group]);
    try {
      const list: BookSourcePart[] = [];
      while (rs.goToNextRow()) {
        list.push(BookSourceDaoImpl.read("BookSourcePart", rs) as BookSourcePart);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async getEnabledByType(type: number): Promise<BookSource[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_GET_ENABLED_BY_TYPE, [type]);
    try {
      const list: BookSource[] = [];
      while (rs.goToNextRow()) {
        list.push(BookSourceDaoImpl.read("BookSource", rs) as BookSource);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async getBookSourceAddBook(baseUrl: string): Promise<BookSource | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_GET_BOOK_SOURCE_ADD_BOOK, [baseUrl]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return BookSourceDaoImpl.read("BookSource", rs) as BookSource;
    } finally {
      rs.close();
    }
  }

  async getBookSource(key: string): Promise<BookSource | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_GET_BOOK_SOURCE, [key]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return BookSourceDaoImpl.read("BookSource", rs) as BookSource;
    } finally {
      rs.close();
    }
  }

  async getBookSourcePart(key: string): Promise<BookSourcePart | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_GET_BOOK_SOURCE_PART, [key]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return BookSourceDaoImpl.read("BookSourcePart", rs) as BookSourcePart;
    } finally {
      rs.close();
    }
  }

  async allCount(): Promise<number> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_ALL_COUNT, []);
    try {
      if (!rs.goToNextRow()) {
        return 0;
      }
      return rs.getLong(0);
    } finally {
      rs.close();
    }
  }

  async has(key: string): Promise<boolean> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_HAS, [key]);
    try {
      if (!rs.goToNextRow()) {
        return false;
      }
      return rs.getLong(0) !== 0;
    } finally {
      rs.close();
    }
  }

  async insert(bookSource: BookSource[]): Promise<void> {
    if (bookSource.length === 0) {
      return;
    }
    const rows: string[] = [];
    const args: relationalStore.ValueType[] = [];
    for (let i: number = 0; i < bookSource.length; i++) {
      rows.push("(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)");
      const rowValues: relationalStore.ValueType[] = BookSourceDaoImpl.valuesBookSource(bookSource[i]);
      for (let j: number = 0; j < rowValues.length; j++) {
        args.push(rowValues[j]);
      }
    }
    await this.store.executeSql("INSERT OR REPLACE INTO book_sources(book_source_url, book_source_name, book_source_group, book_source_type, book_url_pattern, custom_order, enabled, enabled_explore, js_lib, enabled_cookie_jar, concurrent_rate, header, login_url, login_ui, login_check_js, cover_decode_js, book_source_comment, variable_comment, last_update_time, respond_time, weight, explore_url, explore_screen, rule_explore, search_url, rule_search, rule_book_info, rule_toc, rule_content, rule_review, event_listener, custom_button, homepage_modules) VALUES " + rows.join(', '), args);
  }

  async update(bookSource: BookSource[]): Promise<void> {
    for (let i: number = 0; i < bookSource.length; i++) {
      await this.store.executeSql("UPDATE book_sources SET book_source_name = ?, book_source_group = ?, book_source_type = ?, book_url_pattern = ?, custom_order = ?, enabled = ?, enabled_explore = ?, js_lib = ?, enabled_cookie_jar = ?, concurrent_rate = ?, header = ?, login_url = ?, login_ui = ?, login_check_js = ?, cover_decode_js = ?, book_source_comment = ?, variable_comment = ?, last_update_time = ?, respond_time = ?, weight = ?, explore_url = ?, explore_screen = ?, rule_explore = ?, search_url = ?, rule_search = ?, rule_book_info = ?, rule_toc = ?, rule_content = ?, rule_review = ?, event_listener = ?, custom_button = ?, homepage_modules = ? WHERE book_source_url = ?", BookSourceDaoImpl.setValuesBookSource(bookSource[i]));
    }
  }

  async delete(bookSource: BookSource[]): Promise<void> {
    for (let i: number = 0; i < bookSource.length; i++) {
      await this.store.executeSql("DELETE FROM book_sources WHERE book_source_url = ?", BookSourceDaoImpl.pkValuesBookSource(bookSource[i]));
    }
  }

  async deleteByKey(key: string): Promise<void> {
    await this.store.executeSql(SQL_DELETE_BY_KEY, [key]);
  }

  async enable(bookSourceUrl: string, enable: boolean): Promise<void> {
    await this.store.executeSql(SQL_ENABLE, [enable, bookSourceUrl]);
  }

  async enableExplore(bookSourceUrl: string, enable: boolean): Promise<void> {
    await this.store.executeSql(SQL_ENABLE_EXPLORE, [enable, bookSourceUrl]);
  }

  async upOrder(bookSourceUrl: string, customOrder: number): Promise<void> {
    await this.store.executeSql(SQL_UP_ORDER, [customOrder, bookSourceUrl]);
  }

  async upGroup(bookSourceUrl: string, bookSourceGroup: string): Promise<void> {
    await this.store.executeSql(SQL_UP_GROUP, [bookSourceGroup, bookSourceUrl]);
  }

  async hasBookUrlPattern(): Promise<BookSourcePart[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_HAS_BOOK_URL_PATTERN, []);
    try {
      const list: BookSourcePart[] = [];
      while (rs.goToNextRow()) {
        list.push(BookSourceDaoImpl.read("BookSourcePart", rs) as BookSourcePart);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async noGroup(): Promise<BookSource[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_NO_GROUP, []);
    try {
      const list: BookSource[] = [];
      while (rs.goToNextRow()) {
        list.push(BookSourceDaoImpl.read("BookSource", rs) as BookSource);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async all(): Promise<BookSource[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_ALL, []);
    try {
      const list: BookSource[] = [];
      while (rs.goToNextRow()) {
        list.push(BookSourceDaoImpl.read("BookSource", rs) as BookSource);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async allPart(): Promise<BookSourcePart[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_ALL_PART, []);
    try {
      const list: BookSourcePart[] = [];
      while (rs.goToNextRow()) {
        list.push(BookSourceDaoImpl.read("BookSourcePart", rs) as BookSourcePart);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async allEnabled(): Promise<BookSource[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_ALL_ENABLED, []);
    try {
      const list: BookSource[] = [];
      while (rs.goToNextRow()) {
        list.push(BookSourceDaoImpl.read("BookSource", rs) as BookSource);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async allEnabledPart(): Promise<BookSourcePart[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_ALL_ENABLED_PART, []);
    try {
      const list: BookSourcePart[] = [];
      while (rs.goToNextRow()) {
        list.push(BookSourceDaoImpl.read("BookSourcePart", rs) as BookSourcePart);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async allDisabled(): Promise<BookSource[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_ALL_DISABLED, []);
    try {
      const list: BookSource[] = [];
      while (rs.goToNextRow()) {
        list.push(BookSourceDaoImpl.read("BookSource", rs) as BookSource);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async allNoGroup(): Promise<BookSource[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_ALL_NO_GROUP, []);
    try {
      const list: BookSource[] = [];
      while (rs.goToNextRow()) {
        list.push(BookSourceDaoImpl.read("BookSource", rs) as BookSource);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async allEnabledExplore(): Promise<BookSource[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_ALL_ENABLED_EXPLORE, []);
    try {
      const list: BookSource[] = [];
      while (rs.goToNextRow()) {
        list.push(BookSourceDaoImpl.read("BookSource", rs) as BookSource);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async allDisabledExplore(): Promise<BookSource[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_ALL_DISABLED_EXPLORE, []);
    try {
      const list: BookSource[] = [];
      while (rs.goToNextRow()) {
        list.push(BookSourceDaoImpl.read("BookSource", rs) as BookSource);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async allLogin(): Promise<BookSource[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_ALL_LOGIN, []);
    try {
      const list: BookSource[] = [];
      while (rs.goToNextRow()) {
        list.push(BookSourceDaoImpl.read("BookSource", rs) as BookSource);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async allTextEnabledPart(): Promise<BookSourcePart[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_ALL_TEXT_ENABLED_PART, []);
    try {
      const list: BookSourcePart[] = [];
      while (rs.goToNextRow()) {
        list.push(BookSourceDaoImpl.read("BookSourcePart", rs) as BookSourcePart);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async allGroupsUnProcessed(): Promise<string[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_ALL_GROUPS_UN_PROCESSED, []);
    try {
      const list: string[] = [];
      while (rs.goToNextRow()) {
        list.push(rs.getString(0));
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async allEnabledGroupsUnProcessed(): Promise<string[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_ALL_ENABLED_GROUPS_UN_PROCESSED, []);
    try {
      const list: string[] = [];
      while (rs.goToNextRow()) {
        list.push(rs.getString(0));
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async minOrder(): Promise<number> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_MIN_ORDER, []);
    try {
      if (!rs.goToNextRow()) {
        return 0;
      }
      return rs.getLong(0);
    } finally {
      rs.close();
    }
  }

  async maxOrder(): Promise<number> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_MAX_ORDER, []);
    try {
      if (!rs.goToNextRow()) {
        return 0;
      }
      return rs.getLong(0);
    } finally {
      rs.close();
    }
  }

  async hasDuplicateOrder(): Promise<boolean> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_HAS_DUPLICATE_ORDER, []);
    try {
      if (!rs.goToNextRow()) {
        return false;
      }
      return rs.getLong(0) !== 0;
    } finally {
      rs.close();
    }
  }

  // ---------------- 手工补写：@Transaction / 有 Kotlin 函数体的方法（生成器无法机械推出）

  /** 上游同名重载 @Transaction delete(List<BookSourcePart>)：按 url 逐条删除，整体一个事务。 */
  async deleteParts(bookSources: BookSourcePart[]): Promise<void> {
    this.store.beginTransaction();
    try {
      for (const source of bookSources) {
        await this.deleteByKey(source.bookSourceUrl);
      }
      this.store.commit();
    } catch (err) {
      this.rollbackQuietly();
      throw err as Error;
    }
  }

  /** 上游 @Transaction：把 customOrder 改成 minOrder - 1 并写回；书源不存在返回 null。 */
  async moveToTop(sourceUrl: string): Promise<number | null> {
    const source: BookSource | null = await this.getBookSource(sourceUrl);
    if (source === null) {
      return null;
    }
    this.store.beginTransaction();
    try {
      source.customOrder = (await this.minOrder()) - 1;
      await this.update([source]);
      this.store.commit();
    } catch (err) {
      this.rollbackQuietly();
      throw err as Error;
    }
    return source.customOrder;
  }

  /** 上游 @Transaction：把 customOrder 改成 maxOrder + 1 并写回；书源不存在返回 null。 */
  async moveToBottom(sourceUrl: string): Promise<number | null> {
    const source: BookSource | null = await this.getBookSource(sourceUrl);
    if (source === null) {
      return null;
    }
    this.store.beginTransaction();
    try {
      source.customOrder = (await this.maxOrder()) + 1;
      await this.update([source]);
      this.store.commit();
    } catch (err) {
      this.rollbackQuietly();
      throw err as Error;
    }
    return source.customOrder;
  }

  /** 上游同名重载 @Transaction enable(enable, List<BookSourcePart>)：逐条改 enabled，整体一个事务。 */
  async enableAll(enable: boolean, bookSources: BookSourcePart[]): Promise<void> {
    this.store.beginTransaction();
    try {
      for (const source of bookSources) {
        await this.enable(source.bookSourceUrl, enable);
      }
      this.store.commit();
    } catch (err) {
      this.rollbackQuietly();
      throw err as Error;
    }
  }

  /** 上游同名重载 @Transaction enableExplore(enable, List<BookSourcePart>)：逐条改 enabledExplore。 */
  async enableExploreAll(enable: boolean, bookSources: BookSourcePart[]): Promise<void> {
    this.store.beginTransaction();
    try {
      for (const source of bookSources) {
        await this.enableExplore(source.bookSourceUrl, enable);
      }
      this.store.commit();
    } catch (err) {
      this.rollbackQuietly();
      throw err as Error;
    }
  }

  /** 上游同名重载 @Transaction upOrder(List<BookSourcePart>)：逐条写 customOrder。 */
  async upOrderAll(bookSources: BookSourcePart[]): Promise<void> {
    this.store.beginTransaction();
    try {
      for (const source of bookSources) {
        await this.upOrder(source.bookSourceUrl, source.customOrder);
      }
      this.store.commit();
    } catch (err) {
      this.rollbackQuietly();
      throw err as Error;
    }
  }

  /** 上游同名重载 upOrder(BookSourcePart)（有函数体）：转调按 url + customOrder 的写方法。 */
  async upOrderPart(bookSource: BookSourcePart): Promise<void> {
    await this.upOrder(bookSource.bookSourceUrl, bookSource.customOrder);
  }

  /** 上游同名重载 @Transaction upGroup(List<BookSourcePart>)：分组为 null 的跳过（上游 ?.let）。 */
  async upGroupAll(bookSources: BookSourcePart[]): Promise<void> {
    this.store.beginTransaction();
    try {
      for (const source of bookSources) {
        const group: string | null = source.bookSourceGroup;
        if (group !== null) {
          await this.upGroup(source.bookSourceUrl, group);
        }
      }
      this.store.commit();
    } catch (err) {
      this.rollbackQuietly();
      throw err as Error;
    }
  }

  /** 上游有函数体：allGroupsUnProcessed 的分组名按 [,;，；] 拆分、去重、中文排序。 */
  async allGroups(): Promise<string[]> {
    return BookSourceDaoImpl.sortedGroups(await this.allGroupsUnProcessed());
  }

  /** 上游有函数体：allEnabledGroupsUnProcessed 的拆分、去重、排序。 */
  async allEnabledGroups(): Promise<string[]> {
    return BookSourceDaoImpl.sortedGroups(await this.allEnabledGroupsUnProcessed());
  }

  /** 上游是 Flow + flowOn(IO)：本端无 Flow，返回同一处理结果数组（差异见接口注释）。 */
  async flowGroups(): Promise<string[]> {
    return BookSourceDaoImpl.sortedGroups(await this.flowGroupsUnProcessed());
  }

  /** 上游是 Flow + flowOn(IO)：本端无 Flow，返回同一处理结果数组（差异见接口注释）。 */
  async flowExploreGroups(): Promise<string[]> {
    return BookSourceDaoImpl.sortedGroups(await this.flowExploreGroupsUnProcessed());
  }

  /** 上游是 Flow + flowOn(IO)：本端无 Flow，返回同一处理结果数组（差异见接口注释）。 */
  async flowEnabledGroups(): Promise<string[]> {
    return BookSourceDaoImpl.sortedGroups(await this.flowEnabledGroupsUnProcessed());
  }

  /** 行 → 实体 / 投影；只读结果集里真实存在的列（显式列表查询可能缺列，缺列保留默认值） */
  private static read(entity: string, rs: relationalStore.ResultSet): BookSource | BookSourcePart {
    if (entity === "BookSource") {
      const m: BookSource = new BookSource();
      const i0: number = BookSourceDaoImpl.idx(rs, "book_source_url");
      if (i0 >= 0 && !rs.isColumnNull(i0)) {
        m.bookSourceUrl = rs.getString(i0);
      }
      const i1: number = BookSourceDaoImpl.idx(rs, "book_source_name");
      if (i1 >= 0 && !rs.isColumnNull(i1)) {
        m.bookSourceName = rs.getString(i1);
      }
      const i2: number = BookSourceDaoImpl.idx(rs, "book_source_group");
      if (i2 >= 0 && !rs.isColumnNull(i2)) {
        m.bookSourceGroup = rs.getString(i2);
      }
      const i3: number = BookSourceDaoImpl.idx(rs, "book_source_type");
      if (i3 >= 0 && !rs.isColumnNull(i3)) {
        m.bookSourceType = rs.getLong(i3);
      }
      const i4: number = BookSourceDaoImpl.idx(rs, "book_url_pattern");
      if (i4 >= 0 && !rs.isColumnNull(i4)) {
        m.bookUrlPattern = rs.getString(i4);
      }
      const i5: number = BookSourceDaoImpl.idx(rs, "custom_order");
      if (i5 >= 0 && !rs.isColumnNull(i5)) {
        m.customOrder = rs.getLong(i5);
      }
      const i6: number = BookSourceDaoImpl.idx(rs, "enabled");
      if (i6 >= 0 && !rs.isColumnNull(i6)) {
        m.enabled = rs.getLong(i6) !== 0;
      }
      const i7: number = BookSourceDaoImpl.idx(rs, "enabled_explore");
      if (i7 >= 0 && !rs.isColumnNull(i7)) {
        m.enabledExplore = rs.getLong(i7) !== 0;
      }
      const i8: number = BookSourceDaoImpl.idx(rs, "js_lib");
      if (i8 >= 0 && !rs.isColumnNull(i8)) {
        m.jsLib = rs.getString(i8);
      }
      const i9: number = BookSourceDaoImpl.idx(rs, "enabled_cookie_jar");
      if (i9 >= 0 && !rs.isColumnNull(i9)) {
        m.enabledCookieJar = rs.getLong(i9) !== 0;
      }
      const i10: number = BookSourceDaoImpl.idx(rs, "concurrent_rate");
      if (i10 >= 0 && !rs.isColumnNull(i10)) {
        m.concurrentRate = rs.getString(i10);
      }
      const i11: number = BookSourceDaoImpl.idx(rs, "header");
      if (i11 >= 0 && !rs.isColumnNull(i11)) {
        m.header = rs.getString(i11);
      }
      const i12: number = BookSourceDaoImpl.idx(rs, "login_url");
      if (i12 >= 0 && !rs.isColumnNull(i12)) {
        m.loginUrl = rs.getString(i12);
      }
      const i13: number = BookSourceDaoImpl.idx(rs, "login_ui");
      if (i13 >= 0 && !rs.isColumnNull(i13)) {
        m.loginUi = rs.getString(i13);
      }
      const i14: number = BookSourceDaoImpl.idx(rs, "login_check_js");
      if (i14 >= 0 && !rs.isColumnNull(i14)) {
        m.loginCheckJs = rs.getString(i14);
      }
      const i15: number = BookSourceDaoImpl.idx(rs, "cover_decode_js");
      if (i15 >= 0 && !rs.isColumnNull(i15)) {
        m.coverDecodeJs = rs.getString(i15);
      }
      const i16: number = BookSourceDaoImpl.idx(rs, "book_source_comment");
      if (i16 >= 0 && !rs.isColumnNull(i16)) {
        m.bookSourceComment = rs.getString(i16);
      }
      const i17: number = BookSourceDaoImpl.idx(rs, "variable_comment");
      if (i17 >= 0 && !rs.isColumnNull(i17)) {
        m.variableComment = rs.getString(i17);
      }
      const i18: number = BookSourceDaoImpl.idx(rs, "last_update_time");
      if (i18 >= 0 && !rs.isColumnNull(i18)) {
        m.lastUpdateTime = rs.getLong(i18);
      }
      const i19: number = BookSourceDaoImpl.idx(rs, "respond_time");
      if (i19 >= 0 && !rs.isColumnNull(i19)) {
        m.respondTime = rs.getLong(i19);
      }
      const i20: number = BookSourceDaoImpl.idx(rs, "weight");
      if (i20 >= 0 && !rs.isColumnNull(i20)) {
        m.weight = rs.getLong(i20);
      }
      const i21: number = BookSourceDaoImpl.idx(rs, "explore_url");
      if (i21 >= 0 && !rs.isColumnNull(i21)) {
        m.exploreUrl = rs.getString(i21);
      }
      const i22: number = BookSourceDaoImpl.idx(rs, "explore_screen");
      if (i22 >= 0 && !rs.isColumnNull(i22)) {
        m.exploreScreen = rs.getString(i22);
      }
      const i23: number = BookSourceDaoImpl.idx(rs, "rule_explore");
      if (i23 >= 0 && !rs.isColumnNull(i23)) {
        m.ruleExplore = ExploreRule.parse(rs.getString(i23));
      }
      const i24: number = BookSourceDaoImpl.idx(rs, "search_url");
      if (i24 >= 0 && !rs.isColumnNull(i24)) {
        m.searchUrl = rs.getString(i24);
      }
      const i25: number = BookSourceDaoImpl.idx(rs, "rule_search");
      if (i25 >= 0 && !rs.isColumnNull(i25)) {
        m.ruleSearch = SearchRule.parse(rs.getString(i25));
      }
      const i26: number = BookSourceDaoImpl.idx(rs, "rule_book_info");
      if (i26 >= 0 && !rs.isColumnNull(i26)) {
        m.ruleBookInfo = BookInfoRule.parse(rs.getString(i26));
      }
      const i27: number = BookSourceDaoImpl.idx(rs, "rule_toc");
      if (i27 >= 0 && !rs.isColumnNull(i27)) {
        m.ruleToc = TocRule.parse(rs.getString(i27));
      }
      const i28: number = BookSourceDaoImpl.idx(rs, "rule_content");
      if (i28 >= 0 && !rs.isColumnNull(i28)) {
        m.ruleContent = ContentRule.parse(rs.getString(i28));
      }
      const i29: number = BookSourceDaoImpl.idx(rs, "rule_review");
      if (i29 >= 0 && !rs.isColumnNull(i29)) {
        m.ruleReview = ReviewRule.parse(rs.getString(i29));
      }
      const i30: number = BookSourceDaoImpl.idx(rs, "event_listener");
      if (i30 >= 0 && !rs.isColumnNull(i30)) {
        m.eventListener = rs.getLong(i30) !== 0;
      }
      const i31: number = BookSourceDaoImpl.idx(rs, "custom_button");
      if (i31 >= 0 && !rs.isColumnNull(i31)) {
        m.customButton = rs.getLong(i31) !== 0;
      }
      const i32: number = BookSourceDaoImpl.idx(rs, "homepage_modules");
      if (i32 >= 0 && !rs.isColumnNull(i32)) {
        m.homepageModules = rs.getString(i32);
      }
      return m;
    }
    if (entity === "BookSourcePart") {
      const m: BookSourcePart = new BookSourcePart();
      const i0: number = BookSourceDaoImpl.idxAny(rs, "book_source_url", "bookSourceUrl");
      if (i0 >= 0 && !rs.isColumnNull(i0)) {
        m.bookSourceUrl = rs.getString(i0);
      }
      const i1: number = BookSourceDaoImpl.idxAny(rs, "book_source_name", "bookSourceName");
      if (i1 >= 0 && !rs.isColumnNull(i1)) {
        m.bookSourceName = rs.getString(i1);
      }
      const i2: number = BookSourceDaoImpl.idxAny(rs, "book_source_group", "bookSourceGroup");
      if (i2 >= 0 && !rs.isColumnNull(i2)) {
        m.bookSourceGroup = rs.getString(i2);
      }
      const i3: number = BookSourceDaoImpl.idxAny(rs, "custom_order", "customOrder");
      if (i3 >= 0 && !rs.isColumnNull(i3)) {
        m.customOrder = rs.getLong(i3);
      }
      const i4: number = BookSourceDaoImpl.idx(rs, "enabled");
      if (i4 >= 0 && !rs.isColumnNull(i4)) {
        m.enabled = rs.getLong(i4) !== 0;
      }
      const i5: number = BookSourceDaoImpl.idxAny(rs, "enabled_explore", "enabledExplore");
      if (i5 >= 0 && !rs.isColumnNull(i5)) {
        m.enabledExplore = rs.getLong(i5) !== 0;
      }
      const i6: number = BookSourceDaoImpl.idx(rs, "hasLoginUrl");
      if (i6 >= 0 && !rs.isColumnNull(i6)) {
        m.hasLoginUrl = rs.getLong(i6) !== 0;
      }
      const i7: number = BookSourceDaoImpl.idxAny(rs, "last_update_time", "lastUpdateTime");
      if (i7 >= 0 && !rs.isColumnNull(i7)) {
        m.lastUpdateTime = rs.getLong(i7);
      }
      const i8: number = BookSourceDaoImpl.idxAny(rs, "respond_time", "respondTime");
      if (i8 >= 0 && !rs.isColumnNull(i8)) {
        m.respondTime = rs.getLong(i8);
      }
      const i9: number = BookSourceDaoImpl.idx(rs, "weight");
      if (i9 >= 0 && !rs.isColumnNull(i9)) {
        m.weight = rs.getLong(i9);
      }
      const i10: number = BookSourceDaoImpl.idx(rs, "hasExploreUrl");
      if (i10 >= 0 && !rs.isColumnNull(i10)) {
        m.hasExploreUrl = rs.getLong(i10) !== 0;
      }
      return m;
    }
    throw new Error("未知实体: " + entity);
  }

  private static idx(rs: relationalStore.ResultSet, column: string): number {
    try {
      return rs.getColumnIndex(column);
    } catch (err) {
      return -1;
    }
  }

  /** 先按历史表列名（snake_case）找，找不到再按上游列名（视图 / 别名）找 */
  private static idxAny(rs: relationalStore.ResultSet, primary: string, fallback: string): number {
    const primaryIndex: number = BookSourceDaoImpl.idx(rs, primary);
    return primaryIndex >= 0 ? primaryIndex : BookSourceDaoImpl.idx(rs, fallback);
  }

  /** BookSource → 全列绑定值（boolean 落 1/0） */
  private static valuesBookSource(m: BookSource): relationalStore.ValueType[] {
    return [m.bookSourceUrl, m.bookSourceName, m.bookSourceGroup, m.bookSourceType, m.bookUrlPattern, m.customOrder, m.enabled ? 1 : 0, m.enabledExplore ? 1 : 0, m.jsLib, m.enabledCookieJar ? 1 : 0, m.concurrentRate, m.header, m.loginUrl, m.loginUi, m.loginCheckJs, m.coverDecodeJs, m.bookSourceComment, m.variableComment, m.lastUpdateTime, m.respondTime, m.weight, m.exploreUrl, m.exploreScreen, m.ruleExplore === null ? null : ExploreRule.toJson(m.ruleExplore), m.searchUrl, m.ruleSearch === null ? null : SearchRule.toJson(m.ruleSearch), m.ruleBookInfo === null ? null : BookInfoRule.toJson(m.ruleBookInfo), m.ruleToc === null ? null : TocRule.toJson(m.ruleToc), m.ruleContent === null ? null : ContentRule.toJson(m.ruleContent), m.ruleReview === null ? null : ReviewRule.toJson(m.ruleReview), m.eventListener ? 1 : 0, m.customButton ? 1 : 0, m.homepageModules];
  }

  /** BookSource → UPDATE 的 SET 列（主键之外）+ WHERE 主键 */
  private static setValuesBookSource(m: BookSource): relationalStore.ValueType[] {
    return [m.bookSourceName, m.bookSourceGroup, m.bookSourceType, m.bookUrlPattern, m.customOrder, m.enabled ? 1 : 0, m.enabledExplore ? 1 : 0, m.jsLib, m.enabledCookieJar ? 1 : 0, m.concurrentRate, m.header, m.loginUrl, m.loginUi, m.loginCheckJs, m.coverDecodeJs, m.bookSourceComment, m.variableComment, m.lastUpdateTime, m.respondTime, m.weight, m.exploreUrl, m.exploreScreen, m.ruleExplore === null ? null : ExploreRule.toJson(m.ruleExplore), m.searchUrl, m.ruleSearch === null ? null : SearchRule.toJson(m.ruleSearch), m.ruleBookInfo === null ? null : BookInfoRule.toJson(m.ruleBookInfo), m.ruleToc === null ? null : TocRule.toJson(m.ruleToc), m.ruleContent === null ? null : ContentRule.toJson(m.ruleContent), m.ruleReview === null ? null : ReviewRule.toJson(m.ruleReview), m.eventListener ? 1 : 0, m.customButton ? 1 : 0, m.homepageModules, m.bookSourceUrl];
  }

  /** BookSource → DELETE 的主键绑定值 */
  private static pkValuesBookSource(m: BookSource): relationalStore.ValueType[] {
    return [m.bookSourceUrl];
  }

  /** 事务失败后的回滚：回滚本身再失败时只记日志，不掩盖原始异常 */
  private rollbackQuietly(): void {
    try {
      this.store.rollBack();
    } catch (rollbackErr) {
      Logger.error('BookSourceDaoImpl rollback failed: ' + (rollbackErr as Error).message);
    }
  }

  /** 上游 dealGroups：按 AppPattern.splitGroupRegex = [,;，；] 切分、trim、丢空、去重，再按中文排序 */
  private static sortedGroups(list: string[]): string[] {
    const set: Set<string> = new Set<string>();
    for (const raw of list) {
      const parts: string[] = raw.split(/[,;，；]/);
      for (const part of parts) {
        const token: string = part.trim();
        if (token.length > 0) {
          set.add(token);
        }
      }
    }
    const out: string[] = Array.from(set);
    out.sort((a: string, b: string): number => a.localeCompare(b, 'zh-Hans-CN'));
    return out;
  }
}
