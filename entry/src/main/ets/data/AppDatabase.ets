import { common } from '@kit.AbilityKit';
import { relationalStore } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';
import { Constants } from '../common/Constants';
import { Logger } from '../utils/AppLog';
import { BookType } from '../constant/BookType';
import { TABLES, VIEWS, SCHEMA_VERSION } from './AppDatabaseSchema';
import { BookMarkingMigration } from './BookMarkingMigration';
import { assertUpgradeable } from './DatabaseMigrations';

export { SCHEMA_VERSION, TABLES } from './AppDatabaseSchema';

/** 反引号：SQL 标识符引用符，避免在正则/字符串里写裸字符 */
const BACKTICK: string = '\u0060';

/** 老库回填用：上游本地文本书类型 = BookType.text | BookType.local */
const LOCAL_BOOK_TYPE: number = BookType.text | BookType.local;

/**
 * 1.0 历史表（books / chapters / txt_toc_rules / book_groups）的补列与改名清单。
 *
 * SQLite 没有 ADD COLUMN IF NOT EXISTS，重复执行必然报错，这里靠 tryAlter 吞掉「已生效」的错误，
 * 保持幂等。列名与上游的差异（group→group_id、order→order_num、end→chapter_end 等）是为了兼容
 * 1.0 已落库的数据；新表一律照抄上游 camelCase（见 AppDatabaseSchema.ets 的说明）。
 * 新表不需要登记在这里：非 legacy 表由 syncColumns 按 createSql 自动比对补列。
 */
const LEGACY_MIGRATIONS: string[] = [
  'ALTER TABLE books ADD COLUMN read_time INTEGER DEFAULT 0',
  "ALTER TABLE books ADD COLUMN toc_url TEXT NOT NULL DEFAULT ''",
  "ALTER TABLE books ADD COLUMN origin TEXT NOT NULL DEFAULT 'loc_book'",
  "ALTER TABLE books ADD COLUMN origin_name TEXT NOT NULL DEFAULT ''",
  'ALTER TABLE books ADD COLUMN kind TEXT',
  'ALTER TABLE books ADD COLUMN custom_tag TEXT',
  'ALTER TABLE books ADD COLUMN cover_url TEXT',
  'ALTER TABLE books ADD COLUMN custom_cover_url TEXT',
  'ALTER TABLE books ADD COLUMN intro TEXT',
  'ALTER TABLE books ADD COLUMN custom_intro TEXT',
  'ALTER TABLE books ADD COLUMN remark TEXT',
  'ALTER TABLE books ADD COLUMN charset TEXT',
  'ALTER TABLE books ADD COLUMN type INTEGER NOT NULL DEFAULT 0',
  'ALTER TABLE books ADD COLUMN is_private INTEGER NOT NULL DEFAULT 0',
  'ALTER TABLE books ADD COLUMN latest_chapter_time INTEGER NOT NULL DEFAULT 0',
  'ALTER TABLE books ADD COLUMN last_check_time INTEGER NOT NULL DEFAULT 0',
  'ALTER TABLE books ADD COLUMN last_check_count INTEGER NOT NULL DEFAULT 0',
  'ALTER TABLE books ADD COLUMN dur_chapter_title TEXT',
  'ALTER TABLE books ADD COLUMN word_count TEXT',
  'ALTER TABLE books ADD COLUMN can_update INTEGER NOT NULL DEFAULT 1',
  'ALTER TABLE books ADD COLUMN disable_read_record INTEGER NOT NULL DEFAULT 0',
  'ALTER TABLE books ADD COLUMN origin_order INTEGER NOT NULL DEFAULT 0',
  'ALTER TABLE books ADD COLUMN variable TEXT',
  'ALTER TABLE books ADD COLUMN read_config TEXT',
  'ALTER TABLE books ADD COLUMN sync_time INTEGER NOT NULL DEFAULT 0',
  'ALTER TABLE books ADD COLUMN list_intro TEXT',
  'ALTER TABLE chapters ADD COLUMN is_volume INTEGER NOT NULL DEFAULT 0',
  'ALTER TABLE chapters ADD COLUMN toc_level INTEGER NOT NULL DEFAULT 0',
  "ALTER TABLE chapters ADD COLUMN base_url TEXT NOT NULL DEFAULT ''",
  'ALTER TABLE chapters ADD COLUMN is_vip INTEGER NOT NULL DEFAULT 0',
  'ALTER TABLE chapters ADD COLUMN is_pay INTEGER NOT NULL DEFAULT 0',
  'ALTER TABLE chapters ADD COLUMN resource_url TEXT',
  'ALTER TABLE chapters ADD COLUMN tag TEXT',
  'ALTER TABLE chapters ADD COLUMN word_count TEXT',
  'ALTER TABLE chapters ADD COLUMN chapter_start INTEGER',
  'ALTER TABLE chapters ADD COLUMN chapter_end INTEGER',
  'ALTER TABLE chapters ADD COLUMN start_fragment_id TEXT',
  'ALTER TABLE chapters ADD COLUMN end_fragment_id TEXT',
  'ALTER TABLE chapters ADD COLUMN variable TEXT',
  'ALTER TABLE chapters ADD COLUMN review_img TEXT',
  'ALTER TABLE txt_toc_rules RENAME COLUMN rule TO chapter_rule',
  'ALTER TABLE txt_toc_rules ADD COLUMN volume_rule TEXT',
  'ALTER TABLE txt_toc_rules ADD COLUMN example TEXT',
  'ALTER TABLE book_groups ADD COLUMN cover TEXT',
  'ALTER TABLE book_groups ADD COLUMN enable_refresh INTEGER DEFAULT 1',
  'ALTER TABLE book_groups ADD COLUMN show INTEGER DEFAULT 1',
  'ALTER TABLE book_groups ADD COLUMN book_sort INTEGER DEFAULT -1',
  'ALTER TABLE book_groups ADD COLUMN is_private INTEGER DEFAULT 0',
];

