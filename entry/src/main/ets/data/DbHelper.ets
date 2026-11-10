import { common } from '@kit.AbilityKit';
import { relationalStore } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';
import { Constants } from '../common/Constants';
import { Logger } from '../common/Logger';

const SQL_CREATE_BOOKS: string = `CREATE TABLE IF NOT EXISTS books(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT,
  author TEXT,
  book_url TEXT UNIQUE,
  origin_type INTEGER,
  cover_path TEXT,
  latest_chapter_title TEXT,
  total_chapter_num INTEGER,
  dur_chapter_index INTEGER,
  dur_chapter_pos REAL,
  dur_chapter_time INTEGER,
  add_time INTEGER,
  group_id INTEGER,
  order_num INTEGER)`;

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

const SQL_CREATE_CHAPTERS: string = `CREATE TABLE IF NOT EXISTS chapters(
  book_url TEXT,
  chapter_index INTEGER,
  title TEXT,
  url TEXT,
  end_pos INTEGER,
  PRIMARY KEY(book_url, chapter_index))`;

/**
 * RDB 单例持有者。AppServices.init 中调用一次 init，之后用 getStore 取库。
 */
export class DbHelper {
  private static store: relationalStore.RdbStore | null = null;

  static async init(context: common.UIAbilityContext): Promise<void> {
    if (DbHelper.store !== null) {
      return;
    }
    try {
      const config: relationalStore.StoreConfig = {
        name: Constants.DB_NAME,
        securityLevel: relationalStore.SecurityLevel.S1
      };
      const store: relationalStore.RdbStore = await DbHelper.openStore(context, config);
      await store.executeSql(SQL_CREATE_BOOKS);
      await store.executeSql(SQL_CREATE_CHAPTERS);
      await store.executeSql(SQL_CREATE_REPLACE_RULES);
      await store.executeSql(SQL_CREATE_BOOKMARKS);
      await store.executeSql(SQL_CREATE_BOOK_GROUPS);
      await store.executeSql(SQL_CREATE_TXT_TOC_RULES);
      // 老库补列：SQLite 没有 ADD COLUMN IF NOT EXISTS，重复执行会抛错，忽略即可
      await DbHelper.tryAlter(store, 'ALTER TABLE books ADD COLUMN read_time INTEGER DEFAULT 0');
      // txt_toc_rules 字段名对齐上游（rule -> chapter_rule），并补 volume_rule / example
      await DbHelper.tryAlter(store, 'ALTER TABLE txt_toc_rules RENAME COLUMN rule TO chapter_rule');
      await DbHelper.tryAlter(store, 'ALTER TABLE txt_toc_rules ADD COLUMN volume_rule TEXT');
      await DbHelper.tryAlter(store, 'ALTER TABLE txt_toc_rules ADD COLUMN example TEXT');
      // book_groups 补齐上游字段
      await DbHelper.tryAlter(store, 'ALTER TABLE book_groups ADD COLUMN cover TEXT');
      await DbHelper.tryAlter(store, 'ALTER TABLE book_groups ADD COLUMN enable_refresh INTEGER DEFAULT 1');
      await DbHelper.tryAlter(store, 'ALTER TABLE book_groups ADD COLUMN show INTEGER DEFAULT 1');
      await DbHelper.tryAlter(store, 'ALTER TABLE book_groups ADD COLUMN book_sort INTEGER DEFAULT -1');
      await DbHelper.tryAlter(store, 'ALTER TABLE book_groups ADD COLUMN is_private INTEGER DEFAULT 0');
      if (store.version !== Constants.DB_VERSION) {
        store.version = Constants.DB_VERSION;
      }
      DbHelper.store = store;
      Logger.info('DbHelper init success, version=' + store.version);
    } catch (err) {
      Logger.error('DbHelper init failed: ' + (err as Error).message);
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
    if (DbHelper.store === null) {
      throw new Error('DbHelper not initialized');
    }
    return DbHelper.store;
  }
}
