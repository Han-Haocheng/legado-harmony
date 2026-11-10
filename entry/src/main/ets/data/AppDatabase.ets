import { common } from '@kit.AbilityKit';
import { relationalStore } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';
import { Constants } from '../common/Constants';
import { Logger } from '../utils/AppLog';
import { BookType } from '../constant/BookType';

/**
 * books 建表语句。列与上游 Book.kt 主构造逐项对应（camelCase → snake_case），
 * 末尾两列（origin_type / cover_path）是鸿蒙端 1.0 的历史列，只用于老库回填，新代码不再读写。
 * upstream 的 group / order 因为与 SQL 关键字冲突，沿用 group_id / order_num。
 */
const SQL_CREATE_BOOKS: string = `CREATE TABLE IF NOT EXISTS books(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  book_url TEXT NOT NULL DEFAULT '' UNIQUE,
  toc_url TEXT NOT NULL DEFAULT '',
  origin TEXT NOT NULL DEFAULT 'loc_book',
  origin_name TEXT NOT NULL DEFAULT '',
  name TEXT NOT NULL DEFAULT '',
  author TEXT NOT NULL DEFAULT '',
  kind TEXT,
  custom_tag TEXT,
  cover_url TEXT,
  custom_cover_url TEXT,
  intro TEXT,
  custom_intro TEXT,
  remark TEXT,
  charset TEXT,
  type INTEGER NOT NULL DEFAULT 0,
  group_id INTEGER NOT NULL DEFAULT 0,
  is_private INTEGER NOT NULL DEFAULT 0,
  latest_chapter_title TEXT,
  latest_chapter_time INTEGER NOT NULL DEFAULT 0,
  last_check_time INTEGER NOT NULL DEFAULT 0,
  last_check_count INTEGER NOT NULL DEFAULT 0,
  total_chapter_num INTEGER NOT NULL DEFAULT 0,
  dur_chapter_title TEXT,
  dur_chapter_index INTEGER NOT NULL DEFAULT 0,
  dur_chapter_pos REAL NOT NULL DEFAULT 0,
  dur_chapter_time INTEGER NOT NULL DEFAULT 0,
  word_count TEXT,
  can_update INTEGER NOT NULL DEFAULT 1,
  disable_read_record INTEGER NOT NULL DEFAULT 0,
  order_num INTEGER NOT NULL DEFAULT 0,
  origin_order INTEGER NOT NULL DEFAULT 0,
  variable TEXT,
  read_config TEXT,
  sync_time INTEGER NOT NULL DEFAULT 0,
  list_intro TEXT,
  add_time INTEGER,
  read_time INTEGER DEFAULT 0,
  origin_type INTEGER,
  cover_path TEXT)`;

/** 老库回填用：上游本地文本书类型 = BookType.text | BookType.local */
const LOCAL_BOOK_TYPE: number = BookType.text | BookType.local;

const SQL_CREATE_TXT_TOC_RULES: string = `CREATE TABLE IF NOT EXISTS txt_toc_rules(
  id INTEGER PRIMARY KEY,
  name TEXT,
  chapter_rule TEXT,
  volume_rule TEXT,
  example TEXT,
  serial_number INTEGER,
  enable INTEGER)`;

const SQL_CREATE_BOOK_GROUPS: string = `CREATE TABLE IF NOT EXISTS book_groups(
  group_id INTEGER PRIMARY KEY AUTOINCREMENT,
  group_name TEXT,
  cover TEXT,
  sort_order INTEGER,
  enable_refresh INTEGER,
  show INTEGER,
  book_sort INTEGER,
  is_private INTEGER)`;

const SQL_CREATE_BOOKMARKS: string = `CREATE TABLE IF NOT EXISTS bookmarks(
  time INTEGER PRIMARY KEY,
  book_name TEXT,
  book_author TEXT,
  book_url TEXT,
  chapter_index INTEGER,
  chapter_pos INTEGER,
  chapter_name TEXT,
  book_text TEXT,
  content TEXT)`;

/**
 * book_markings 建表语句。划线/笔记是本端新增能力，列名 snake_case，
 * 字段与上游 data/entities/BookMarking.kt 对应：time 为主键（创建时间毫秒），
 * bookText / content / note 平铺存储（锚点与样式序列化留待真正的文本划线上线时再评估）。
 * 新表（不是老库补列），CREATE TABLE IF NOT EXISTS 每次 init 幂等执行即可，不需要 guarded ALTER。
 */
const SQL_CREATE_BOOK_MARKINGS: string = `CREATE TABLE IF NOT EXISTS book_markings(
  time INTEGER PRIMARY KEY,
  book_name TEXT,
  book_author TEXT,
  book_url TEXT,
  chapter_index INTEGER,
  chapter_pos INTEGER,
  chapter_name TEXT,
  book_text TEXT,
  content TEXT,
  note TEXT)`;