/**
 * 1.0 数据回填（幂等）：本地书 type 补上 text|local 位；封面从历史 cover_path 搬过来。
 */
const LEGACY_BACKFILLS: string[] = [
  'UPDATE books SET type = ' + LOCAL_BOOK_TYPE.toString() + ' WHERE type = 0 OR type IS NULL',
  "UPDATE books SET cover_url = cover_path WHERE (cover_url IS NULL OR cover_url = '') AND cover_path IS NOT NULL AND cover_path <> ''"
];

/** 建表语句里解析出来的一列：列名 + 列定义（不含主键等表级约束） */
interface ColumnDef {
  name: string;
  def: string;
}

/**
 * RDB 单例持有者。AppModule.init 中调用一次 init，之后用 getStore 取库。
 *
 * 启动顺序（全部幂等，重复启动只做开销极小的比对）：
 *   1. createSchema      —— 按 AppDatabaseSchema.TABLES 建表、建索引、建视图；
 *   2. runLegacyMigrations —— 跑 1.0 历史表的补列/改名/回填（吞掉「已生效」错误）；
 *   3. syncColumns       —— 非 legacy 表用 PRAGMA table_info 比对，缺列自动 ALTER，
 *                          这是后续跟随上游加列的升级路径，不需要再手写迁移脚本；
 *   4. assertUpgradeable(store.version) —— 版本守卫：**不守卫就会留下「结构旧、版本号新」的库**，
 *      之后所有 schema 校验都会认为它是最新版，后续迁移再也不会执行（运行期丢数据，不是编译错）。
 *      放行口径只有两条：0（新建库）、133（同版）；其它版本先抛错并列出上游未实现的迁移段。
 *   5. 写 store.version = SCHEMA_VERSION（对齐上游 Room version 133）。
 */
