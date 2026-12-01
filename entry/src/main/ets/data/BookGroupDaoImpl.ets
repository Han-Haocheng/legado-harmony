import { relationalStore } from '@kit.ArkData';
import { BookGroup } from './entities/BookGroup';
import { BookGroupDao } from './dao/BookGroupDao';
import { Logger } from '../utils/AppLog';

const COLUMNS: string = 'group_id, group_name, cover, sort_order, enable_refresh, show, book_sort, is_private';

/** book_groups 表的 RDB 实现。列名与上游实体字段一一对应。 */
export class BookGroupDaoImpl implements BookGroupDao {
  /** 分组 id 是位掩码的「位」：上限 2^30（JS 位运算是 32 位有符号，2^31 起会变负） */
  private static readonly MAX_GROUP_BIT: number = 1073741824;

  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async queryAll(): Promise<BookGroup[]> {
    const rs: relationalStore.ResultSet =
      await this.store.querySql('SELECT ' + COLUMNS + ' FROM book_groups ORDER BY sort_order ASC, group_id ASC');
    const list: BookGroup[] = [];
    try {
      while (rs.goToNextRow()) {
        list.push(this.readRow(rs));
      }
    } finally {
      rs.close();
    }
    return list;
  }

  /**
   * 上游 data/dao/BookGroupDao.kt（pin 2e2c63c）：
   *   @Insert(onConflict = OnConflictStrategy.REPLACE) fun insert(vararg bookGroup: BookGroup)
   * 主键是 BookGroup.kt 的 `@PrimaryKey val groupId: Long = 0b1`——由调用方给定，Room 把
   * group_id 列**原样写进 INSERT**（不是让自增列发号）。
   *
   * 本端旧实现漏了这一列（只写 group_name/cover/... 七列），表上的 AUTOINCREMENT 于是发 1,2,3…
   * 的连号，把调用方（BookGroupMutationRepository.addGroup:43、BookshelfAutoGroupRepository:162、
   * applyTagGroupRules、备份恢复）算好的 getUnusedId() **2 的幂**吞掉：第 3 个分组的 id 会变成 3，
   * 而分组过滤是位运算 `books.group_id & 分组 id`，3 = 1|2 → 该书会同时出现在组 1、组 2。
   * 这里按上游语义显式写列；也不再回读 `ORDER BY group_id DESC LIMIT 1`（那正是旧错源）。
   *
   * 取值规则：调用方给了正 id 就用它（与本文件 insertAll:102 的写法一致）；
   * 没给（实体默认 0，仅有「新建分组」这样的旧调用点）才现取一个空闲位 getUnusedId()。
   * onConflict REPLACE 同样对齐上游，避免备份恢复遇到同 id 行时直接 UNIQUE 冲突。
   */
  async insert(group: BookGroup): Promise<number> {
    let groupId: number = group.groupId;
    if (groupId <= 0) {
      groupId = await this.getUnusedId();
    }
    await this.store.executeSql(
      'INSERT OR REPLACE INTO book_groups(group_id, group_name, cover, sort_order, enable_refresh, show, book_sort, is_private) ' +
      'VALUES(?,?,?,?,?,?,?,?)',
      [groupId, group.groupName, group.cover === null ? '' : group.cover, group.order,
        group.enableRefresh ? 1 : 0, group.show ? 1 : 0, group.bookSort, group.isPrivate ? 1 : 0]);
    return groupId;
  }

  async update(group: BookGroup): Promise<void> {
    await this.store.executeSql(
      'UPDATE book_groups SET group_name=?, cover=?, sort_order=?, enable_refresh=?, show=?, book_sort=?, is_private=? ' +
      'WHERE group_id=?',
      [group.groupName, group.cover === null ? '' : group.cover, group.order,
        group.enableRefresh ? 1 : 0, group.show ? 1 : 0, group.bookSort, group.isPrivate ? 1 : 0, group.groupId]);
  }

  async delete(groupId: number): Promise<void> {
    // 分组下的书回到「全部」
    await this.store.executeSql('UPDATE books SET group_id=0 WHERE group_id=?', [groupId]);
    await this.store.executeSql('DELETE FROM book_groups WHERE group_id=?', [groupId]);
  }