const SQL_CREATE_BOOK_MARKINGS_INDEX: string =
  'CREATE INDEX IF NOT EXISTS idx_book_markings_book ON book_markings(book_url, chapter_index)';

/**
 * book_sources 建表语句。列与 data/entities/BookSource.ets 的 33 个持久化字段逐项对应
 * （camelCase → snake_case，主键 book_source_url 等价上游 @PrimaryKey）；
 * 六个规则列（rule_explore / rule_search / rule_book_info / rule_toc / rule_content / rule_review）
 * 存规则子实体的 JSON 字符串，对应上游 Room 的 TypeConverters 落库形态。
 * 新表（不是老库补列），CREATE TABLE IF NOT EXISTS 每次 init 幂等执行即可，不需要 guarded ALTER。
 */
const SQL_CREATE_BOOK_SOURCES: string = `CREATE TABLE IF NOT EXISTS book_sources(
  book_source_url TEXT PRIMARY KEY,
  book_source_name TEXT NOT NULL DEFAULT '',
  book_source_group TEXT,
  book_source_type INTEGER NOT NULL DEFAULT 0,
  book_url_pattern TEXT,
  custom_order INTEGER NOT NULL DEFAULT 0,
  enabled INTEGER NOT NULL DEFAULT 1,
  enabled_explore INTEGER NOT NULL DEFAULT 1,
  js_lib TEXT,
  enabled_cookie_jar INTEGER DEFAULT 1,
  concurrent_rate TEXT,
  header TEXT,
  login_url TEXT,
  login_ui TEXT,
  login_check_js TEXT,
  cover_decode_js TEXT,
  book_source_comment TEXT,
  variable_comment TEXT,
  last_update_time INTEGER NOT NULL DEFAULT 0,
  respond_time INTEGER NOT NULL DEFAULT 180000,
  weight INTEGER NOT NULL DEFAULT 0,
  explore_url TEXT,
  explore_screen TEXT,
  rule_explore TEXT,
  search_url TEXT,
  rule_search TEXT,
  rule_book_info TEXT,
  rule_toc TEXT,
  rule_content TEXT,
  rule_review TEXT,
  event_listener INTEGER NOT NULL DEFAULT 0,
  custom_button INTEGER NOT NULL DEFAULT 0,
  homepage_modules TEXT)`;

const SQL_CREATE_REPLACE_RULES: string = `CREATE TABLE IF NOT EXISTS replace_rules(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT,
  rule_group TEXT,
  pattern TEXT,
  replacement TEXT,
  scope TEXT,
  scope_title INTEGER,
  scope_content INTEGER,
  exclude_scope TEXT,
  is_enabled INTEGER,
  is_regex INTEGER,
  timeout_millisecond INTEGER,
  sort_order INTEGER)`;

/**
 * chapters 建表语句。列与上游 data/entities/BookChapter.kt 主构造逐项对应（camelCase → snake_case），
 * 两个改名：`end` 是 SQLite 关键字 -> chapter_end（`start` 对称改成 chapter_start）；
 * end_pos 是鸿蒙端 1.0 的历史列（上游用 end），只给已落库的 TXT 偏移用，新代码不再写入。
 */
const SQL_CREATE_CHAPTERS: string = `CREATE TABLE IF NOT EXISTS chapters(
  book_url TEXT,
  chapter_index INTEGER,
  title TEXT,
  url TEXT,
  end_pos INTEGER,
  is_volume INTEGER NOT NULL DEFAULT 0,
  toc_level INTEGER NOT NULL DEFAULT 0,
  base_url TEXT NOT NULL DEFAULT '',
  is_vip INTEGER NOT NULL DEFAULT 0,
  is_pay INTEGER NOT NULL DEFAULT 0,
  resource_url TEXT,
  tag TEXT,
  word_count TEXT,
  chapter_start INTEGER,
  chapter_end INTEGER,
  start_fragment_id TEXT,
  end_fragment_id TEXT,
  variable TEXT,
  review_img TEXT,
  PRIMARY KEY(book_url, chapter_index))`;

/**
 * RDB 单例持有者。AppModule.init 中调用一次 init，之后用 getStore 取库。
 */
export class AppDatabase {
  private static store: relationalStore.RdbStore | null = null;

