import { relationalStore } from '@kit.ArkData';
import { Server } from './entities/Server';
import { ServerDao } from './dao/ServerDao';

/**
 * ServerDao 的 RDB 实现 —— 上游 data/dao/ServerDao.kt 的 7 个方法逐个对应。
 * 查询 SQL 由上游 @Query 逐字转换（:param → ? 占位符，字符串字面量不参与替换）。
 * 上游 Room 的同步 / Flow 形态在本端统一成 Promise。
 *
 * 上游重载 → 本端改名（ArkTS 不支持同名重载）：
 *   delete(vararg Server) → delete(server)
 *   delete(id: Long)      → deleteById(id)
 */
export class ServerDaoImpl implements ServerDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async observeAll(): Promise<Server[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from servers order by sortNumber", []);
    try {
      const list: Server[] = [];
      while (rs.goToNextRow()) {
        list.push(ServerDaoImpl.read("Server", rs) as Server);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async get(id: number): Promise<Server | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from servers where id = ?", [id]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return ServerDaoImpl.read("Server", rs) as Server;
    } finally {
      rs.close();
    }
  }

  async insert(server: Server): Promise<void> {
    await this.store.executeSql("INSERT OR REPLACE INTO servers(id, name, type, config, sortNumber) VALUES(?,?,?,?,?)", ServerDaoImpl.values(server));
  }

  async update(server: Server): Promise<void> {
    await this.store.executeSql("UPDATE servers SET name = ?, type = ?, config = ?, sortNumber = ? WHERE id = ?", ServerDaoImpl.setValues(server));
  }

  async delete(server: Server): Promise<void> {
    await this.store.executeSql("DELETE FROM servers WHERE id = ?", ServerDaoImpl.pkValues(server));
  }

  async deleteById(id: number): Promise<void> {
    await this.store.executeSql("delete from servers where id = ?", [id]);
  }

  async deleteDefault(): Promise<void> {
    await this.store.executeSql("delete from servers where id < 0", []);
  }

  /** 行 → 实体：只读结果集里真实存在的列（显式列表查询也可能缺列，缺列保留实体默认值） */
  private static read(entity: string, rs: relationalStore.ResultSet): Server {
  const m: Server = new Server();
  const i0: number = ServerDaoImpl.idx(rs, "id");
  if (i0 >= 0 && !rs.isColumnNull(i0)) {
    m.id = rs.getLong(i0);
  }
  const i1: number = ServerDaoImpl.idx(rs, "name");
  if (i1 >= 0 && !rs.isColumnNull(i1)) {
    m.name = rs.getString(i1);
  }
  const i2: number = ServerDaoImpl.idx(rs, "type");
  if (i2 >= 0 && !rs.isColumnNull(i2)) {
    m.type = rs.getString(i2);
  }
  const i3: number = ServerDaoImpl.idx(rs, "config");
  if (i3 >= 0 && !rs.isColumnNull(i3)) {
    m.config = rs.getString(i3);
  }
  const i4: number = ServerDaoImpl.idx(rs, "sortNumber");
  if (i4 >= 0 && !rs.isColumnNull(i4)) {
    m.sortNumber = rs.getLong(i4);
  }
  return m;
  }

  private static idx(rs: relationalStore.ResultSet, column: string): number {
    try {
      return rs.getColumnIndex(column);
    } catch (err) {
      return -1;
    }
  }

  /** Server → 全列绑定值（boolean 落 1/0） */
  private static values(m: Server): relationalStore.ValueType[] {
    return [m.id, m.name, m.type, m.config, m.sortNumber];
  }

  /** Server → UPDATE 的 SET 列（主键之外）+ WHERE 主键 */
  private static setValues(m: Server): relationalStore.ValueType[] {
    return [m.name, m.type, m.config, m.sortNumber, m.id];
  }

  /** Server → DELETE 的主键绑定值 */
  private static pkValues(m: Server): relationalStore.ValueType[] {
    return [m.id];
  }
}
