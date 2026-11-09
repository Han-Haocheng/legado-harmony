import { relationalStore } from '@kit.ArkData';
import { BookGroup } from '../model/BookGroup';
import { BookGroupRepository } from './BookGroupRepository';
import { Logger } from '../common/Logger';

const COLUMNS: string = 'group_id, group_name, sort_order';

/** book_groups 表的 RDB 实现。 */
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
      'INSERT INTO book_groups(group_name, sort_order) VALUES(?,?)', [group.groupName, group.order]);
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
    await this.store.executeSql('UPDATE book_groups SET group_name=?, sort_order=? WHERE group_id=?',
      [group.groupName, group.order, group.groupId]);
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
    g.order = rs.getLong(rs.getColumnIndex('sort_order'));
    return g;
  }
}