  static async init(context: common.UIAbilityContext): Promise<void> {
    if (AppDatabase.store !== null) {
      return;
    }
    try {
      const config: relationalStore.StoreConfig = {
        name: Constants.DB_NAME,
        securityLevel: relationalStore.SecurityLevel.S1
      };
      const store: relationalStore.RdbStore = await AppDatabase.openStore(context, config);
      await store.executeSql(SQL_CREATE_BOOKS);
      await store.executeSql(SQL_CREATE_CHAPTERS);
      await store.executeSql(SQL_CREATE_REPLACE_RULES);
      await store.executeSql(SQL_CREATE_BOOKMARKS);
      await store.executeSql(SQL_CREATE_BOOK_MARKINGS);
      await store.executeSql(SQL_CREATE_BOOK_MARKINGS_INDEX);
      await store.executeSql(SQL_CREATE_BOOK_SOURCES);
      await store.executeSql(SQL_CREATE_BOOK_GROUPS);
      await store.executeSql(SQL_CREATE_TXT_TOC_RULES);
      // 老库补列：SQLite 没有 ADD COLUMN IF NOT EXISTS，重复执行会抛错，忽略即可
      await AppDatabase.tryAlter(store, 'ALTER TABLE books ADD COLUMN read_time INTEGER DEFAULT 0');
      // books 补齐上游 Book.kt 主构造字段（1.0 只有 15 列）
      await AppDatabase.tryAlter(store, "ALTER TABLE books ADD COLUMN toc_url TEXT NOT NULL DEFAULT ''");
      await AppDatabase.tryAlter(store, "ALTER TABLE books ADD COLUMN origin TEXT NOT NULL DEFAULT 'loc_book'");
      await AppDatabase.tryAlter(store, "ALTER TABLE books ADD COLUMN origin_name TEXT NOT NULL DEFAULT ''");
      await AppDatabase.tryAlter(store, 'ALTER TABLE books ADD COLUMN kind TEXT');
      await AppDatabase.tryAlter(store, 'ALTER TABLE books ADD COLUMN custom_tag TEXT');
      await AppDatabase.tryAlter(store, 'ALTER TABLE books ADD COLUMN cover_url TEXT');
      await AppDatabase.tryAlter(store, 'ALTER TABLE books ADD COLUMN custom_cover_url TEXT');
      await AppDatabase.tryAlter(store, 'ALTER TABLE books ADD COLUMN intro TEXT');
      await AppDatabase.tryAlter(store, 'ALTER TABLE books ADD COLUMN custom_intro TEXT');
      await AppDatabase.tryAlter(store, 'ALTER TABLE books ADD COLUMN remark TEXT');
      await AppDatabase.tryAlter(store, 'ALTER TABLE books ADD COLUMN charset TEXT');
      await AppDatabase.tryAlter(store, 'ALTER TABLE books ADD COLUMN type INTEGER NOT NULL DEFAULT 0');
      await AppDatabase.tryAlter(store, 'ALTER TABLE books ADD COLUMN is_private INTEGER NOT NULL DEFAULT 0');
      await AppDatabase.tryAlter(store, 'ALTER TABLE books ADD COLUMN latest_chapter_time INTEGER NOT NULL DEFAULT 0');
      await AppDatabase.tryAlter(store, 'ALTER TABLE books ADD COLUMN last_check_time INTEGER NOT NULL DEFAULT 0');
      await AppDatabase.tryAlter(store, 'ALTER TABLE books ADD COLUMN last_check_count INTEGER NOT NULL DEFAULT 0');
      await AppDatabase.tryAlter(store, 'ALTER TABLE books ADD COLUMN dur_chapter_title TEXT');
      await AppDatabase.tryAlter(store, 'ALTER TABLE books ADD COLUMN word_count TEXT');
      await AppDatabase.tryAlter(store, 'ALTER TABLE books ADD COLUMN can_update INTEGER NOT NULL DEFAULT 1');
      await AppDatabase.tryAlter(store, 'ALTER TABLE books ADD COLUMN disable_read_record INTEGER NOT NULL DEFAULT 0');
      await AppDatabase.tryAlter(store, 'ALTER TABLE books ADD COLUMN origin_order INTEGER NOT NULL DEFAULT 0');
      await AppDatabase.tryAlter(store, 'ALTER TABLE books ADD COLUMN variable TEXT');
      await AppDatabase.tryAlter(store, 'ALTER TABLE books ADD COLUMN read_config TEXT');
      await AppDatabase.tryAlter(store, 'ALTER TABLE books ADD COLUMN sync_time INTEGER NOT NULL DEFAULT 0');
      await AppDatabase.tryAlter(store, 'ALTER TABLE books ADD COLUMN list_intro TEXT');
      // 1.0 数据回填（幂等）：本地书 type 补上 text|local 位；封面从历史 cover_path 搬过来
      await AppDatabase.tryAlter(store, 'UPDATE books SET type = ' + LOCAL_BOOK_TYPE.toString() +
        ' WHERE type = 0 OR type IS NULL');
      await AppDatabase.tryAlter(store, "UPDATE books SET cover_url = cover_path " +
        "WHERE (cover_url IS NULL OR cover_url = '') AND cover_path IS NOT NULL AND cover_path <> ''");
      // chapters 补齐上游 BookChapter.kt 主构造字段（1.0 只有 5 列）
      await AppDatabase.tryAlter(store, 'ALTER TABLE chapters ADD COLUMN is_volume INTEGER NOT NULL DEFAULT 0');
      await AppDatabase.tryAlter(store, 'ALTER TABLE chapters ADD COLUMN toc_level INTEGER NOT NULL DEFAULT 0');
      await AppDatabase.tryAlter(store, "ALTER TABLE chapters ADD COLUMN base_url TEXT NOT NULL DEFAULT ''");
      await AppDatabase.tryAlter(store, 'ALTER TABLE chapters ADD COLUMN is_vip INTEGER NOT NULL DEFAULT 0');
      await AppDatabase.tryAlter(store, 'ALTER TABLE chapters ADD COLUMN is_pay INTEGER NOT NULL DEFAULT 0');
      await AppDatabase.tryAlter(store, 'ALTER TABLE chapters ADD COLUMN resource_url TEXT');
      await AppDatabase.tryAlter(store, 'ALTER TABLE chapters ADD COLUMN tag TEXT');
      await AppDatabase.tryAlter(store, 'ALTER TABLE chapters ADD COLUMN word_count TEXT');
      await AppDatabase.tryAlter(store, 'ALTER TABLE chapters ADD COLUMN chapter_start INTEGER');
      await AppDatabase.tryAlter(store, 'ALTER TABLE chapters ADD COLUMN chapter_end INTEGER');
      await AppDatabase.tryAlter(store, 'ALTER TABLE chapters ADD COLUMN start_fragment_id TEXT');
      await AppDatabase.tryAlter(store, 'ALTER TABLE chapters ADD COLUMN end_fragment_id TEXT');
      await AppDatabase.tryAlter(store, 'ALTER TABLE chapters ADD COLUMN variable TEXT');
      await AppDatabase.tryAlter(store, 'ALTER TABLE chapters ADD COLUMN review_img TEXT');
      // txt_toc_rules 字段名对齐上游（rule -> chapter_rule），并补 volume_rule / example
      await AppDatabase.tryAlter(store, 'ALTER TABLE txt_toc_rules RENAME COLUMN rule TO chapter_rule');
      await AppDatabase.tryAlter(store, 'ALTER TABLE txt_toc_rules ADD COLUMN volume_rule TEXT');
      await AppDatabase.tryAlter(store, 'ALTER TABLE txt_toc_rules ADD COLUMN example TEXT');
      // book_groups 补齐上游字段
      await AppDatabase.tryAlter(store, 'ALTER TABLE book_groups ADD COLUMN cover TEXT');
      await AppDatabase.tryAlter(store, 'ALTER TABLE book_groups ADD COLUMN enable_refresh INTEGER DEFAULT 1');
      await AppDatabase.tryAlter(store, 'ALTER TABLE book_groups ADD COLUMN show INTEGER DEFAULT 1');
      await AppDatabase.tryAlter(store, 'ALTER TABLE book_groups ADD COLUMN book_sort INTEGER DEFAULT -1');
      await AppDatabase.tryAlter(store, 'ALTER TABLE book_groups ADD COLUMN is_private INTEGER DEFAULT 0');
      if (store.version !== Constants.DB_VERSION) {
        store.version = Constants.DB_VERSION;
      }
      AppDatabase.store = store;
      Logger.info('AppDatabase init success, version=' + store.version);
    } catch (err) {
      Logger.error('AppDatabase init failed: ' + (err as Error).message);
      throw err as Error;
    }
  }

