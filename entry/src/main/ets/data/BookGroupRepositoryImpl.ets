import { relationalStore } from '@kit.ArkData';
import { BookGroup } from '../model/BookGroup';
import { BookGroupRepository } from './BookGroupRepository';
import { Logger } from '../common/Logger';

const COLUMNS: string = 'group_id, group_name, cover, sort_order, enable_refresh, show, book_sort, is_private';

/** book_groups 表的 RDB 实现。列名与上游实体字段一一对应。 */
export class BookGroupRepositoryImpl implements BookGroupRepository {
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
