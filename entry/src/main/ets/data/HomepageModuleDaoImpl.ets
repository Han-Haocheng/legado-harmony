import { relationalStore } from '@kit.ArkData';
import { HomepageModule } from './entities/HomepageModule';
import { HomepageModuleDao } from './dao/HomepageModuleDao';

/** 全部 16 列（顺序与 AppDatabaseSchema.ets 里 homepage_modules 的 createSql 一致） */
const COLUMNS: string = 'id, sourceUrl, moduleKey, type, title, args, layoutConfig, url, isEnabled, sortOrder, customSetId, isUserCreated, customTitle, customSetTitle, sourceJsonHash, syncedAt';

/** homepage_modules 表的 RDB 实现 —— 上游 data/dao/HomepageModuleDao.kt（67 行，16 个成员）逐项对位。
 *
 * 形态差异：Flow -> 一次性快照；Map<String, Int> -> Map<string, number>；
 * @Transaction 的 batchSetSortOrders / replaceAll 无跨语句事务入口，按上游语句顺序串行执行。
 */
export class HomepageModuleDaoImpl implements HomepageModuleDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  /** 上游 WHERE isEnabled = 1 ORDER BY sortOrder ASC（Flow） */
  async flowEnabled(): Promise<HomepageModule[]> {
    return this.queryList('SELECT ' + COLUMNS + ' FROM homepage_modules WHERE isEnabled = 1 ORDER BY sortOrder ASC');
  }

  /** 上游 WHERE sourceUrl = :sourceUrl ORDER BY sortOrder ASC（Flow） */
  async flowBySource(sourceUrl: string): Promise<HomepageModule[]> {
    return this.queryList('SELECT ' + COLUMNS + ' FROM homepage_modules WHERE sourceUrl = ? ORDER BY sortOrder ASC', [sourceUrl]);
  }

  /** 上游 WHERE id = :id；无行返回 null */
  async getById(id: string): Promise<HomepageModule | null> {
    const list: HomepageModule[] = await this.queryList('SELECT ' + COLUMNS
      + ' FROM homepage_modules WHERE id = ?', [id]);
    return list.length > 0 ? list[0] : null;
  }

  /** 上游 @Insert(onConflict = REPLACE) fun upsertAll(modules) */
  async upsertAll(modules: HomepageModule[]): Promise<void> {
    for (let i: number = 0; i < modules.length; i++) {
      await this.store.executeSql(
        'INSERT OR REPLACE INTO homepage_modules(' + COLUMNS + ') VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        HomepageModuleDaoImpl.toValues(modules[i]));
    }
  }

  /** 上游 UPDATE homepage_modules SET isEnabled = :enabled WHERE id = :id */
  async setEnabled(id: string, enabled: boolean): Promise<void> {
    await this.store.executeSql('UPDATE homepage_modules SET isEnabled=? WHERE id=?', [enabled ? 1 : 0, id]);
  }

  /** 上游 UPDATE homepage_modules SET sortOrder = :order WHERE id = :id */
  async setSortOrder(id: string, order: number): Promise<void> {
    await this.store.executeSql('UPDATE homepage_modules SET sortOrder=? WHERE id=?', [order, id]);
  }

  /** 上游 @Transaction：orders.forEach { (id, order) -> setSortOrder(id, order) } */
  async batchSetSortOrders(orders: Map<string, number>): Promise<void> {
    const ids: string[] = [];
    orders.forEach((order: number, id: string) => {
      ids.push(id);
    });
    for (let i: number = 0; i < ids.length; i++) {
      const id: string = ids[i];
      const order: number | undefined = orders.get(id);
      if (order !== undefined) {
        await this.setSortOrder(id, order);
      }
    }
  }

  /** 上游 UPDATE homepage_modules SET customSetTitle = :title WHERE id = :id（title 可空） */
  async setCustomSetTitle(id: string, title: string | null): Promise<void> {
    await this.store.executeSql('UPDATE homepage_modules SET customSetTitle=? WHERE id=?', [title, id]);
  }

  /** 上游 UPDATE homepage_modules SET customSetId = :setId WHERE id = :id（setId 可空） */
  async setCustomSetId(id: string, setId: string | null): Promise<void> {
    await this.store.executeSql('UPDATE homepage_modules SET customSetId=? WHERE id=?', [setId, id]);
  }

  /** 上游 DELETE FROM homepage_modules WHERE id = :id */
  async delete(id: string): Promise<void> {
    await this.store.executeSql('DELETE FROM homepage_modules WHERE id=?', [id]);
  }

  /** 上游 DELETE FROM homepage_modules WHERE customSetId = :setId（只删自己的自定义集） */
  async deleteByCustomSetId(setId: string): Promise<void> {
    await this.store.executeSql('DELETE FROM homepage_modules WHERE customSetId=?', [setId]);
  }

  /**
   * 上游 DELETE FROM homepage_modules WHERE sourceUrl = :sourceUrl AND isUserCreated = 0
   *   AND id NOT IN (:currentIds)
   * currentIds 为空时语义是「该源下所有非用户创建的模块都算陈旧」——本端照抄：空集合时不追加 IN 条件。
   */
  async deleteStale(sourceUrl: string, currentIds: string[]): Promise<void> {
    if (currentIds.length === 0) {
      await this.store.executeSql(
        'DELETE FROM homepage_modules WHERE sourceUrl = ? AND isUserCreated = 0', [sourceUrl]);
      return;
    }
    const marks: string = currentIds.map((): string => '?').join(', ');
    const args: Array<relationalStore.ValueType> = [sourceUrl];
    for (let i: number = 0; i < currentIds.length; i++) {
      args.push(currentIds[i]);
    }
    await this.store.executeSql(
      'DELETE FROM homepage_modules WHERE sourceUrl = ? AND isUserCreated = 0 AND id NOT IN (' + marks + ')',
      args);
  }

  /** 上游 ORDER BY sortOrder ASC（Flow） */
  async flowAll(): Promise<HomepageModule[]> {
    return this.queryList('SELECT ' + COLUMNS + ' FROM homepage_modules ORDER BY sortOrder ASC');
  }

  /** 上游 ORDER BY sortOrder ASC（同步版本） */
  async getAll(): Promise<HomepageModule[]> {
    return this.queryList('SELECT ' + COLUMNS + ' FROM homepage_modules ORDER BY sortOrder ASC');
  }

  /** 上游 DELETE FROM homepage_modules */
  async deleteAll(): Promise<void> {
    await this.store.executeSql('DELETE FROM homepage_modules');
  }

  /** 上游 @Transaction replaceAll：deleteAll()；modules 非空时 upsertAll(modules) */
  async replaceAll(modules: HomepageModule[]): Promise<void> {
    await this.deleteAll();
    if (modules.length > 0) {
      await this.upsertAll(modules);
    }
  }

  private async queryList(sql: string, args?: Array<relationalStore.ValueType>): Promise<HomepageModule[]> {
    const rs: relationalStore.ResultSet = args === undefined
      ? await this.store.querySql(sql) : await this.store.querySql(sql, args);
    const list: HomepageModule[] = [];
    try {
      while (rs.goToNextRow()) {
        list.push(HomepageModuleDaoImpl.readRow(rs));
      }
    } finally {
      rs.close();
    }
    return list;
  }

  private static readRow(rs: relationalStore.ResultSet): HomepageModule {
    const m: HomepageModule = new HomepageModule();
    m.id = rs.getString(rs.getColumnIndex('id'));
    m.sourceUrl = rs.getString(rs.getColumnIndex('sourceUrl'));
    m.moduleKey = rs.getString(rs.getColumnIndex('moduleKey'));
    m.type = rs.getString(rs.getColumnIndex('type'));
    m.title = rs.getString(rs.getColumnIndex('title'));
    m.args = HomepageModuleDaoImpl.readNullableText(rs, 'args');
    m.layoutConfig = HomepageModuleDaoImpl.readNullableText(rs, 'layoutConfig');
    m.url = HomepageModuleDaoImpl.readNullableText(rs, 'url');
    m.isEnabled = rs.getLong(rs.getColumnIndex('isEnabled')) === 1;
    m.sortOrder = rs.getLong(rs.getColumnIndex('sortOrder'));
    m.customSetId = HomepageModuleDaoImpl.readNullableText(rs, 'customSetId');
    m.isUserCreated = rs.getLong(rs.getColumnIndex('isUserCreated')) === 1;
    m.customTitle = HomepageModuleDaoImpl.readNullableText(rs, 'customTitle');
    m.customSetTitle = HomepageModuleDaoImpl.readNullableText(rs, 'customSetTitle');
    m.sourceJsonHash = HomepageModuleDaoImpl.readNullableText(rs, 'sourceJsonHash');
    m.syncedAt = rs.getLong(rs.getColumnIndex('syncedAt'));
    return m;
  }

  private static toValues(m: HomepageModule): Array<relationalStore.ValueType> {
    return [m.id, m.sourceUrl, m.moduleKey, m.type, m.title, m.args, m.layoutConfig, m.url,
      m.isEnabled ? 1 : 0, m.sortOrder, m.customSetId, m.isUserCreated ? 1 : 0,
      m.customTitle, m.customSetTitle, m.sourceJsonHash, m.syncedAt];
  }

  private static readNullableText(rs: relationalStore.ResultSet, column: string): string | null {
    const index: number = rs.getColumnIndex(column);
    return rs.isColumnNull(index) ? null : rs.getString(index);
  }
}