  async moveBook(bookUrl: string, groupId: number): Promise<void> {
    await this.store.executeSql('UPDATE books SET group_id=? WHERE book_url=?', [groupId, bookUrl]);
  }

  async countByGroup(): Promise<Map<number, number>> {
    const rs: relationalStore.ResultSet =
      await this.store.querySql('SELECT group_id, COUNT(*) AS cnt FROM books GROUP BY group_id');
    const counts: Map<number, number> = new Map<number, number>();
    try {
      while (rs.goToNextRow()) {
        counts.set(rs.getLong(rs.getColumnIndex('group_id')), rs.getLong(rs.getColumnIndex('cnt')));
      }
    } finally {
      rs.close();
    }
    return counts;
  }

  // ---------------------------------------------------------------- M1 数据层第一批补充（对齐上游 BookGroupDao）

  async queryShow(): Promise<BookGroup[]> {
    return await this.queryByWhere('SELECT ' + COLUMNS + ' FROM book_groups WHERE show > 0 ORDER BY sort_order ASC');
  }

  async querySelect(): Promise<BookGroup[]> {
    return await this.queryByWhere('SELECT ' + COLUMNS + ' FROM book_groups WHERE group_id >= 0 ORDER BY sort_order ASC');
  }

  async getByID(groupId: number): Promise<BookGroup | null> {
    const list: BookGroup[] =
      await this.queryByWhere('SELECT ' + COLUMNS + ' FROM book_groups WHERE group_id = ?', [groupId]);
    return list.length > 0 ? list[0] : null;
  }

  async getByName(groupName: string): Promise<BookGroup | null> {
    const list: BookGroup[] =
      await this.queryByWhere('SELECT ' + COLUMNS + ' FROM book_groups WHERE group_name = ?', [groupName]);
    return list.length > 0 ? list[0] : null;
  }

  async insertAll(groups: BookGroup[]): Promise<void> {
    for (const group of groups) {
      await this.store.executeSql(
        'INSERT OR REPLACE INTO book_groups(group_id, group_name, cover, sort_order, enable_refresh, show, book_sort, is_private) ' +
        'VALUES(?,?,?,?,?,?,?,?)',
        [group.groupId, group.groupName, group.cover === null ? '' : group.cover, group.order,
          group.enableRefresh ? 1 : 0, group.show ? 1 : 0, group.bookSort, group.isPrivate ? 1 : 0]);
    }
  }

  async updateAll(groups: BookGroup[]): Promise<void> {
    for (const group of groups) {
      await this.update(group);
    }
  }

  async deleteRange(groups: BookGroup[]): Promise<void> {
    for (const group of groups) {
      await this.store.executeSql('DELETE FROM book_groups WHERE group_id = ?', [group.groupId]);
    }
  }

  async deleteEverything(): Promise<void> {
    await this.store.executeSql('DELETE FROM book_groups');
  }

  async idsSum(): Promise<number> {
    return await this.queryScalarLong('SELECT SUM(group_id) FROM book_groups WHERE group_id >= 0');
  }

  async maxOrder(): Promise<number> {
    return await this.queryScalarLong('SELECT MAX(sort_order) FROM book_groups WHERE group_id >= 0');
  }

  async canAddGroup(): Promise<boolean> {
    const count: number = await this.queryScalarLong('SELECT COUNT(*) FROM book_groups WHERE group_id >= 0');
    return count < 64;
  }

  async enableGroup(groupId: number): Promise<void> {
    await this.store.executeSql('UPDATE book_groups SET show = 1 WHERE group_id = ?', [groupId]);
  }

  async getGroupNames(id: number): Promise<string[]> {
    const list: BookGroup[] = await this.queryByWhere(
      'SELECT ' + COLUMNS + ' FROM book_groups WHERE group_id > 0 AND (group_id & ?) > 0', [id]);
    const names: string[] = [];
    for (const group of list) {
      names.push(group.groupName);
    }
    return names;
  }

  async clearCover(groupId: number): Promise<void> {
    await this.store.executeSql('UPDATE book_groups SET cover = NULL WHERE group_id = ?', [groupId]);
  }

