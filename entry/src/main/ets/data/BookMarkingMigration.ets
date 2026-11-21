import { relationalStore } from '@kit.ArkData';
import { Logger } from '../utils/AppLog';
import { BookMarking } from './entities/BookMarking';
import { BookMarkingCodec, LegacyMarkingJson } from './BookMarkingCodec';

/** 1.0 book_markings 的一行，只取迁移需要的列 */
interface LegacyMarkingRow {
  time: number;
  bookName: string;
  bookAuthor: string;
  bookUrl: string;
  chapterIndex: number;
  chapterPos: number;
  chapterName: string;
  bookText: string;
  note: string;
}

const SQL_SELECT_LEGACY: string =
  'SELECT time, book_name, book_author, book_url, chapter_index, chapter_pos, chapter_name, book_text, note ' +
  'FROM book_markings ORDER BY time ASC';

const SQL_INSERT: string =
  'INSERT OR IGNORE INTO book_marks(id, bookUrl, bookName, bookAuthor, chapterIndex, anchorJson, styleJson, ' +
  'note, chapterName, enabled, createdAt, updatedAt) VALUES(?,?,?,?,?,?,?,?,?,?,?,?)';

const SQL_EXISTS: string = 'SELECT id FROM book_marks WHERE id = ?';

/**
 * 划线笔记的一次性迁移：1.0 book_markings（平铺字段）→ 上游 book_marks（anchorJson/styleJson）。
 *
 * 为什么是代码迁移而不是 SQL 一句：anchorJson 是 TextProcessAnchor 的 JSON，要在 SQL 里拼 JSON
 * 得手写转义（replace + char(92)），错一次就把用户摘录写坏；这里用 JSON.stringify 走同一套转义，
 * 和备份导入/书源规则列的口径一致。
 *
 * 幂等：主键 id = 'legacy-' + time（time 是旧表主键，天然唯一），写入用 INSERT OR IGNORE，
 * 重复启动不会重复插；新库写入的新标记 id 是 uuid，不会和 legacy-* 冲突。
 *
 * 旧表 book_markings 不删（Lead 口径：先验证一轮再删），迁移只读它。
 */
export class BookMarkingMigration {
  /**
   * 执行迁移。返回本次新插入的条数（0 表示已迁过或没有旧数据）。
   * 旧表不存在（全新安装）时返回 0，不报错。
   */
  static async migrate(store: relationalStore.RdbStore): Promise<number> {
    let resultSet: relationalStore.ResultSet | null = null;
    const rows: LegacyMarkingRow[] = [];
    try {
      resultSet = await store.querySql(SQL_SELECT_LEGACY, []);
      while (resultSet.goToNextRow()) {
        const row: LegacyMarkingRow = {
          time: resultSet.getLong(resultSet.getColumnIndex('time')),
          bookName: BookMarkingMigration.str(resultSet, 'book_name'),
          bookAuthor: BookMarkingMigration.str(resultSet, 'book_author'),
          bookUrl: BookMarkingMigration.str(resultSet, 'book_url'),
          chapterIndex: resultSet.getLong(resultSet.getColumnIndex('chapter_index')),
          chapterPos: resultSet.getLong(resultSet.getColumnIndex('chapter_pos')),
          chapterName: BookMarkingMigration.str(resultSet, 'chapter_name'),
          bookText: BookMarkingMigration.str(resultSet, 'book_text'),
          note: BookMarkingMigration.str(resultSet, 'note')
        };
        rows.push(row);
      }
    } catch (err) {
      Logger.info('book_markings 不存在或不可读，跳过划线迁移: ' + (err as Error).message);
      return 0;
    } finally {
      if (resultSet !== null) {
        resultSet.close();
      }
    }
    let migrated: number = 0;
    for (const row of rows) {
      // 字段映射只走 BookMarkingCodec（与备份导入导出同一个映射器），这里不另写一套
      const legacy: LegacyMarkingJson = {
        time: row.time,
        bookName: row.bookName,
        bookAuthor: row.bookAuthor,
        bookUrl: row.bookUrl,
        chapterIndex: row.chapterIndex,
        chapterPos: row.chapterPos,
        chapterName: row.chapterName,
        bookText: row.bookText,
        note: row.note
      };
      const marking: BookMarking | null = BookMarkingCodec.fromLegacy(legacy);
      if (marking === null) {
        continue;
      }
      const exists: boolean = await BookMarkingMigration.exists(store, marking.id);
      if (exists) {
        continue;
      }
      await store.executeSql(SQL_INSERT, [
        marking.id, marking.bookUrl, marking.bookName, marking.bookAuthor, marking.chapterIndex,
        marking.anchorJson, marking.styleJson, marking.note, marking.chapterName,
        marking.enabled ? 1 : 0, marking.createdAt, marking.updatedAt
      ]);
      migrated++;
    }
    if (migrated > 0) {
      Logger.info('划线笔记迁移完成: book_markings -> book_marks, ' + migrated + ' 条');
    }
    return migrated;
  }

  private static async exists(store: relationalStore.RdbStore, id: string): Promise<boolean> {
    const rs: relationalStore.ResultSet = await store.querySql(SQL_EXISTS, [id]);
    try {
      return rs.goToNextRow();
    } finally {
      rs.close();
    }
  }

  /** 读可空文本列：列不存在或值为 NULL 都返回空串 */
  private static str(rs: relationalStore.ResultSet, column: string): string {
    try {
      const index: number = rs.getColumnIndex(column);
      if (index < 0 || rs.isColumnNull(index)) {
        return '';
      }
      return rs.getString(index);
    } catch (err) {
      return '';
    }
  }
}
