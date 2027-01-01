import { relationalStore } from '@kit.ArkData';
import { BookCharacterEvent } from './entities/BookCharacterEvent';
import { BookCharacterProfile } from './entities/BookCharacterProfile';
import { BookCharacterRelation } from './entities/BookCharacterRelation';
import { BookKnowledgeEntry } from './entities/BookKnowledgeEntry';
import { BookOutlineNode } from './entities/BookOutlineNode';
import { BookKnowledgeDao } from './dao/BookKnowledgeDao';

/**
 * BookKnowledgeDao 的 RDB 实现 —— 上游 data/dao/BookKnowledgeDao.kt 的 18 个方法逐个对应。
 * 查询 SQL 由上游 @Query 逐字转换（:param → ? 占位符，字符串字面量不参与替换）。
 * 上游 Room 的同步 / Flow 形态在本端统一成 Promise。
 */
export class BookKnowledgeDaoImpl implements BookKnowledgeDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async searchCharacterProfiles(bookUrl: string, query: string, limit: number): Promise<BookCharacterProfile[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from book_character_profiles where bookUrl = ? and status != ${BookCharacterProfile.STATUS_DELETED} and (? = '' or name like '%' || ? || '%' or aliasesJson like '%' || ? || '%' or summary like '%' || ? || '%') order by updatedAt desc limit ?", [bookUrl, query, query, query, query, limit]);
    try {
      const list: BookCharacterProfile[] = [];
      while (rs.goToNextRow()) {
        list.push(BookKnowledgeDaoImpl.read("BookCharacterProfile", rs) as BookCharacterProfile);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async getCharacterProfiles(bookUrl: string, limit: number): Promise<BookCharacterProfile[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from book_character_profiles where bookUrl = ? and status != ${BookCharacterProfile.STATUS_DELETED} order by updatedAt desc limit ?", [bookUrl, limit]);
    try {
      const list: BookCharacterProfile[] = [];
      while (rs.goToNextRow()) {
        list.push(BookKnowledgeDaoImpl.read("BookCharacterProfile", rs) as BookCharacterProfile);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async getCharacterProfile(bookUrl: string, idOrName: string): Promise<BookCharacterProfile | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from book_character_profiles where bookUrl = ? and status != ${BookCharacterProfile.STATUS_DELETED} and (id = ? or name = ? or aliasesJson like '%' || ? || '%') order by updatedAt desc limit 1", [bookUrl, idOrName, idOrName, idOrName]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return BookKnowledgeDaoImpl.read("BookCharacterProfile", rs) as BookCharacterProfile;
    } finally {
      rs.close();
    }
  }

  async getCharacterEvents(bookUrl: string, characterId: string, maxChapterIndex: number, limit: number): Promise<BookCharacterEvent[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from book_character_events where bookUrl = ? and (? is null or characterId = ?) and (? is null or chapterIndex is null or chapterIndex <= ?) order by coalesce(chapterIndex, 2147483647), importance desc, updatedAt desc limit ?", [bookUrl, characterId, characterId, maxChapterIndex, maxChapterIndex, limit]);
    try {
      const list: BookCharacterEvent[] = [];
      while (rs.goToNextRow()) {
        list.push(BookKnowledgeDaoImpl.read("BookCharacterEvent", rs) as BookCharacterEvent);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async getCharacterRelations(bookUrl: string, characterId: string, limit: number): Promise<BookCharacterRelation[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from book_character_relations where bookUrl = ? and status != ${BookCharacterProfile.STATUS_DELETED} and (fromCharacterId = ? or toCharacterId = ?) order by updatedAt desc limit ?", [bookUrl, characterId, characterId, limit]);
    try {
      const list: BookCharacterRelation[] = [];
      while (rs.goToNextRow()) {
        list.push(BookKnowledgeDaoImpl.read("BookCharacterRelation", rs) as BookCharacterRelation);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async getBookCharacterRelations(bookUrl: string, limit: number): Promise<BookCharacterRelation[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from book_character_relations where bookUrl = ? and status != ${BookCharacterProfile.STATUS_DELETED} order by updatedAt desc limit ?", [bookUrl, limit]);
    try {
      const list: BookCharacterRelation[] = [];
      while (rs.goToNextRow()) {
        list.push(BookKnowledgeDaoImpl.read("BookCharacterRelation", rs) as BookCharacterRelation);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async searchKnowledgeEntries(bookUrl: string, query: string, type: string, chapterIndex: number, limit: number): Promise<BookKnowledgeEntry[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from book_knowledge_entries where bookUrl = ? and (? is null or type = ?) and (? is null or (scopeStartChapter is null or scopeStartChapter <= ?) and (scopeEndChapter is null or scopeEndChapter >= ?)) and (? = '' or title like '%' || ? || '%' or keywordsJson like '%' || ? || '%' or content like '%' || ? || '%') order by priority desc, updatedAt desc limit ?", [bookUrl, type, type, chapterIndex, chapterIndex, chapterIndex, query, query, query, query, limit]);
    try {
      const list: BookKnowledgeEntry[] = [];
      while (rs.goToNextRow()) {
        list.push(BookKnowledgeDaoImpl.read("BookKnowledgeEntry", rs) as BookKnowledgeEntry);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async getOutlineNodes(bookUrl: string, chapterIndex: number, nodeType: string, limit: number): Promise<BookOutlineNode[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from book_outline_nodes where bookUrl = ? and (? is null or nodeType = ?) and (? is null or (startChapterIndex is null or startChapterIndex <= ?) and (endChapterIndex is null or endChapterIndex >= ?)) order by coalesce(startChapterIndex, -1), `order`, updatedAt desc limit ?", [bookUrl, nodeType, nodeType, chapterIndex, chapterIndex, chapterIndex, limit]);
    try {
      const list: BookOutlineNode[] = [];
      while (rs.goToNextRow()) {
        list.push(BookKnowledgeDaoImpl.read("BookOutlineNode", rs) as BookOutlineNode);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async upsertCharacterProfile(profile: BookCharacterProfile): Promise<void> {
    await this.store.executeSql("INSERT OR REPLACE INTO book_character_profiles(id, bookUrl, name, aliasesJson, avatarUri, tagsJson, role, voiceGender, voiceAgeBand, personality, summary, status, source, confidence, schemaVersion, createdAt, updatedAt) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)", BookKnowledgeDaoImpl.valuesBookCharacterProfile(profile));
  }

  async upsertCharacterEvent(event: BookCharacterEvent): Promise<void> {
    await this.store.executeSql("INSERT OR REPLACE INTO book_character_events(id, bookUrl, characterId, chapterIndex, chapterTitle, eventTimeText, content, importance, sourceTextHash, evidenceJson, source, confidence, schemaVersion, createdAt, updatedAt) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)", BookKnowledgeDaoImpl.valuesBookCharacterEvent(event));
  }

  async upsertCharacterRelation(relation: BookCharacterRelation): Promise<void> {
    await this.store.executeSql("INSERT OR REPLACE INTO book_character_relations(id, bookUrl, fromCharacterId, toCharacterId, relationType, summary, attitude, evidenceJson, chapterIndex, status, source, confidence, schemaVersion, createdAt, updatedAt) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)", BookKnowledgeDaoImpl.valuesBookCharacterRelation(relation));
  }

  async upsertKnowledgeEntry(entry: BookKnowledgeEntry): Promise<void> {
    await this.store.executeSql("INSERT OR REPLACE INTO book_knowledge_entries(id, bookUrl, type, title, keywordsJson, content, scopeStartChapter, scopeEndChapter, priority, source, confidence, evidenceJson, schemaVersion, createdAt, updatedAt) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)", BookKnowledgeDaoImpl.valuesBookKnowledgeEntry(entry));
  }

  async upsertOutlineNode(node: BookOutlineNode): Promise<void> {
    await this.store.executeSql("INSERT OR REPLACE INTO book_outline_nodes(id, bookUrl, parentId, nodeType, title, summary, startChapterIndex, endChapterIndex, `order`, source, confidence, schemaVersion, createdAt, updatedAt) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?)", BookKnowledgeDaoImpl.valuesBookOutlineNode(node));
  }

  async deleteCharacterProfile(bookUrl: string, characterId: string): Promise<void> {
    await this.store.executeSql("delete from book_character_profiles where bookUrl = ? and id = ?", [bookUrl, characterId]);
  }

  async deleteRelationsForCharacter(characterId: string): Promise<void> {
    await this.store.executeSql("update book_character_relations set status = ${BookCharacterProfile.STATUS_DELETED} where fromCharacterId = ? or toCharacterId = ?", [characterId]);
  }

  async deleteEventsForCharacter(bookUrl: string, characterId: string): Promise<void> {
    await this.store.executeSql("delete from book_character_events where bookUrl = ? and characterId = ?", [bookUrl, characterId]);
  }

  async deleteCharacterRelation(relationId: string): Promise<void> {
    await this.store.executeSql("delete from book_character_relations where id = ?", [relationId]);
  }

  async deleteKnowledgeEntry(entryId: string): Promise<void> {
    await this.store.executeSql("delete from book_knowledge_entries where id = ?", [entryId]);
  }

  /** 行 → 实体：只读结果集里真实存在的列（显式列表查询也可能缺列，缺列保留实体默认值） */
  private static read(entity: string, rs: relationalStore.ResultSet): BookCharacterProfile | BookCharacterEvent | BookCharacterRelation | BookKnowledgeEntry | BookOutlineNode {
    if (entity === "BookCharacterProfile") {
      const m: BookCharacterProfile = new BookCharacterProfile();
      const i0: number = BookKnowledgeDaoImpl.idx(rs, "id");
      if (i0 >= 0 && !rs.isColumnNull(i0)) {
        m.id = rs.getString(i0);
      }
      const i1: number = BookKnowledgeDaoImpl.idx(rs, "bookUrl");
      if (i1 >= 0 && !rs.isColumnNull(i1)) {
        m.bookUrl = rs.getString(i1);
      }
      const i2: number = BookKnowledgeDaoImpl.idx(rs, "name");
      if (i2 >= 0 && !rs.isColumnNull(i2)) {
        m.name = rs.getString(i2);
      }
      const i3: number = BookKnowledgeDaoImpl.idx(rs, "aliasesJson");
      if (i3 >= 0 && !rs.isColumnNull(i3)) {
        m.aliasesJson = rs.getString(i3);
      }
      const i4: number = BookKnowledgeDaoImpl.idx(rs, "avatarUri");
      if (i4 >= 0 && !rs.isColumnNull(i4)) {
        m.avatarUri = rs.getString(i4);
      }
      const i5: number = BookKnowledgeDaoImpl.idx(rs, "tagsJson");
      if (i5 >= 0 && !rs.isColumnNull(i5)) {
        m.tagsJson = rs.getString(i5);
      }
      const i6: number = BookKnowledgeDaoImpl.idx(rs, "role");
      if (i6 >= 0 && !rs.isColumnNull(i6)) {
        m.role = rs.getString(i6);
      }
      const i7: number = BookKnowledgeDaoImpl.idx(rs, "voiceGender");
      if (i7 >= 0 && !rs.isColumnNull(i7)) {
        m.voiceGender = rs.getString(i7);
      }
      const i8: number = BookKnowledgeDaoImpl.idx(rs, "voiceAgeBand");
      if (i8 >= 0 && !rs.isColumnNull(i8)) {
        m.voiceAgeBand = rs.getString(i8);
      }
      const i9: number = BookKnowledgeDaoImpl.idx(rs, "personality");
      if (i9 >= 0 && !rs.isColumnNull(i9)) {
        m.personality = rs.getString(i9);
      }
      const i10: number = BookKnowledgeDaoImpl.idx(rs, "summary");
      if (i10 >= 0 && !rs.isColumnNull(i10)) {
        m.summary = rs.getString(i10);
      }
      const i11: number = BookKnowledgeDaoImpl.idx(rs, "status");
      if (i11 >= 0 && !rs.isColumnNull(i11)) {
        m.status = rs.getLong(i11);
      }
      const i12: number = BookKnowledgeDaoImpl.idx(rs, "source");
      if (i12 >= 0 && !rs.isColumnNull(i12)) {
        m.source = rs.getString(i12);
      }
      const i13: number = BookKnowledgeDaoImpl.idx(rs, "confidence");
      if (i13 >= 0 && !rs.isColumnNull(i13)) {
        m.confidence = rs.getDouble(i13);
      }
      const i14: number = BookKnowledgeDaoImpl.idx(rs, "schemaVersion");
      if (i14 >= 0 && !rs.isColumnNull(i14)) {
        m.schemaVersion = rs.getLong(i14);
      }
      const i15: number = BookKnowledgeDaoImpl.idx(rs, "createdAt");
      if (i15 >= 0 && !rs.isColumnNull(i15)) {
        m.createdAt = rs.getLong(i15);
      }
      const i16: number = BookKnowledgeDaoImpl.idx(rs, "updatedAt");
      if (i16 >= 0 && !rs.isColumnNull(i16)) {
        m.updatedAt = rs.getLong(i16);
      }
      return m;
    }
    if (entity === "BookCharacterEvent") {
      const m: BookCharacterEvent = new BookCharacterEvent();
      const i0: number = BookKnowledgeDaoImpl.idx(rs, "id");
      if (i0 >= 0 && !rs.isColumnNull(i0)) {
        m.id = rs.getString(i0);
      }
      const i1: number = BookKnowledgeDaoImpl.idx(rs, "bookUrl");
      if (i1 >= 0 && !rs.isColumnNull(i1)) {
        m.bookUrl = rs.getString(i1);
      }
      const i2: number = BookKnowledgeDaoImpl.idx(rs, "characterId");
      if (i2 >= 0 && !rs.isColumnNull(i2)) {
        m.characterId = rs.getString(i2);
      }
      const i3: number = BookKnowledgeDaoImpl.idx(rs, "chapterIndex");
      if (i3 >= 0 && !rs.isColumnNull(i3)) {
        m.chapterIndex = rs.getLong(i3);
      }
      const i4: number = BookKnowledgeDaoImpl.idx(rs, "chapterTitle");
      if (i4 >= 0 && !rs.isColumnNull(i4)) {
        m.chapterTitle = rs.getString(i4);
      }
      const i5: number = BookKnowledgeDaoImpl.idx(rs, "eventTimeText");
      if (i5 >= 0 && !rs.isColumnNull(i5)) {
        m.eventTimeText = rs.getString(i5);
      }
      const i6: number = BookKnowledgeDaoImpl.idx(rs, "content");
      if (i6 >= 0 && !rs.isColumnNull(i6)) {
        m.content = rs.getString(i6);
      }
      const i7: number = BookKnowledgeDaoImpl.idx(rs, "importance");
      if (i7 >= 0 && !rs.isColumnNull(i7)) {
        m.importance = rs.getLong(i7);
      }
      const i8: number = BookKnowledgeDaoImpl.idx(rs, "sourceTextHash");
      if (i8 >= 0 && !rs.isColumnNull(i8)) {
        m.sourceTextHash = rs.getString(i8);
      }
      const i9: number = BookKnowledgeDaoImpl.idx(rs, "evidenceJson");
      if (i9 >= 0 && !rs.isColumnNull(i9)) {
        m.evidenceJson = rs.getString(i9);
      }
      const i10: number = BookKnowledgeDaoImpl.idx(rs, "source");
      if (i10 >= 0 && !rs.isColumnNull(i10)) {
        m.source = rs.getString(i10);
      }
      const i11: number = BookKnowledgeDaoImpl.idx(rs, "confidence");
      if (i11 >= 0 && !rs.isColumnNull(i11)) {
        m.confidence = rs.getDouble(i11);
      }
      const i12: number = BookKnowledgeDaoImpl.idx(rs, "schemaVersion");
      if (i12 >= 0 && !rs.isColumnNull(i12)) {
        m.schemaVersion = rs.getLong(i12);
      }
      const i13: number = BookKnowledgeDaoImpl.idx(rs, "createdAt");
      if (i13 >= 0 && !rs.isColumnNull(i13)) {
        m.createdAt = rs.getLong(i13);
      }
      const i14: number = BookKnowledgeDaoImpl.idx(rs, "updatedAt");
      if (i14 >= 0 && !rs.isColumnNull(i14)) {
        m.updatedAt = rs.getLong(i14);
      }
      return m;
    }
    if (entity === "BookCharacterRelation") {
      const m: BookCharacterRelation = new BookCharacterRelation();
      const i0: number = BookKnowledgeDaoImpl.idx(rs, "id");
      if (i0 >= 0 && !rs.isColumnNull(i0)) {
        m.id = rs.getString(i0);
      }
      const i1: number = BookKnowledgeDaoImpl.idx(rs, "bookUrl");
      if (i1 >= 0 && !rs.isColumnNull(i1)) {
        m.bookUrl = rs.getString(i1);
      }
      const i2: number = BookKnowledgeDaoImpl.idx(rs, "fromCharacterId");
      if (i2 >= 0 && !rs.isColumnNull(i2)) {
        m.fromCharacterId = rs.getString(i2);
      }
      const i3: number = BookKnowledgeDaoImpl.idx(rs, "toCharacterId");
      if (i3 >= 0 && !rs.isColumnNull(i3)) {
        m.toCharacterId = rs.getString(i3);
      }
      const i4: number = BookKnowledgeDaoImpl.idx(rs, "relationType");
      if (i4 >= 0 && !rs.isColumnNull(i4)) {
        m.relationType = rs.getString(i4);
      }
      const i5: number = BookKnowledgeDaoImpl.idx(rs, "summary");
      if (i5 >= 0 && !rs.isColumnNull(i5)) {
        m.summary = rs.getString(i5);
      }
      const i6: number = BookKnowledgeDaoImpl.idx(rs, "attitude");
      if (i6 >= 0 && !rs.isColumnNull(i6)) {
        m.attitude = rs.getString(i6);
      }
      const i7: number = BookKnowledgeDaoImpl.idx(rs, "evidenceJson");
      if (i7 >= 0 && !rs.isColumnNull(i7)) {
        m.evidenceJson = rs.getString(i7);
      }
      const i8: number = BookKnowledgeDaoImpl.idx(rs, "chapterIndex");
      if (i8 >= 0 && !rs.isColumnNull(i8)) {
        m.chapterIndex = rs.getLong(i8);
      }
      const i9: number = BookKnowledgeDaoImpl.idx(rs, "status");
      if (i9 >= 0 && !rs.isColumnNull(i9)) {
        m.status = rs.getLong(i9);
      }
      const i10: number = BookKnowledgeDaoImpl.idx(rs, "source");
      if (i10 >= 0 && !rs.isColumnNull(i10)) {
        m.source = rs.getString(i10);
      }
      const i11: number = BookKnowledgeDaoImpl.idx(rs, "confidence");
      if (i11 >= 0 && !rs.isColumnNull(i11)) {
        m.confidence = rs.getDouble(i11);
      }
      const i12: number = BookKnowledgeDaoImpl.idx(rs, "schemaVersion");
      if (i12 >= 0 && !rs.isColumnNull(i12)) {
        m.schemaVersion = rs.getLong(i12);
      }
      const i13: number = BookKnowledgeDaoImpl.idx(rs, "createdAt");
      if (i13 >= 0 && !rs.isColumnNull(i13)) {
        m.createdAt = rs.getLong(i13);
      }
      const i14: number = BookKnowledgeDaoImpl.idx(rs, "updatedAt");
      if (i14 >= 0 && !rs.isColumnNull(i14)) {
        m.updatedAt = rs.getLong(i14);
      }
      return m;
    }
    if (entity === "BookKnowledgeEntry") {
      const m: BookKnowledgeEntry = new BookKnowledgeEntry();
      const i0: number = BookKnowledgeDaoImpl.idx(rs, "id");
      if (i0 >= 0 && !rs.isColumnNull(i0)) {
        m.id = rs.getString(i0);
      }
      const i1: number = BookKnowledgeDaoImpl.idx(rs, "bookUrl");
      if (i1 >= 0 && !rs.isColumnNull(i1)) {
        m.bookUrl = rs.getString(i1);
      }
      const i2: number = BookKnowledgeDaoImpl.idx(rs, "type");
      if (i2 >= 0 && !rs.isColumnNull(i2)) {
        m.type = rs.getString(i2);
      }
      const i3: number = BookKnowledgeDaoImpl.idx(rs, "title");
      if (i3 >= 0 && !rs.isColumnNull(i3)) {
        m.title = rs.getString(i3);
      }
      const i4: number = BookKnowledgeDaoImpl.idx(rs, "keywordsJson");
      if (i4 >= 0 && !rs.isColumnNull(i4)) {
        m.keywordsJson = rs.getString(i4);
      }
      const i5: number = BookKnowledgeDaoImpl.idx(rs, "content");
      if (i5 >= 0 && !rs.isColumnNull(i5)) {
        m.content = rs.getString(i5);
      }
      const i6: number = BookKnowledgeDaoImpl.idx(rs, "scopeStartChapter");
      if (i6 >= 0 && !rs.isColumnNull(i6)) {
        m.scopeStartChapter = rs.getLong(i6);
      }
      const i7: number = BookKnowledgeDaoImpl.idx(rs, "scopeEndChapter");
      if (i7 >= 0 && !rs.isColumnNull(i7)) {
        m.scopeEndChapter = rs.getLong(i7);
      }
      const i8: number = BookKnowledgeDaoImpl.idx(rs, "priority");
      if (i8 >= 0 && !rs.isColumnNull(i8)) {
        m.priority = rs.getLong(i8);
      }
      const i9: number = BookKnowledgeDaoImpl.idx(rs, "source");
      if (i9 >= 0 && !rs.isColumnNull(i9)) {
        m.source = rs.getString(i9);
      }
      const i10: number = BookKnowledgeDaoImpl.idx(rs, "confidence");
      if (i10 >= 0 && !rs.isColumnNull(i10)) {
        m.confidence = rs.getDouble(i10);
      }
      const i11: number = BookKnowledgeDaoImpl.idx(rs, "evidenceJson");
      if (i11 >= 0 && !rs.isColumnNull(i11)) {
        m.evidenceJson = rs.getString(i11);
      }
      const i12: number = BookKnowledgeDaoImpl.idx(rs, "schemaVersion");
      if (i12 >= 0 && !rs.isColumnNull(i12)) {
        m.schemaVersion = rs.getLong(i12);
      }
      const i13: number = BookKnowledgeDaoImpl.idx(rs, "createdAt");
      if (i13 >= 0 && !rs.isColumnNull(i13)) {
        m.createdAt = rs.getLong(i13);
      }
      const i14: number = BookKnowledgeDaoImpl.idx(rs, "updatedAt");
      if (i14 >= 0 && !rs.isColumnNull(i14)) {
        m.updatedAt = rs.getLong(i14);
      }
      return m;
    }
    if (entity === "BookOutlineNode") {
      const m: BookOutlineNode = new BookOutlineNode();
      const i0: number = BookKnowledgeDaoImpl.idx(rs, "id");
      if (i0 >= 0 && !rs.isColumnNull(i0)) {
        m.id = rs.getString(i0);
      }
      const i1: number = BookKnowledgeDaoImpl.idx(rs, "bookUrl");
      if (i1 >= 0 && !rs.isColumnNull(i1)) {
        m.bookUrl = rs.getString(i1);
      }
      const i2: number = BookKnowledgeDaoImpl.idx(rs, "parentId");
      if (i2 >= 0 && !rs.isColumnNull(i2)) {
        m.parentId = rs.getString(i2);
      }
      const i3: number = BookKnowledgeDaoImpl.idx(rs, "nodeType");
      if (i3 >= 0 && !rs.isColumnNull(i3)) {
        m.nodeType = rs.getString(i3);
      }
      const i4: number = BookKnowledgeDaoImpl.idx(rs, "title");
      if (i4 >= 0 && !rs.isColumnNull(i4)) {
        m.title = rs.getString(i4);
      }
      const i5: number = BookKnowledgeDaoImpl.idx(rs, "summary");
      if (i5 >= 0 && !rs.isColumnNull(i5)) {
        m.summary = rs.getString(i5);
      }
      const i6: number = BookKnowledgeDaoImpl.idx(rs, "startChapterIndex");
      if (i6 >= 0 && !rs.isColumnNull(i6)) {
        m.startChapterIndex = rs.getLong(i6);
      }
      const i7: number = BookKnowledgeDaoImpl.idx(rs, "endChapterIndex");
      if (i7 >= 0 && !rs.isColumnNull(i7)) {
        m.endChapterIndex = rs.getLong(i7);
      }
      const i8: number = BookKnowledgeDaoImpl.idx(rs, "order");
      if (i8 >= 0 && !rs.isColumnNull(i8)) {
        m.order = rs.getLong(i8);
      }
      const i9: number = BookKnowledgeDaoImpl.idx(rs, "source");
      if (i9 >= 0 && !rs.isColumnNull(i9)) {
        m.source = rs.getString(i9);
      }
      const i10: number = BookKnowledgeDaoImpl.idx(rs, "confidence");
      if (i10 >= 0 && !rs.isColumnNull(i10)) {
        m.confidence = rs.getDouble(i10);
      }
      const i11: number = BookKnowledgeDaoImpl.idx(rs, "schemaVersion");
      if (i11 >= 0 && !rs.isColumnNull(i11)) {
        m.schemaVersion = rs.getLong(i11);
      }
      const i12: number = BookKnowledgeDaoImpl.idx(rs, "createdAt");
      if (i12 >= 0 && !rs.isColumnNull(i12)) {
        m.createdAt = rs.getLong(i12);
      }
      const i13: number = BookKnowledgeDaoImpl.idx(rs, "updatedAt");
      if (i13 >= 0 && !rs.isColumnNull(i13)) {
        m.updatedAt = rs.getLong(i13);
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

  /** BookCharacterProfile → 全列绑定值（boolean 落 1/0） */
  private static valuesBookCharacterProfile(m: BookCharacterProfile): relationalStore.ValueType[] {
    return [m.id, m.bookUrl, m.name, m.aliasesJson, m.avatarUri, m.tagsJson, m.role, m.voiceGender, m.voiceAgeBand, m.personality, m.summary, m.status, m.source, m.confidence, m.schemaVersion, m.createdAt, m.updatedAt];
  }

  /** BookCharacterProfile → UPDATE 的 SET 列（主键之外）+ WHERE 主键 */
  private static setValuesBookCharacterProfile(m: BookCharacterProfile): relationalStore.ValueType[] {
    return [m.bookUrl, m.name, m.aliasesJson, m.avatarUri, m.tagsJson, m.role, m.voiceGender, m.voiceAgeBand, m.personality, m.summary, m.status, m.source, m.confidence, m.schemaVersion, m.createdAt, m.updatedAt, m.id];
  }

  /** BookCharacterProfile → DELETE 的主键绑定值 */
  private static pkValuesBookCharacterProfile(m: BookCharacterProfile): relationalStore.ValueType[] {
    return [m.id];
  }

  /** BookCharacterEvent → 全列绑定值（boolean 落 1/0） */
  private static valuesBookCharacterEvent(m: BookCharacterEvent): relationalStore.ValueType[] {
    return [m.id, m.bookUrl, m.characterId, m.chapterIndex, m.chapterTitle, m.eventTimeText, m.content, m.importance, m.sourceTextHash, m.evidenceJson, m.source, m.confidence, m.schemaVersion, m.createdAt, m.updatedAt];
  }

  /** BookCharacterEvent → UPDATE 的 SET 列（主键之外）+ WHERE 主键 */
  private static setValuesBookCharacterEvent(m: BookCharacterEvent): relationalStore.ValueType[] {
    return [m.bookUrl, m.characterId, m.chapterIndex, m.chapterTitle, m.eventTimeText, m.content, m.importance, m.sourceTextHash, m.evidenceJson, m.source, m.confidence, m.schemaVersion, m.createdAt, m.updatedAt, m.id];
  }

  /** BookCharacterEvent → DELETE 的主键绑定值 */
  private static pkValuesBookCharacterEvent(m: BookCharacterEvent): relationalStore.ValueType[] {
    return [m.id];
  }

  /** BookCharacterRelation → 全列绑定值（boolean 落 1/0） */
  private static valuesBookCharacterRelation(m: BookCharacterRelation): relationalStore.ValueType[] {
    return [m.id, m.bookUrl, m.fromCharacterId, m.toCharacterId, m.relationType, m.summary, m.attitude, m.evidenceJson, m.chapterIndex, m.status, m.source, m.confidence, m.schemaVersion, m.createdAt, m.updatedAt];
  }

  /** BookCharacterRelation → UPDATE 的 SET 列（主键之外）+ WHERE 主键 */
  private static setValuesBookCharacterRelation(m: BookCharacterRelation): relationalStore.ValueType[] {
    return [m.bookUrl, m.fromCharacterId, m.toCharacterId, m.relationType, m.summary, m.attitude, m.evidenceJson, m.chapterIndex, m.status, m.source, m.confidence, m.schemaVersion, m.createdAt, m.updatedAt, m.id];
  }

  /** BookCharacterRelation → DELETE 的主键绑定值 */
  private static pkValuesBookCharacterRelation(m: BookCharacterRelation): relationalStore.ValueType[] {
    return [m.id];
  }

  /** BookKnowledgeEntry → 全列绑定值（boolean 落 1/0） */
  private static valuesBookKnowledgeEntry(m: BookKnowledgeEntry): relationalStore.ValueType[] {
    return [m.id, m.bookUrl, m.type, m.title, m.keywordsJson, m.content, m.scopeStartChapter, m.scopeEndChapter, m.priority, m.source, m.confidence, m.evidenceJson, m.schemaVersion, m.createdAt, m.updatedAt];
  }

  /** BookKnowledgeEntry → UPDATE 的 SET 列（主键之外）+ WHERE 主键 */
  private static setValuesBookKnowledgeEntry(m: BookKnowledgeEntry): relationalStore.ValueType[] {
    return [m.bookUrl, m.type, m.title, m.keywordsJson, m.content, m.scopeStartChapter, m.scopeEndChapter, m.priority, m.source, m.confidence, m.evidenceJson, m.schemaVersion, m.createdAt, m.updatedAt, m.id];
  }

  /** BookKnowledgeEntry → DELETE 的主键绑定值 */
  private static pkValuesBookKnowledgeEntry(m: BookKnowledgeEntry): relationalStore.ValueType[] {
    return [m.id];
  }

  /** BookOutlineNode → 全列绑定值（boolean 落 1/0） */
  private static valuesBookOutlineNode(m: BookOutlineNode): relationalStore.ValueType[] {
    return [m.id, m.bookUrl, m.parentId, m.nodeType, m.title, m.summary, m.startChapterIndex, m.endChapterIndex, m.order, m.source, m.confidence, m.schemaVersion, m.createdAt, m.updatedAt];
  }

  /** BookOutlineNode → UPDATE 的 SET 列（主键之外）+ WHERE 主键 */
  private static setValuesBookOutlineNode(m: BookOutlineNode): relationalStore.ValueType[] {
    return [m.bookUrl, m.parentId, m.nodeType, m.title, m.summary, m.startChapterIndex, m.endChapterIndex, m.order, m.source, m.confidence, m.schemaVersion, m.createdAt, m.updatedAt, m.id];
  }

  /** BookOutlineNode → DELETE 的主键绑定值 */
  private static pkValuesBookOutlineNode(m: BookOutlineNode): relationalStore.ValueType[] {
    return [m.id];
  }
}
