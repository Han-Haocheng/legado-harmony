import { relationalStore } from '@kit.ArkData';
import { AppDatabase } from './AppDatabase';
import { ChapterSpeechAnalysisEntity } from './entities/ChapterSpeechAnalysisEntity';
import { ChapterSpeechSegmentEntity } from './entities/ChapterSpeechSegmentEntity';
import { ChapterSpeechDao } from './dao/ChapterSpeechDao';

const ANALYSIS_COLUMNS: string = 'id, bookUrl, chapterIndex, contentHash, resolverVersion, '
  + 'characterRevision, status, error, createdAt, updatedAt';
/** start / end 是 SQL 关键字，查询与插入都按列名引用（与上游 order by paragraphIndex, start, end 同序） */
const SEGMENT_COLUMNS: string = 'id, analysisId, bookUrl, chapterIndex, paragraphIndex, "start", "end", '
  + 'chapterPosition, text, roleType, characterId, characterName, emotion, confidence, source, '
  + 'userLocked, createdAt, updatedAt';

/**
 * chapter_speech_analysis / chapter_speech_segments 两表的 RDB 实现 —— 上游 data/dao/ChapterSpeechDao.kt
 * （70 行，10 个成员）逐项对位。
 *
 * 事务：上游三个 @Transaction 默认实现（replaceSegments / saveAnalysis / deleteChapter）在多行写入之间不能被
 * 观察到半成品，本端用 AppDatabase.withTransaction 包住（嵌套时复用外层事务，不会自开自合并）。
 */
