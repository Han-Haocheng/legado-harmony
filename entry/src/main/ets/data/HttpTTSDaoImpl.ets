import { relationalStore } from '@kit.ArkData';
import { HttpTTS } from './entities/HttpTTS';
import { HttpTTSDao } from './dao/HttpTTSDao';

/** 全部 14 列（顺序与 AppDatabaseSchema.ets 里 httpTTS 的 createSql 一致） */
const COLUMNS: string = 'id, name, url, contentType, concurrentRate, loginUrl, loginUi, header, jsLib, enabledCookieJar, loginCheckJs, speed, synthesisThreadCount, lastUpdateTime';

/** httpTTS 表的 RDB 实现 —— 上游 data/dao/HttpTTSDao.kt（43 行，11 个成员）逐项对位。
 *
 * 形态差异：Room 同步 -> Promise；Flow -> 一次性快照（flowAll 与 getAllSources 同 SQL，语义差异写在方法注释）；
 * vararg -> 数组（insert/delete/update）；属性 all / count 在本端为方法。
 */
export class HttpTTSDaoImpl implements HttpTTSDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  /** 上游 val all get() = getAllSources()（纯转发，不另发 SQL） */
  async all(): Promise<HttpTTS[]> {
    return this.getAllSources();
  }

  /** 上游 @Transaction @Query("select * from httpTTS order by name") */
  async getAllSources(): Promise<HttpTTS[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(
      'SELECT ' + COLUMNS + ' FROM httpTTS ORDER BY name ASC');
    return HttpTTSDaoImpl.readAll(rs);
  }

  /** 上游 flowAll：Flow<List<HttpTTS>>，本端退化为一次性快照（无 Flow，调用方自行刷新） */
  async flowAll(): Promise<HttpTTS[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(
      'SELECT ' + COLUMNS + ' FROM httpTTS ORDER BY name ASC');
    return HttpTTSDaoImpl.readAll(rs);
  }

  /** 上游 @Transaction @Query("select id from httpTTS") */
  async getIds(): Promise<number[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql('SELECT id FROM httpTTS');
    const ids: number[] = [];
    try {
      while (rs.goToNextRow()) {
        ids.push(rs.getLong(rs.getColumnIndex('id')));
      }
    } finally {
      rs.close();
    }
    return ids;
  }

  /** 上游 @get:Query("select count(*) from httpTTS") val count: Int */
  async count(): Promise<number> {
    const rs: relationalStore.ResultSet = await this.store.querySql('SELECT COUNT(*) AS c FROM httpTTS');
    let total: number = 0;
    try {
      if (rs.goToFirstRow()) {
        total = rs.getLong(rs.getColumnIndex('c'));
      }
    } finally {
      rs.close();
    }
    return total;
  }

  /** 上游 @Query("select * from httpTTS where id = :id")；无行返回 null */
  async get(id: number): Promise<HttpTTS | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql(
      'SELECT ' + COLUMNS + ' FROM httpTTS WHERE id = ?', [id]);
    try {
      if (!rs.goToFirstRow()) {
        return null;
      }
      return HttpTTSDaoImpl.readRow(rs);
    } finally {
      rs.close();
    }
  }

  /** 上游 @Query("select name from httpTTS where id = :id")；无行返回 null */
  async getName(id: number): Promise<string | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql(
      'SELECT name FROM httpTTS WHERE id = ?', [id]);
    try {
      if (!rs.goToFirstRow()) {
        return null;
      }
      return rs.getString(rs.getColumnIndex('name'));
    } finally {
      rs.close();
    }
  }

  /** 上游 @Insert(onConflict = REPLACE) fun insert(vararg httpTTS) */
  async insert(httpTTS: HttpTTS[]): Promise<void> {
    for (let i: number = 0; i < httpTTS.length; i++) {
      await this.store.executeSql(
        'INSERT OR REPLACE INTO httpTTS(' + COLUMNS + ') VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        HttpTTSDaoImpl.toValues(httpTTS[i]));
    }
  }

  /** 上游 @Delete fun delete(vararg httpTTS) */
  async delete(httpTTS: HttpTTS[]): Promise<void> {
    for (let i: number = 0; i < httpTTS.length; i++) {
      await this.store.executeSql('DELETE FROM httpTTS WHERE id = ?', [httpTTS[i].id]);
    }
  }

  /** 上游 @Update fun update(vararg httpTTS)：整行按主键覆盖 */
  async update(httpTTS: HttpTTS[]): Promise<void> {
    const sets: string[] = [];
    const columnList: string[] = COLUMNS.split(', ');
    for (let i: number = 0; i < columnList.length; i++) {
      if (columnList[i] !== 'id') {
        sets.push(columnList[i] + '=?');
      }
    }
    for (let i: number = 0; i < httpTTS.length; i++) {
      const values: Array<relationalStore.ValueType> = HttpTTSDaoImpl.toValues(httpTTS[i]);
      const rest: Array<relationalStore.ValueType> = values.slice(1);
      rest.push(values[0]);
      await this.store.executeSql('UPDATE httpTTS SET ' + sets.join(', ') + ' WHERE id=?', rest);
    }
  }

  /** 上游 @Query("delete from httpTTS where id < 0")：删掉内置默认源（负 id） */
  async deleteDefault(): Promise<void> {
    await this.store.executeSql('DELETE FROM httpTTS WHERE id < 0');
  }

  private static readAll(rs: relationalStore.ResultSet): HttpTTS[] {
    const list: HttpTTS[] = [];
    try {
      while (rs.goToNextRow()) {
        list.push(HttpTTSDaoImpl.readRow(rs));
      }
    } finally {
      rs.close();
    }
    return list;
  }

  /** 结果集一行 -> 实体（可空列先判 isColumnNull） */
  private static readRow(rs: relationalStore.ResultSet): HttpTTS {
    const item: HttpTTS = new HttpTTS();
    item.id = rs.getLong(rs.getColumnIndex('id'));
    item.name = rs.getString(rs.getColumnIndex('name'));
    item.url = rs.getString(rs.getColumnIndex('url'));
    item.contentType = HttpTTSDaoImpl.readNullableText(rs, 'contentType');
    item.concurrentRate = HttpTTSDaoImpl.readNullableText(rs, 'concurrentRate');
    item.loginUrl = HttpTTSDaoImpl.readNullableText(rs, 'loginUrl');
    item.loginUi = HttpTTSDaoImpl.readNullableText(rs, 'loginUi');
    item.header = HttpTTSDaoImpl.readNullableText(rs, 'header');
    item.jsLib = HttpTTSDaoImpl.readNullableText(rs, 'jsLib');
    const cookieJar: number = rs.getColumnIndex('enabledCookieJar');
    item.enabledCookieJar = rs.isColumnNull(cookieJar) ? null : rs.getLong(cookieJar) === 1;
    item.loginCheckJs = HttpTTSDaoImpl.readNullableText(rs, 'loginCheckJs');
    const speed: number = rs.getColumnIndex('speed');
    item.speed = rs.isColumnNull(speed) ? null : rs.getLong(speed);
    item.synthesisThreadCount = rs.getLong(rs.getColumnIndex('synthesisThreadCount'));
    item.lastUpdateTime = rs.getLong(rs.getColumnIndex('lastUpdateTime'));
    return item;
  }

  /** 实体 -> 14 个绑定值（顺序同 COLUMNS；可空列保留 null） */
  private static toValues(item: HttpTTS): Array<relationalStore.ValueType> {
    return [item.id, item.name, item.url, item.contentType, item.concurrentRate,
      item.loginUrl, item.loginUi, item.header, item.jsLib,
      item.enabledCookieJar === null ? null : (item.enabledCookieJar ? 1 : 0),
      item.loginCheckJs, item.speed, item.synthesisThreadCount, item.lastUpdateTime];
  }

  private static readNullableText(rs: relationalStore.ResultSet, column: string): string | null {
    const index: number = rs.getColumnIndex(column);
    return rs.isColumnNull(index) ? null : rs.getString(index);
  }
}