  /**
   * 上游 BookGroupDao.kt（pin 2e2c63c）:78-85 的同名默认方法：从 1 起找第一个没被 `idsSum` 占用的位。
   * Kotlin 的 id.shl(1) 在 ArkTS 里写成 *2（位运算会被截成 32 位）。
   *
   * **A 类偏差（故意不复制上游缺陷）**：上游只靠「库里所有 group_id 都是 2 的幂」这个不变量，
   * 用 `SUM(group_id)` 的位运算判断空位，不做复核。本端 2026-12-01 之前 `insert` 漏写 group_id，
   * 旧库可能已存在 3/5/6 这类连号 id——此时 `sum(1,2,3)=6`，`1 & 6 === 0` 会把**已占用的 1**
   * 判成空闲，新分组 INSERT OR REPLACE 就会顶掉 id=1 的组（丢数据）。
   * 所以在 SUM 选出的候选位之后再加一层 `getByID` 复核：真被占用就继续翻倍。
   * 正常数据（id 全是 2 的幂）下复核必然通过，结果与上游**完全一致**；只有历史脏 id 库才会偏离。
   * 登记见 docs/known-deviations.md「分组 id 分配（A 类）」。
   */
  async getUnusedId(): Promise<number> {
    let id: number = 1;
    const sum: number = await this.idsSum();
    // 上游原逻辑（加法取位）；加 id 上限只为防死循环，正常数据下不会碰到
    while (id <= BookGroupDaoImpl.MAX_GROUP_BIT && (id & sum) !== 0) {
      id = id * 2;
    }
    // 本端复核层：SUM 在「连号 id」库里会误判，按行存在性再确认一次
    while (id <= BookGroupDaoImpl.MAX_GROUP_BIT && (await this.getByID(id)) !== null) {
      id = id * 2;
    }
    if (id > BookGroupDaoImpl.MAX_GROUP_BIT) {
      throw new Error('book_groups 分组位已用尽：找不到空闲的 2 的幂 id（上限 2^30）');
    }
    return id;
  }

  /** 上游 DAO 默认方法：负 id 是内置分组；否则必须是 2 的幂 */
  isInRules(id: number): boolean {
    if (id < 0) {
      return true;
    }
    return id > 0 && (id & (id - 1)) === 0;
  }

  private async queryByWhere(sql: string, args?: (string | number)[]): Promise<BookGroup[]> {
    const rs: relationalStore.ResultSet =
      args === undefined ? await this.store.querySql(sql) : await this.store.querySql(sql, args);
    const list: BookGroup[] = [];
    try {
      while (rs.goToNextRow()) {
        list.push(this.readRow(rs));
      }
    } finally {
      rs.close();
    }
    return list;
  }

  /** 单值整数查询：取第一列；NULL 与空表都按 0 处理（上游 Long/Int 默认 0） */
  private async queryScalarLong(sql: string): Promise<number> {
    const rs: relationalStore.ResultSet = await this.store.querySql(sql);
    try {
      if (rs.goToNextRow()) {
        const names: string[] = rs.getColumnNames();
        const index: number = rs.getColumnIndex(names[0]);
        return rs.isColumnNull(index) ? 0 : rs.getLong(index);
      }
      return 0;
    } finally {
      rs.close();
    }
  }

  private readRow(rs: relationalStore.ResultSet): BookGroup {
    const g = new BookGroup();
    g.groupId = rs.getLong(rs.getColumnIndex('group_id'));
    g.groupName = rs.getString(rs.getColumnIndex('group_name'));
    const cover: string = rs.getString(rs.getColumnIndex('cover'));
    g.cover = cover.length > 0 ? cover : null;
    g.order = rs.getLong(rs.getColumnIndex('sort_order'));
    g.enableRefresh = rs.getLong(rs.getColumnIndex('enable_refresh')) !== 0;
    g.show = rs.getLong(rs.getColumnIndex('show')) !== 0;
    g.bookSort = rs.getLong(rs.getColumnIndex('book_sort'));
    g.isPrivate = rs.getLong(rs.getColumnIndex('is_private')) !== 0;
    return g;
  }
}
