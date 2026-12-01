import { relationalStore } from '@kit.ArkData';
import { ChapterRoleAssignment } from './entities/ChapterRoleAssignment';
import { CastLastSeen, CastRef, ChapterRoleAssignmentDao,
  CharacterAssignmentCount } from './dao/ChapterRoleAssignmentDao';

const COLUMNS: string = 'bookUrl, chapterIndex, quoteOrdinal, characterId, characterName, '
  + 'voicePoolLabel, voiceEffect, createdAt, updatedAt';

/**
 * chapter_role_assignments 表的 RDB 实现 —— 上游 data/dao/ChapterRoleAssignmentDao.kt（159 行，13 个成员）
 * 逐项对位。主键是复合键 (bookUrl, chapterIndex, quoteOrdinal)，上游 @Upsert 对应 INSERT OR REPLACE。
 *
 * 三个投影类型（CastLastSeen / CastRef / CharacterAssignmentCount）来自 dao 文件本身，不另造。
 */
export class ChapterRoleAssignmentDaoImpl implements ChapterRoleAssignmentDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  /** 上游 WHERE bookUrl AND chapterIndex ORDER BY quoteOrdinal */
  async getForChapter(bookUrl: string, chapterIndex: number): Promise<ChapterRoleAssignment[]> {
    return this.queryList('SELECT ' + COLUMNS + ' FROM chapter_role_assignments'
      + ' WHERE bookUrl = ? AND chapterIndex = ? ORDER BY quoteOrdinal', [bookUrl, chapterIndex]);
  }

  /** 上游 WHERE bookUrl ORDER BY chapterIndex, quoteOrdinal */
  async getForBook(bookUrl: string): Promise<ChapterRoleAssignment[]> {
    return this.queryList('SELECT ' + COLUMNS + ' FROM chapter_role_assignments'
      + ' WHERE bookUrl = ? ORDER BY chapterIndex, quoteOrdinal', [bookUrl]);
  }

  /** 上游 SELECT DISTINCT chapterIndex WHERE bookUrl（目录页多角色图标用，无排序） */
  async getAssignedChapters(bookUrl: string): Promise<number[]> {
    return this.queryChapters(bookUrl);
  }

  /**
   * 上游 getLastSeenBefore：每个角色在 chapterIndex 之前最后一次说话的章号。
   * GROUP BY characterId, characterName —— 两套 id 与名字各分组一次供消费侧兜底。
   */
  async getLastSeenBefore(bookUrl: string, chapterIndex: number): Promise<CastLastSeen[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(
      'SELECT characterId AS characterId, characterName AS characterName,'
      + ' max(chapterIndex) AS lastChapterIndex FROM chapter_role_assignments'
      + ' WHERE bookUrl = ? AND chapterIndex < ? GROUP BY characterId, characterName',
      [bookUrl, chapterIndex]);
    const list: CastLastSeen[] = [];
    try {
      while (rs.goToNextRow()) {
        const row: CastLastSeen = new CastLastSeen();
        row.characterId = rs.getString(rs.getColumnIndex('characterId'));
        row.characterName = rs.getString(rs.getColumnIndex('characterName'));
        row.lastChapterIndex = rs.getLong(rs.getColumnIndex('lastChapterIndex'));
        list.push(row);
      }
    } finally {
      rs.close();
    }
    return list;
  }

  /** 上游 Flow 版本（同 SQL：DISTINCT chapterIndex WHERE bookUrl） */
  async flowAssignedChapters(bookUrl: string): Promise<number[]> {
    return this.queryChapters(bookUrl);
  }

  /** 上游 WHERE bookUrl AND chapterIndex AND quoteOrdinal；无行返回 null */
  async getOne(bookUrl: string, chapterIndex: number, ordinal: number): Promise<ChapterRoleAssignment | null> {
    const list: ChapterRoleAssignment[] = await this.queryList('SELECT ' + COLUMNS
      + ' FROM chapter_role_assignments WHERE bookUrl = ? AND chapterIndex = ? AND quoteOrdinal = ?',
      [bookUrl, chapterIndex, ordinal]);
    return list.length > 0 ? list[0] : null;
  }

  /** 上游 @Upsert：复合主键冲突即覆盖 */
  async upsert(assignment: ChapterRoleAssignment): Promise<void> {
    await this.store.executeSql(
      'INSERT OR REPLACE INTO chapter_role_assignments(' + COLUMNS + ') VALUES(?,?,?,?,?,?,?,?,?)',
      [assignment.bookUrl, assignment.chapterIndex, assignment.quoteOrdinal, assignment.characterId,
        assignment.characterName, assignment.voicePoolLabel, assignment.voiceEffect,
        assignment.createdAt, assignment.updatedAt]);
  }

  /** 上游：角色改名/换池后同步该书所有引用行的冗余字段 */
  async updateForCharacter(bookUrl: string, characterId: string, name: string, poolLabel: string,
    now: number): Promise<void> {
    await this.store.executeSql(
      'UPDATE chapter_role_assignments SET characterName = ?, voicePoolLabel = ?, updatedAt = ?'
      + ' WHERE bookUrl = ? AND characterId = ?', [name, poolLabel, now, bookUrl, characterId]);
  }

  /** 上游：重新分配前清空本章既有分配 */
  async deleteChapter(bookUrl: string, chapterIndex: number): Promise<void> {
    await this.store.executeSql(
      'DELETE FROM chapter_role_assignments WHERE bookUrl = ? AND chapterIndex = ?', [bookUrl, chapterIndex]);
  }

  /** 上游：删单句分配 */
  async deleteOne(bookUrl: string, chapterIndex: number, ordinal: number): Promise<void> {
    await this.store.executeSql(
      'DELETE FROM chapter_role_assignments WHERE bookUrl = ? AND chapterIndex = ? AND quoteOrdinal = ?',
      [bookUrl, chapterIndex, ordinal]);
  }

  /** 上游：按角色删该书全部分配 */
  async deleteForCharacter(bookUrl: string, characterId: string): Promise<void> {
    await this.store.executeSql(
      'DELETE FROM chapter_role_assignments WHERE bookUrl = ? AND characterId = ?', [bookUrl, characterId]);
  }

  /** 上游：分配表 tab 的「每个角色被分配句子数」（全表，不按书过滤） */
  async countByCharacter(): Promise<CharacterAssignmentCount[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(
      'SELECT characterId AS characterId, COUNT(*) AS count FROM chapter_role_assignments GROUP BY characterId');
    const list: CharacterAssignmentCount[] = [];
    try {
      while (rs.goToNextRow()) {
        const row: CharacterAssignmentCount = new CharacterAssignmentCount();
        row.characterId = rs.getString(rs.getColumnIndex('characterId'));
        row.count = rs.getLong(rs.getColumnIndex('count'));
        list.push(row);
      }
    } finally {
      rs.close();
    }
    return list;
  }

  /** 上游：本书真正被分配过台词的角色（id 与当时写下的名字各算一份） */
  async getCastRefsForBook(bookUrl: string): Promise<CastRef[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(
      'SELECT DISTINCT characterId AS characterId, characterName AS characterName'
      + ' FROM chapter_role_assignments WHERE bookUrl = ?', [bookUrl]);
    const list: CastRef[] = [];
    try {
      while (rs.goToNextRow()) {
        const row: CastRef = new CastRef();
        row.characterId = rs.getString(rs.getColumnIndex('characterId'));
        row.characterName = rs.getString(rs.getColumnIndex('characterName'));
        list.push(row);
      }
    } finally {
      rs.close();
    }
    return list;
  }

  private async queryChapters(bookUrl: string): Promise<number[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(
      'SELECT DISTINCT chapterIndex FROM chapter_role_assignments WHERE bookUrl = ?', [bookUrl]);
    const chapters: number[] = [];
    try {
      while (rs.goToNextRow()) {
        chapters.push(rs.getLong(rs.getColumnIndex('chapterIndex')));
      }
    } finally {
      rs.close();
    }
    return chapters;
  }

  private async queryList(sql: string, args: Array<relationalStore.ValueType>): Promise<ChapterRoleAssignment[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(sql, args);
    const list: ChapterRoleAssignment[] = [];
    try {
      while (rs.goToNextRow()) {
        const row: ChapterRoleAssignment = new ChapterRoleAssignment();
        row.bookUrl = rs.getString(rs.getColumnIndex('bookUrl'));
        row.chapterIndex = rs.getLong(rs.getColumnIndex('chapterIndex'));
        row.quoteOrdinal = rs.getLong(rs.getColumnIndex('quoteOrdinal'));
        row.characterId = rs.getString(rs.getColumnIndex('characterId'));
        row.characterName = rs.getString(rs.getColumnIndex('characterName'));
        row.voicePoolLabel = rs.getString(rs.getColumnIndex('voicePoolLabel'));
        row.voiceEffect = rs.getString(rs.getColumnIndex('voiceEffect'));
        row.createdAt = rs.getLong(rs.getColumnIndex('createdAt'));
        row.updatedAt = rs.getLong(rs.getColumnIndex('updatedAt'));
        list.push(row);
      }
    } finally {
      rs.close();
    }
    return list;
  }
}