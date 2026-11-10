import { relationalStore } from '@kit.ArkData';
import { BookMarking } from '../model/BookMarking';
import { BookMarkingRepository } from './BookMarkingRepository';

const COLUMNS: string =
  'time, book_name, book_author, book_url, chapter_index, chapter_pos, chapter_name, book_text, content, note';

/** book_markings 表的 RDB 实现。主键是 time（创建时间毫秒）。 */
export class BookMarkingRepositoryImpl implements BookMarkingRepository {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async queryByBook(bookUrl: string): Promise<BookMarking[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(
      'SELECT ' + COLUMNS + ' FROM book_markings WHERE book_url=? ' +
      'ORDER BY chapter_index ASC, chapter_pos ASC, time ASC',
      [bookUrl]);
    return this.readAll(rs);
  }

  async queryByChapter(bookUrl: string, chapterIndex: number): Promise<BookMarking[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(
      'SELECT ' + COLUMNS + ' FROM book_markings WHERE book_url=? AND chapter_index=? ' +
      'ORDER BY chapter_pos ASC, time ASC',
      [bookUrl, chapterIndex]);
    return this.readAll(rs);
  }

  async insert(marking: BookMarking): Promise<void> {
    const args: relationalStore.ValueType[] = [
      marking.time, marking.bookName, marking.bookAuthor, marking.bookUrl,
      marking.chapterIndex, marking.chapterPos, marking.chapterName,
      marking.bookText, marking.content, marking.note
    ];
    await this.store.executeSql(
      'INSERT OR REPLACE INTO book_markings(' + COLUMNS + ') VALUES(?,?,?,?,?,?,?,?,?,?)', args);
  }

  async update(marking: BookMarking): Promise<void> {
    const args: relationalStore.ValueType[] = [
      marking.chapterIndex, marking.chapterPos, marking.chapterName,
      marking.bookText, marking.content, marking.note, marking.time
    ];
    await this.store.executeSql(
      'UPDATE book_markings SET chapter_index=?, chapter_pos=?, chapter_name=?, ' +
      'book_text=?, content=?, note=? WHERE time=?', args);
  }

  async delete(time: number): Promise<void> {
    await this.store.executeSql('DELETE FROM book_markings WHERE time=?', [time]);
  }

  private readAll(rs: relationalStore.ResultSet): BookMarking[] {
    const list: BookMarking[] = [];
    try {
      while (rs.goToNextRow()) {
        list.push(this.readRow(rs));
      }
    } finally {
      rs.close();
    }
    return list;
  }

  private readRow(rs: relationalStore.ResultSet): BookMarking {
    const marking = new BookMarking();
    marking.time = rs.getLong(rs.getColumnIndex('time'));
    marking.bookName = rs.getString(rs.getColumnIndex('book_name'));
    marking.bookAuthor = rs.getString(rs.getColumnIndex('book_author'));
    marking.bookUrl = rs.getString(rs.getColumnIndex('book_url'));
    marking.chapterIndex = rs.getLong(rs.getColumnIndex('chapter_index'));
    marking.chapterPos = rs.getLong(rs.getColumnIndex('chapter_pos'));
    marking.chapterName = rs.getString(rs.getColumnIndex('chapter_name'));
    marking.bookText = rs.getString(rs.getColumnIndex('book_text'));
    marking.content = rs.getString(rs.getColumnIndex('content'));
    marking.note = rs.getString(rs.getColumnIndex('note'));
    return marking;
  }
}
