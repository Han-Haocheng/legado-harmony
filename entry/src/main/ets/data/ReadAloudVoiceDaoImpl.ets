import { relationalStore } from '@kit.ArkData';
import { BookVoiceBindingEntity } from './entities/BookVoiceBindingEntity';
import { ReadAloudVoiceEntity } from './entities/ReadAloudVoiceEntity';
import { ReadAloudVoiceDao } from './dao/ReadAloudVoiceDao';

/**
 * ReadAloudVoiceDao 的 RDB 实现 —— 上游 data/dao/ReadAloudVoiceDao.kt 的 16 个方法逐个对应。
 * 查询 SQL 由上游 @Query 逐字转换（:param → ? 占位符，字符串字面量不参与替换）。
 * 上游 Room 的同步 / Flow 形态在本端统一成 Promise。
 */
export class ReadAloudVoiceDaoImpl implements ReadAloudVoiceDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async observeVoices(): Promise<ReadAloudVoiceEntity[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from read_aloud_voices where excluded = 0", []);
    try {
      const list: ReadAloudVoiceEntity[] = [];
      while (rs.goToNextRow()) {
        list.push(ReadAloudVoiceDaoImpl.read("ReadAloudVoiceEntity", rs) as ReadAloudVoiceEntity);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async getVoices(): Promise<ReadAloudVoiceEntity[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from read_aloud_voices order by available desc, enabled desc, displayName collate nocase", []);
    try {
      const list: ReadAloudVoiceEntity[] = [];
      while (rs.goToNextRow()) {
        list.push(ReadAloudVoiceDaoImpl.read("ReadAloudVoiceEntity", rs) as ReadAloudVoiceEntity);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async getEnabledVoices(): Promise<ReadAloudVoiceEntity[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from read_aloud_voices where enabled = 1 and available = 1 and excluded = 0", []);
    try {
      const list: ReadAloudVoiceEntity[] = [];
      while (rs.goToNextRow()) {
        list.push(ReadAloudVoiceDaoImpl.read("ReadAloudVoiceEntity", rs) as ReadAloudVoiceEntity);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async countExcludedVoices(): Promise<number> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select count(*) from read_aloud_voices where excluded = 1", []);
    try {
      if (!rs.goToNextRow()) {
        return 0;
      }
      return rs.getLong(0);
    } finally {
      rs.close();
    }
  }

  async getHttpEmotionCatalog(engineId: string): Promise<string | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select emotionCatalogJson from read_aloud_voices where engineType = 'http'", []);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return rs.isColumnNull(0) ? null : rs.getString(0);
    } finally {
      rs.close();
    }
  }

  async deleteHttpVoices(engineId: string): Promise<void> {
    await this.store.executeSql("delete from read_aloud_voices where engineType = 'http' and engineId = ?", [engineId]);
  }

  async deleteOrphanedHttpVoices(): Promise<void> {
    await this.store.executeSql("delete from read_aloud_voices where engineType = 'http'", []);
  }

  async upsertVoices(voices: ReadAloudVoiceEntity[]): Promise<void> {
    if (voices.length === 0) {
      return;
    }
    // Room 对集合参数按元素展开成多行 VALUES(?,…),(?,…)：占位符与绑定值都跟着长度走。
    const rows: string[] = [];
    const args: relationalStore.ValueType[] = [];
    for (let i: number = 0; i < voices.length; i++) {
      rows.push('(?,?,?,?,?,?,?,?,?,?,?,?,?,?)');
      const rowValues: relationalStore.ValueType[] = ReadAloudVoiceDaoImpl.valuesReadAloudVoiceEntity(voices[i]);
      for (let j: number = 0; j < rowValues.length; j++) {
        args.push(rowValues[j]);
      }
    }
    await this.store.executeSql("INSERT OR REPLACE INTO read_aloud_voices(id, engineType, engineId, speakerId, displayName, traitsJson, emotionCatalogJson, managedBy, enabled, available, excluded, revision, createdAt, updatedAt) VALUES " + rows.join(', '), args);
  }

  async getVoice(id: string): Promise<ReadAloudVoiceEntity | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from read_aloud_voices where id = ? limit 1", [id]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return ReadAloudVoiceDaoImpl.read("ReadAloudVoiceEntity", rs) as ReadAloudVoiceEntity;
    } finally {
      rs.close();
    }
  }

  async upsertVoice(voice: ReadAloudVoiceEntity): Promise<void> {
    await this.store.executeSql("INSERT OR REPLACE INTO read_aloud_voices(id, engineType, engineId, speakerId, displayName, traitsJson, emotionCatalogJson, managedBy, enabled, available, excluded, revision, createdAt, updatedAt) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?)", ReadAloudVoiceDaoImpl.valuesReadAloudVoiceEntity(voice));
  }

  async deleteVoice(voice: ReadAloudVoiceEntity): Promise<void> {
    await this.store.executeSql("DELETE FROM read_aloud_voices WHERE id = ?", ReadAloudVoiceDaoImpl.pkValuesReadAloudVoiceEntity(voice));
  }

  async observeBindings(bookUrl: string): Promise<BookVoiceBindingEntity[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from book_voice_bindings where bookUrl = ?", [bookUrl]);
    try {
      const list: BookVoiceBindingEntity[] = [];
      while (rs.goToNextRow()) {
        list.push(ReadAloudVoiceDaoImpl.read("BookVoiceBindingEntity", rs) as BookVoiceBindingEntity);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async getBindings(bookUrl: string): Promise<BookVoiceBindingEntity[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from book_voice_bindings where bookUrl = ?", [bookUrl]);
    try {
      const list: BookVoiceBindingEntity[] = [];
      while (rs.goToNextRow()) {
        list.push(ReadAloudVoiceDaoImpl.read("BookVoiceBindingEntity", rs) as BookVoiceBindingEntity);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async getBinding(bookUrl: string, subjectType: string, subjectId: string): Promise<BookVoiceBindingEntity | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from book_voice_bindings where bookUrl = ?", [bookUrl]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return ReadAloudVoiceDaoImpl.read("BookVoiceBindingEntity", rs) as BookVoiceBindingEntity;
    } finally {
      rs.close();
    }
  }

  async upsertBinding(binding: BookVoiceBindingEntity): Promise<void> {
    await this.store.executeSql("INSERT OR REPLACE INTO book_voice_bindings(bookUrl, subjectType, subjectId, voiceId, locked, source, confidence, createdAt, updatedAt) VALUES(?,?,?,?,?,?,?,?,?)", ReadAloudVoiceDaoImpl.valuesBookVoiceBindingEntity(binding));
  }

  async deleteBinding(binding: BookVoiceBindingEntity): Promise<void> {
    await this.store.executeSql("DELETE FROM book_voice_bindings WHERE bookUrl = ? AND subjectType = ? AND subjectId = ?", ReadAloudVoiceDaoImpl.pkValuesBookVoiceBindingEntity(binding));
  }

  /** 行 → 实体：只读结果集里真实存在的列（显式列表查询也可能缺列，缺列保留实体默认值） */
  private static read(entity: string, rs: relationalStore.ResultSet): ReadAloudVoiceEntity | BookVoiceBindingEntity {
    if (entity === "ReadAloudVoiceEntity") {
      const m: ReadAloudVoiceEntity = new ReadAloudVoiceEntity();
      const i0: number = ReadAloudVoiceDaoImpl.idx(rs, "id");
      if (i0 >= 0 && !rs.isColumnNull(i0)) {
        m.id = rs.getString(i0);
      }
      const i1: number = ReadAloudVoiceDaoImpl.idx(rs, "engineType");
      if (i1 >= 0 && !rs.isColumnNull(i1)) {
        m.engineType = rs.getString(i1);
      }
      const i2: number = ReadAloudVoiceDaoImpl.idx(rs, "engineId");
      if (i2 >= 0 && !rs.isColumnNull(i2)) {
        m.engineId = rs.getString(i2);
      }
      const i3: number = ReadAloudVoiceDaoImpl.idx(rs, "speakerId");
      if (i3 >= 0 && !rs.isColumnNull(i3)) {
        m.speakerId = rs.getString(i3);
      }
      const i4: number = ReadAloudVoiceDaoImpl.idx(rs, "displayName");
      if (i4 >= 0 && !rs.isColumnNull(i4)) {
        m.displayName = rs.getString(i4);
      }
      const i5: number = ReadAloudVoiceDaoImpl.idx(rs, "traitsJson");
      if (i5 >= 0 && !rs.isColumnNull(i5)) {
        m.traitsJson = rs.getString(i5);
      }
      const i6: number = ReadAloudVoiceDaoImpl.idx(rs, "emotionCatalogJson");
      if (i6 >= 0 && !rs.isColumnNull(i6)) {
        m.emotionCatalogJson = rs.getString(i6);
      }
      const i7: number = ReadAloudVoiceDaoImpl.idx(rs, "managedBy");
      if (i7 >= 0 && !rs.isColumnNull(i7)) {
        m.managedBy = rs.getString(i7);
      }
      const i8: number = ReadAloudVoiceDaoImpl.idx(rs, "enabled");
      if (i8 >= 0 && !rs.isColumnNull(i8)) {
        m.enabled = rs.getLong(i8) !== 0;
      }
      const i9: number = ReadAloudVoiceDaoImpl.idx(rs, "available");
      if (i9 >= 0 && !rs.isColumnNull(i9)) {
        m.available = rs.getLong(i9) !== 0;
      }
      const i10: number = ReadAloudVoiceDaoImpl.idx(rs, "excluded");
      if (i10 >= 0 && !rs.isColumnNull(i10)) {
        m.excluded = rs.getLong(i10) !== 0;
      }
      const i11: number = ReadAloudVoiceDaoImpl.idx(rs, "revision");
      if (i11 >= 0 && !rs.isColumnNull(i11)) {
        m.revision = rs.getLong(i11);
      }
      const i12: number = ReadAloudVoiceDaoImpl.idx(rs, "createdAt");
      if (i12 >= 0 && !rs.isColumnNull(i12)) {
        m.createdAt = rs.getLong(i12);
      }
      const i13: number = ReadAloudVoiceDaoImpl.idx(rs, "updatedAt");
      if (i13 >= 0 && !rs.isColumnNull(i13)) {
        m.updatedAt = rs.getLong(i13);
      }
      return m;
    }
    if (entity === "BookVoiceBindingEntity") {
      const m: BookVoiceBindingEntity = new BookVoiceBindingEntity();
      const i0: number = ReadAloudVoiceDaoImpl.idx(rs, "bookUrl");
      if (i0 >= 0 && !rs.isColumnNull(i0)) {
        m.bookUrl = rs.getString(i0);
      }
      const i1: number = ReadAloudVoiceDaoImpl.idx(rs, "subjectType");
      if (i1 >= 0 && !rs.isColumnNull(i1)) {
        m.subjectType = rs.getString(i1);
      }
      const i2: number = ReadAloudVoiceDaoImpl.idx(rs, "subjectId");
      if (i2 >= 0 && !rs.isColumnNull(i2)) {
        m.subjectId = rs.getString(i2);
      }
      const i3: number = ReadAloudVoiceDaoImpl.idx(rs, "voiceId");
      if (i3 >= 0 && !rs.isColumnNull(i3)) {
        m.voiceId = rs.getString(i3);
      }
      const i4: number = ReadAloudVoiceDaoImpl.idx(rs, "locked");
      if (i4 >= 0 && !rs.isColumnNull(i4)) {
        m.locked = rs.getLong(i4) !== 0;
      }
      const i5: number = ReadAloudVoiceDaoImpl.idx(rs, "source");
      if (i5 >= 0 && !rs.isColumnNull(i5)) {
        m.source = rs.getString(i5);
      }
      const i6: number = ReadAloudVoiceDaoImpl.idx(rs, "confidence");
      if (i6 >= 0 && !rs.isColumnNull(i6)) {
        m.confidence = rs.getDouble(i6);
      }
      const i7: number = ReadAloudVoiceDaoImpl.idx(rs, "createdAt");
      if (i7 >= 0 && !rs.isColumnNull(i7)) {
        m.createdAt = rs.getLong(i7);
      }
      const i8: number = ReadAloudVoiceDaoImpl.idx(rs, "updatedAt");
      if (i8 >= 0 && !rs.isColumnNull(i8)) {
        m.updatedAt = rs.getLong(i8);
      }
      return m;
    }
    throw new Error("未知实体: " + entity);
  }

  private static idx(rs: relationalStore.ResultSet, column: string): number {
    try {
      return rs.getColumnIndex(column);
    } catch (err) {
      return -1;
    }
  }

  /** ReadAloudVoiceEntity → 全列绑定值（boolean 落 1/0） */
  private static valuesReadAloudVoiceEntity(m: ReadAloudVoiceEntity): relationalStore.ValueType[] {
    return [m.id, m.engineType, m.engineId, m.speakerId, m.displayName, m.traitsJson, m.emotionCatalogJson, m.managedBy, m.enabled ? 1 : 0, m.available ? 1 : 0, m.excluded ? 1 : 0, m.revision, m.createdAt, m.updatedAt];
  }

  /** ReadAloudVoiceEntity → UPDATE 的 SET 列（主键之外）+ WHERE 主键 */
  private static setValuesReadAloudVoiceEntity(m: ReadAloudVoiceEntity): relationalStore.ValueType[] {
    return [m.engineType, m.engineId, m.speakerId, m.displayName, m.traitsJson, m.emotionCatalogJson, m.managedBy, m.enabled ? 1 : 0, m.available ? 1 : 0, m.excluded ? 1 : 0, m.revision, m.createdAt, m.updatedAt, m.id];
  }

  /** ReadAloudVoiceEntity → DELETE 的主键绑定值 */
  private static pkValuesReadAloudVoiceEntity(m: ReadAloudVoiceEntity): relationalStore.ValueType[] {
    return [m.id];
  }

  /** BookVoiceBindingEntity → 全列绑定值（boolean 落 1/0） */
  private static valuesBookVoiceBindingEntity(m: BookVoiceBindingEntity): relationalStore.ValueType[] {
    return [m.bookUrl, m.subjectType, m.subjectId, m.voiceId, m.locked ? 1 : 0, m.source, m.confidence, m.createdAt, m.updatedAt];
  }

  /** BookVoiceBindingEntity → UPDATE 的 SET 列（主键之外）+ WHERE 主键 */
  private static setValuesBookVoiceBindingEntity(m: BookVoiceBindingEntity): relationalStore.ValueType[] {
    return [m.voiceId, m.locked ? 1 : 0, m.source, m.confidence, m.createdAt, m.updatedAt, m.bookUrl, m.subjectType, m.subjectId];
  }

  /** BookVoiceBindingEntity → DELETE 的主键绑定值 */
  private static pkValuesBookVoiceBindingEntity(m: BookVoiceBindingEntity): relationalStore.ValueType[] {
    return [m.bookUrl, m.subjectType, m.subjectId];
  }
}
