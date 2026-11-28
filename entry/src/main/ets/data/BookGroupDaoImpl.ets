import { relationalStore } from '@kit.ArkData';
import { BookGroup } from './entities/BookGroup';
import { BookGroupDao } from './dao/BookGroupDao';
import { Logger } from '../utils/AppLog';

const COLUMNS: string = 'group_id, group_name, cover, sort_order, enable_refresh, show, book_sort, is_private';

/** book_groups 表的 RDB 实现。列名与上游实体字段一一对应。 */
export class BookGroupDaoImpl implements BookGroupDao {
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

  async insert(group: BookGroup): Promise<number> {
    await this.store.executeSql(
      'INSERT INTO book_groups(group_name, cover, sort_order, enable_refresh, show, book_sort, is_private) ' +
      'VALUES(?,?,?,?,?,?,?)',
      [group.groupName, group.cover === null ? '' : group.cover, group.order,
        group.enableRefresh ? 1 : 0, group.show ? 1 : 0, group.bookSort, group.isPrivate ? 1 : 0]);
    const rs: relationalStore.ResultSet =
      await this.store.querySql('SELECT group_id FROM book_groups ORDER BY group_id DESC LIMIT 1');
    try {
      if (rs.goToNextRow()) {
        return rs.getLong(rs.getColumnIndex('group_id'));
      }
      return 0;
    } finally {
      rs.close();
    }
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

  /** 上游 DAO 默认方法：最小未占用位。Kotlin 的 id.shl(1) 在这里写成 *2，避免 32 位位运算截断 */
  async getUnusedId(): Promise<number> {
    let id: number = 1;
    const sum: number = await this.idsSum();
    while ((id & sum) !== 0) {
      id = id * 2;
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