  /**
   * 打开数据库。若已有库文件是用不同 StoreConfig 创建的（错误码 14800017，
   * 典型场景：同 bundleName 的其他构建先装过），旧库对本应用不可读，
   * 删除后重建；其他错误照常抛出。
   */
  private static async openStore(context: common.UIAbilityContext,
    config: relationalStore.StoreConfig): Promise<relationalStore.RdbStore> {
    try {
      return await relationalStore.getRdbStore(context, config);
    } catch (err) {
      const code: number = (err as BusinessError).code;
      if (code !== 14800017) {
        throw err as Error;
      }
      Logger.warn('RdbStore config changed (14800017), recreating: ' + config.name);
      await relationalStore.deleteRdbStore(context, config);
      return await relationalStore.getRdbStore(context, config);
    }
  }

  /** 执行补列/改名语句，已生效时忽略错误 */
  private static async tryAlter(store: relationalStore.RdbStore, sql: string): Promise<void> {
    try {
      await store.executeSql(sql);
    } catch (err) {
      Logger.info('迁移已生效，跳过: ' + sql);
    }
  }

  static getStore(): relationalStore.RdbStore {
    if (AppDatabase.store === null) {
      throw new Error('AppDatabase not initialized');
    }
    return AppDatabase.store;
  }
}
