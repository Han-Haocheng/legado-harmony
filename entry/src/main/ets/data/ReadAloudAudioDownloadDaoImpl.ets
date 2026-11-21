import { relationalStore } from '@kit.ArkData';
import { ReadAloudAudioDownload } from './entities/ReadAloudAudioDownload';
import { ReadAloudAudioDownloadDao } from './dao/ReadAloudAudioDownloadDao';

/**
 * ReadAloudAudioDownloadDao 的 RDB 实现 —— 上游 data/dao/ReadAloudAudioDownloadDao.kt 的 6 个方法逐个对应。
 * 查询 SQL 由上游 @Query 逐字转换（:param → ? 占位符，字符串字面量不参与替换）。
 * 上游 Room 的同步 / Flow 形态在本端统一成 Promise。
 */
export class ReadAloudAudioDownloadDaoImpl implements ReadAloudAudioDownloadDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async getForBook(bookUrl: string): Promise<ReadAloudAudioDownload[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("SELECT * FROM read_aloud_audio_downloads WHERE bookUrl = ? ORDER BY chapterIndex", [bookUrl]);
    try {
      const list: ReadAloudAudioDownload[] = [];
      while (rs.goToNextRow()) {
        list.push(ReadAloudAudioDownloadDaoImpl.read("ReadAloudAudioDownload", rs) as ReadAloudAudioDownload);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async getDownloadedChapters(bookUrl: string): Promise<number[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("SELECT chapterIndex FROM read_aloud_audio_downloads WHERE bookUrl = ?", [bookUrl]);
    try {
      if (!rs.goToNextRow()) {
        return [];
      }
      const list: number[] = [];
      do {
        list.push(rs.getLong(0));
      } while (rs.goToNextRow());
      return list;
    } finally {
      rs.close();
    }
  }

  async flowDownloadedChapters(bookUrl: string): Promise<number[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("SELECT chapterIndex FROM read_aloud_audio_downloads WHERE bookUrl = ?", [bookUrl]);
    try {
      if (!rs.goToNextRow()) {
        return [];
      }
      const list: number[] = [];
      do {
        list.push(rs.getLong(0));
      } while (rs.goToNextRow());
      return list;
    } finally {
      rs.close();
    }
  }

  async getOne(bookUrl: string, chapterIndex: number): Promise<ReadAloudAudioDownload | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql("SELECT * FROM read_aloud_audio_downloads WHERE bookUrl = ? AND chapterIndex = ?", [bookUrl, chapterIndex]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return ReadAloudAudioDownloadDaoImpl.read("ReadAloudAudioDownload", rs) as ReadAloudAudioDownload;
    } finally {
      rs.close();
    }
  }

  async delete(bookUrl: string, chapterIndex: number): Promise<void> {
    await this.store.executeSql("DELETE FROM read_aloud_audio_downloads WHERE bookUrl = ? AND chapterIndex = ?", [bookUrl, chapterIndex]);
  }

  async deleteForBook(bookUrl: string): Promise<void> {
    await this.store.executeSql("DELETE FROM read_aloud_audio_downloads WHERE bookUrl = ?", [bookUrl]);
  }

  /** 行 → 实体：只读结果集里真实存在的列（显式列表查询也可能缺列，缺列保留实体默认值） */
  private static read(entity: string, rs: relationalStore.ResultSet): ReadAloudAudioDownload {
  const m: ReadAloudAudioDownload = new ReadAloudAudioDownload();
  const i0: number = ReadAloudAudioDownloadDaoImpl.idx(rs, "bookUrl");
  if (i0 >= 0 && !rs.isColumnNull(i0)) {
    m.bookUrl = rs.getString(i0);
  }
  const i1: number = ReadAloudAudioDownloadDaoImpl.idx(rs, "chapterIndex");
  if (i1 >= 0 && !rs.isColumnNull(i1)) {
    m.chapterIndex = rs.getLong(i1);
  }
  const i2: number = ReadAloudAudioDownloadDaoImpl.idx(rs, "title");
  if (i2 >= 0 && !rs.isColumnNull(i2)) {
    m.title = rs.getString(i2);
  }
  const i3: number = ReadAloudAudioDownloadDaoImpl.idx(rs, "files");
  if (i3 >= 0 && !rs.isColumnNull(i3)) {
    m.files = rs.getString(i3);
  }
  const i4: number = ReadAloudAudioDownloadDaoImpl.idx(rs, "createTime");
  if (i4 >= 0 && !rs.isColumnNull(i4)) {
    m.createTime = rs.getLong(i4);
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
  /** 上游 @Upsert：整行写（Room 的 Upsert = insert-or-update），本端用 INSERT OR REPLACE 等价 */
  async upsert(item: ReadAloudAudioDownload): Promise<void> {
    await this.store.executeSql("INSERT OR REPLACE INTO read_aloud_audio_downloads(bookUrl, chapterIndex, title, files, createTime) VALUES(?,?,?,?,?)", [item.bookUrl, item.chapterIndex, item.title, item.files, item.createTime]);
  }

  /** 上游 vararg 的批量等价 */
  async upsertAll(items: ReadAloudAudioDownload[]): Promise<void> {
    for (const item of items) {
      await this.upsert(item);
    }
  }
}