export class AppDatabase {
  private static store: relationalStore.RdbStore | null = null;
  /** withTransaction 嵌套深度：>0 时内层直接复用外层事务，不重复 begin */
  private static transactionDepth: number = 0;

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
      // 版本守卫必须在建表/补列之前：老库直接失败，不要先改结构再写版本号（否则结构旧、版本号新）
      assertUpgradeable(store.version);
      await AppDatabase.createSchema(store);
      await AppDatabase.runLegacyMigrations(store);
      await AppDatabase.syncColumns(store);
      // 划线笔记一次性迁移：book_markings（1.0 平铺）→ book_marks（上游 anchorJson/styleJson），幂等
      await BookMarkingMigration.migrate(store);
      if (store.version !== SCHEMA_VERSION) {
        store.version = SCHEMA_VERSION;
      }
      AppDatabase.store = store;
      Logger.info('AppDatabase init success, version=' + store.version + ', tables=' + TABLES.length);
    } catch (err) {
      Logger.error('AppDatabase init failed: ' + (err as Error).message);
      throw err as Error;
    }
  }

  /** 建表 + 索引 + 视图，全部 IF NOT EXISTS 幂等 */
  private static async createSchema(store: relationalStore.RdbStore): Promise<void> {
    for (const table of TABLES) {
      await store.executeSql(table.createSql);
      for (const index of table.indices) {
        await store.executeSql(index);
      }
    }
    for (const view of VIEWS) {
      // 视图定义随 schema 变化，先删后建
      await AppDatabase.tryAlter(store, 'DROP VIEW IF EXISTS ' + AppDatabase.viewName(view));
      await AppDatabase.tryAlter(store, view);
    }
  }

  /** 从 CREATE VIEW 语句里取视图名 */
  private static viewName(sql: string): string {
    const plain: string = sql.split(BACKTICK).join('');
    const m: RegExpMatchArray | null = plain.match(/CREATE\s+VIEW\s+([A-Za-z_][A-Za-z0-9_]*)/i);
    if (m === null) {
      return '';
    }
    return m[1];
  }

  /** 1.0 历史表的补列、改名与数据回填 */
  private static async runLegacyMigrations(store: relationalStore.RdbStore): Promise<void> {
    for (const sql of LEGACY_MIGRATIONS) {
      await AppDatabase.tryAlter(store, sql);
    }
    for (const sql of LEGACY_BACKFILLS) {
      await AppDatabase.tryAlter(store, sql);
    }
  }

  /**
   * 按 createSql 里声明的列，给已存在的非 legacy 表补列。
   * legacy 表列名与上游不同，补齐会造出第二套列名，因此跳过（由 LEGACY_MIGRATIONS 维护）。
   */
  private static async syncColumns(store: relationalStore.RdbStore): Promise<void> {
    for (const table of TABLES) {
      if (table.legacy) {
        continue;
      }
      const defs: ColumnDef[] = AppDatabase.parseColumns(table.createSql);
      if (defs.length === 0) {
        continue;
      }
      const existing: string[] = await AppDatabase.tableColumns(store, table.name);
      if (existing.length === 0) {
        continue;
      }
      for (const def of defs) {
        if (existing.indexOf(def.name) >= 0) {
          continue;
        }
        await AppDatabase.tryAlter(store, 'ALTER TABLE ' + table.name + ' ADD COLUMN ' + def.def);
        Logger.info('AppDatabase 补列: ' + table.name + '.' + def.name);
      }
    }
  }

  /** 读表已有列名（PRAGMA table_info；RDB 不支持时返回空数组，调用方跳过比对） */
  private static async tableColumns(store: relationalStore.RdbStore, table: string): Promise<string[]> {
    const columns: string[] = [];
    let resultSet: relationalStore.ResultSet | null = null;
    try {
      resultSet = await store.querySql('PRAGMA table_info(' + table + ')');
      if (resultSet === null) {
        return columns;
      }
      let index: number = 0;
      try {
        index = resultSet.getColumnIndex('name');
      } catch (err) {
        index = 1;
      }
      while (resultSet.goToNextRow()) {
        columns.push(resultSet.getString(index));
      }
    } catch (err) {
      Logger.warn('PRAGMA table_info 不可用: ' + table + ', ' + (err as Error).message);
      return [];
    } finally {
      if (resultSet !== null) {
        resultSet.close();
      }
    }
    return columns;
  }

  /**
   * 从 CREATE TABLE 语句解析列定义：跳过 PRIMARY KEY / FOREIGN KEY / UNIQUE / CHECK 等表级约束。
   * 逐个补列的 ALTER 不接受 PRIMARY KEY，因此这里只回吐「列名 + 类型 + 空值/默认值」。
   */
  private static parseColumns(createSql: string): ColumnDef[] {
    const defs: ColumnDef[] = [];
    const open: number = createSql.indexOf('(');
    const close: number = createSql.lastIndexOf(')');
    if (open < 0 || close <= open) {
      return defs;
    }
    const body: string = createSql.substring(open + 1, close);
    const parts: string[] = AppDatabase.splitTopLevel(body);
    for (const raw of parts) {
      const item: string = raw.trim();
      if (item.length === 0) {
        continue;
      }
      const upper: string = item.toUpperCase();
      if (upper.startsWith('PRIMARY KEY') || upper.startsWith('FOREIGN KEY')
        || upper.startsWith('UNIQUE') || upper.startsWith('CHECK') || upper.startsWith('CONSTRAINT')) {
        continue;
      }
      const name: string = AppDatabase.firstToken(item);
      if (name.length === 0) {
        continue;
      }
      let def: string = item.substring(item.indexOf(name) + name.length).trim();
      def = def.split(BACKTICK).join('');
      if (def.length === 0) {
        continue;
      }
      // ALTER ADD COLUMN 遇到 NOT NULL 必须带默认值，否则非空表直接失败：按类型补一个空值
      const defUpper: string = def.toUpperCase();
      if (defUpper.indexOf('NOT NULL') >= 0 && defUpper.indexOf('DEFAULT') < 0) {
        const isText: boolean = defUpper.indexOf('TEXT') >= 0 || defUpper.indexOf('BLOB') >= 0;
        def = def + (isText ? " DEFAULT ''" : ' DEFAULT 0');
      }
      const col: ColumnDef = { name: name, def: def };
      defs.push(col);
    }
    return defs;
  }

  /** 按顶层逗号切分（括号内的逗号不切） */
  private static splitTopLevel(body: string): string[] {
    const parts: string[] = [];
    let depth: number = 0;
    let current: string = '';
    for (let i = 0; i < body.length; i++) {
      const ch: string = body.charAt(i);
      if (ch === '(') {
        depth++;
      } else if (ch === ')') {
        depth--;
      } else if (ch === ',' && depth === 0) {
        parts.push(current);
        current = '';
        continue;
      }
      current += ch;
    }
    parts.push(current);
    return parts;
  }

  /** 取列定义的第一个标识符（去掉反引号） */
  private static firstToken(item: string): string {
    const text: string = item.trim();
    if (text.startsWith(BACKTICK)) {
      const end: number = text.indexOf(BACKTICK, 1);
      if (end > 0) {
        return text.substring(1, end);
      }
    }
    const space: number = text.indexOf(' ');
    return space > 0 ? text.substring(0, space) : text;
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

  /** 执行补列/改名/建视图语句，已生效时忽略错误 */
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

  /**
   * 事务入口：把一段多行写入包成原子操作。
   *
   * 与同步导入通道的关系（重要）：`service/localBook/import/BookStoreRdb.runInTransaction` 自带一套
   * **同步**事务与 txDepth 计数（executeSync/querySqlSync 路径，导入 200 本一块）。两个入口各数各的深度，
   * 所以**不能交叉嵌套**：若在 BookStoreRdb 的块事务里调本方法，本方法看到 transactionDepth=0 会再 begin，
   * 直接抛「已在事务中」。当前调用链不交叉（同步导入整块在 await 之前跑完），新增调用时须保持这个前提。
   *
   * 为什么需要：产品此前没有事务入口，导入、自动分组、分组重算、朗读声音表、批量替换规则这 13 处
   * 多行写入路径都是「逐条 executeSql 直接提交」——中途抛错会留下已提交的部分行，库进入半更新状态。
   *
   * 语义（与上游 Room 的 @Transaction 对齐）：
   *   - 正常返回 -> commit；抛错 -> rollBack 后把原错误继续抛出（不吞、不包装）；
   *   - 嵌套调用（fn 里再调 withTransaction）只开一次事务，内层复用外层的提交/回滚点；
   *     这样拆开的小事务方法可以被外层整体包住，不会自开自合并导致中途提交；
   *   - store 全程只在 AppDatabase 静态字段里，不通过参数交给回调——避免异步期间被别处复用/关闭。
   *
   * RdbStore 的 beginTransaction / commit / rollBack 都是同步方法，这里不 await（await 会把同步异常变成 rejection）。
   */
  static async withTransaction<T>(fn: () => Promise<T>): Promise<T> {
    const store: relationalStore.RdbStore = AppDatabase.getStore();
    if (AppDatabase.transactionDepth > 0) {
      // 已在事务里：直接执行，交给最外层决定 commit / rollBack
      return fn();
    }
    store.beginTransaction();
    AppDatabase.transactionDepth = 1;
    try {
      const result: T = await fn();
      store.commit();
      return result;
    } catch (err) {
      store.rollBack();
      throw err as Error;
    } finally {
      AppDatabase.transactionDepth = 0;
    }
  }
}