export class ChapterSpeechDaoImpl implements ChapterSpeechDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  /** 上游：where bookUrl/chapterIndex/contentHash/resolverVersion 全等，limit 1 */
  async getAnalysis(bookUrl: string, chapterIndex: number, contentHash: string,
    resolverVersion: string): Promise<ChapterSpeechAnalysisEntity | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql(
      'SELECT ' + ANALYSIS_COLUMNS + ' FROM chapter_speech_analysis WHERE bookUrl = ? AND chapterIndex = ?'
      + ' AND contentHash = ? AND resolverVersion = ? LIMIT 1',
      [bookUrl, chapterIndex, contentHash, resolverVersion]);
    try {
      if (!rs.goToFirstRow()) {
        return null;
      }
      return ChapterSpeechDaoImpl.readAnalysis(rs);
    } finally {
      rs.close();
    }
  }

  /** 上游 @Insert(onConflict = REPLACE) */
  async upsertAnalysis(analysis: ChapterSpeechAnalysisEntity): Promise<void> {
    await this.store.executeSql(
      'INSERT OR REPLACE INTO chapter_speech_analysis(' + ANALYSIS_COLUMNS + ') VALUES(?,?,?,?,?,?,?,?,?,?)',
      [analysis.id, analysis.bookUrl, analysis.chapterIndex, analysis.contentHash, analysis.resolverVersion,
        analysis.characterRevision, analysis.status, analysis.error, analysis.createdAt, analysis.updatedAt]);
  }

  /** 上游：order by paragraphIndex, start, end */
  async getSegments(analysisId: string): Promise<ChapterSpeechSegmentEntity[]> {
    return this.querySegments('SELECT ' + SEGMENT_COLUMNS
      + ' FROM chapter_speech_segments WHERE analysisId = ? ORDER BY paragraphIndex, "start", "end"',
      [analysisId]);
  }

  /** 上游 @Insert(onConflict = REPLACE) */
  async upsertSegments(segments: ChapterSpeechSegmentEntity[]): Promise<void> {
    for (let i: number = 0; i < segments.length; i++) {
      const g: ChapterSpeechSegmentEntity = segments[i];
      await this.store.executeSql(
        'INSERT OR REPLACE INTO chapter_speech_segments(' + SEGMENT_COLUMNS
        + ') VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)',
        [g.id, g.analysisId, g.bookUrl, g.chapterIndex, g.paragraphIndex, g.start, g.end,
          g.chapterPosition, g.text, g.roleType, g.characterId, g.characterName, g.emotion,
          g.confidence, g.source, g.userLocked ? 1 : 0, g.createdAt, g.updatedAt]);
    }
  }

  /** 上游 delete from chapter_speech_segments where analysisId = :analysisId */
  async deleteSegments(analysisId: string): Promise<void> {
    await this.store.executeSql('DELETE FROM chapter_speech_segments WHERE analysisId = ?', [analysisId]);
  }

  /** 上游 @Transaction replaceSegments：deleteSegments；segments 非空才 upsertSegments */
  async replaceSegments(analysisId: string, segments: ChapterSpeechSegmentEntity[]): Promise<void> {
    await AppDatabase.withTransaction(async (): Promise<void> => {
      await this.deleteSegments(analysisId);
      if (segments.length > 0) {
        await this.upsertSegments(segments);
      }
    });
  }

  /** 上游 @Transaction saveAnalysis：upsertAnalysis + replaceSegments(analysis.id, segments) */
  async saveAnalysis(analysis: ChapterSpeechAnalysisEntity,
    segments: ChapterSpeechSegmentEntity[]): Promise<void> {
    await AppDatabase.withTransaction(async (): Promise<void> => {
      await this.upsertAnalysis(analysis);
      await this.replaceSegments(analysis.id, segments);
    });
  }

  /** 上游 delete from chapter_speech_segments where bookUrl/chapterIndex */
  async deleteChapterSegments(bookUrl: string, chapterIndex: number): Promise<void> {
    await this.store.executeSql(
      'DELETE FROM chapter_speech_segments WHERE bookUrl = ? AND chapterIndex = ?', [bookUrl, chapterIndex]);
  }

  /** 上游 delete from chapter_speech_analysis where bookUrl/chapterIndex */
  async deleteChapterAnalyses(bookUrl: string, chapterIndex: number): Promise<void> {
    await this.store.executeSql(
      'DELETE FROM chapter_speech_analysis WHERE bookUrl = ? AND chapterIndex = ?', [bookUrl, chapterIndex]);
  }

  /** 上游 @Transaction deleteChapter：先删段再删分析 */
  async deleteChapter(bookUrl: string, chapterIndex: number): Promise<void> {
    await AppDatabase.withTransaction(async (): Promise<void> => {
      await this.deleteChapterSegments(bookUrl, chapterIndex);
      await this.deleteChapterAnalyses(bookUrl, chapterIndex);
    });
  }

  private async querySegments(sql: string, args: Array<relationalStore.ValueType>): Promise<ChapterSpeechSegmentEntity[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(sql, args);
    const list: ChapterSpeechSegmentEntity[] = [];
    try {
      while (rs.goToNextRow()) {
        list.push(ChapterSpeechDaoImpl.readSegment(rs));
      }
    } finally {
      rs.close();
    }
    return list;
  }

  private static readAnalysis(rs: relationalStore.ResultSet): ChapterSpeechAnalysisEntity {
    const a: ChapterSpeechAnalysisEntity = new ChapterSpeechAnalysisEntity();
    a.id = rs.getString(rs.getColumnIndex('id'));
    a.bookUrl = rs.getString(rs.getColumnIndex('bookUrl'));
    a.chapterIndex = rs.getLong(rs.getColumnIndex('chapterIndex'));
    a.contentHash = rs.getString(rs.getColumnIndex('contentHash'));
    a.resolverVersion = rs.getString(rs.getColumnIndex('resolverVersion'));
    a.characterRevision = rs.getString(rs.getColumnIndex('characterRevision'));
    a.status = rs.getString(rs.getColumnIndex('status'));
    a.error = rs.getString(rs.getColumnIndex('error'));
    a.createdAt = rs.getLong(rs.getColumnIndex('createdAt'));
    a.updatedAt = rs.getLong(rs.getColumnIndex('updatedAt'));
    return a;
  }

  private static readSegment(rs: relationalStore.ResultSet): ChapterSpeechSegmentEntity {
    const g: ChapterSpeechSegmentEntity = new ChapterSpeechSegmentEntity();
    g.id = rs.getString(rs.getColumnIndex('id'));
    g.analysisId = rs.getString(rs.getColumnIndex('analysisId'));
    g.bookUrl = rs.getString(rs.getColumnIndex('bookUrl'));
    g.chapterIndex = rs.getLong(rs.getColumnIndex('chapterIndex'));
    g.paragraphIndex = rs.getLong(rs.getColumnIndex('paragraphIndex'));
    g.start = rs.getLong(rs.getColumnIndex('start'));
    g.end = rs.getLong(rs.getColumnIndex('end'));
    g.chapterPosition = rs.getDouble(rs.getColumnIndex('chapterPosition'));
    g.text = rs.getString(rs.getColumnIndex('text'));
    g.roleType = rs.getString(rs.getColumnIndex('roleType'));
    const cid: number = rs.getColumnIndex('characterId');
    g.characterId = rs.isColumnNull(cid) ? null : rs.getString(cid);
    g.characterName = rs.getString(rs.getColumnIndex('characterName'));
    g.emotion = rs.getString(rs.getColumnIndex('emotion'));
    g.confidence = rs.getDouble(rs.getColumnIndex('confidence'));
    g.source = rs.getString(rs.getColumnIndex('source'));
    g.userLocked = rs.getLong(rs.getColumnIndex('userLocked')) === 1;
    g.createdAt = rs.getLong(rs.getColumnIndex('createdAt'));
    g.updatedAt = rs.getLong(rs.getColumnIndex('updatedAt'));
    return g;
  }
}