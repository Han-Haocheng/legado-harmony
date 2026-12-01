import { ChapterRoleAssignment } from '../entities/ChapterRoleAssignment';

/**
 * ChapterRoleAssignmentDao 存储契约 —— 上游 data/dao/ChapterRoleAssignmentDao.kt（159 行，13 个成员）逐项复刻。
 *
 * 形态差异（沿用本端数据层约定，语义不动）：
 *  - suspend -> async；Flow<List<Int>> -> Promise<number[]>;
 *  - 上游多行 @Query（""" ... """）在本端注释里还原成单行语义，空格与换行不影响 SQL；
 *  - @Upsert -> Promise<void>；
 *  - 该文件的三个 test 投影 data class（CharacterAssignmentCount / CastRef / CastLastSeen）
 *    上游与 DAO 同文件，本端也放同文件（沿用 data/entities/BranchCount 的既有做法：
 *    投影类跟着使用它的文件走）。
 */
export interface ChapterRoleAssignmentDao {
  /** 上游 @Query("SELECT * FROM chapter_role_assignments WHERE bookUrl = :bookUrl AND chapterIndex = :chapterIndex ORDER BY quoteOrdinal") */
  getForChapter(bookUrl: string, chapterIndex: number): Promise<ChapterRoleAssignment[]>;

  /** 上游 @Query("SELECT * FROM chapter_role_assignments WHERE bookUrl = :bookUrl ORDER BY chapterIndex, quoteOrdinal") */
  getForBook(bookUrl: string): Promise<ChapterRoleAssignment[]>;

  /** 上游 @Query("SELECT DISTINCT chapterIndex FROM chapter_role_assignments WHERE bookUrl = :bookUrl")；目录页多角色图标用 */
  getAssignedChapters(bookUrl: string): Promise<number[]>;

  /**
   * 上游 @Query("SELECT characterId AS characterId, characterName AS characterName,
   * max(chapterIndex) AS lastChapterIndex FROM chapter_role_assignments
   * WHERE bookUrl = :bookUrl AND chapterIndex < :chapterIndex
   * GROUP BY characterId, characterName")
   *
   * 每个角色在该章之前最后一次说话的章号（AI 分配靠它认出「久未出场 + 性别吻合」的旧人物）。
   */
  getLastSeenBefore(bookUrl: string, chapterIndex: number): Promise<CastLastSeen[]>;

  /** 上游 @Query("SELECT DISTINCT chapterIndex FROM chapter_role_assignments WHERE bookUrl = :bookUrl")；Flow 版本 */
  flowAssignedChapters(bookUrl: string): Promise<number[]>;

  /** 上游 @Query("SELECT * FROM chapter_role_assignments WHERE bookUrl = :bookUrl AND chapterIndex = :chapterIndex AND quoteOrdinal = :ordinal") */
  getOne(bookUrl: string, chapterIndex: number, ordinal: number): Promise<ChapterRoleAssignment | null>;

  /** 上游 @Upsert suspend fun upsert(assignment: ChapterRoleAssignment) */
  upsert(assignment: ChapterRoleAssignment): Promise<void>;

  /**
   * 上游 @Query("UPDATE chapter_role_assignments SET characterName = :name, voicePoolLabel = :poolLabel,
   * updatedAt = :now WHERE bookUrl = :bookUrl AND characterId = :characterId")
   * 角色改名/换池后同步所有引用它的分配行冗余字段（胶囊与标记全局更新）。
   */
  updateForCharacter(bookUrl: string, characterId: string, name: string, poolLabel: string,
    now: number): Promise<void>;

  /** 上游 @Query("DELETE FROM chapter_role_assignments WHERE bookUrl = :bookUrl AND chapterIndex = :chapterIndex") */
  deleteChapter(bookUrl: string, chapterIndex: number): Promise<void>;

  /** 上游 @Query("DELETE FROM chapter_role_assignments WHERE bookUrl = :bookUrl AND chapterIndex = :chapterIndex AND quoteOrdinal = :ordinal") */
  deleteOne(bookUrl: string, chapterIndex: number, ordinal: number): Promise<void>;

  /** 上游 @Query("DELETE FROM chapter_role_assignments WHERE bookUrl = :bookUrl AND characterId = :characterId") */
  deleteForCharacter(bookUrl: string, characterId: string): Promise<void>;

  /** 上游 @Query("SELECT characterId AS characterId, COUNT(*) AS count FROM chapter_role_assignments GROUP BY characterId") */
  countByCharacter(): Promise<CharacterAssignmentCount[]>;

  /**
   * 上游 @Query("SELECT DISTINCT characterId AS characterId, characterName AS characterName
   * FROM chapter_role_assignments WHERE bookUrl = :bookUrl")
   *
   * characterId 列存两套 id（配音角色行 id 或官方档案 id），只按 id 认会把说过话的人判成
   * 「从没被分配过」；名字列是把档案与角色行认成同一个人的兜底。
   */
  getCastRefsForBook(bookUrl: string): Promise<CastRef[]>;
}

/** countByCharacter 投影行（上游同文件 data class CharacterAssignmentCount）。 */
export class CharacterAssignmentCount {
  characterId: string = '';
  count: number = 0;
}

/** getCastRefsForBook 投影行（上游同文件 data class CastRef）。 */
export class CastRef {
  characterId: string = '';
  characterName: string = '';
}

/** getLastSeenBefore 投影行（上游同文件 data class CastLastSeen）。 */
export class CastLastSeen {
  characterId: string = '';
  characterName: string = '';
  lastChapterIndex: number = 0;
}
