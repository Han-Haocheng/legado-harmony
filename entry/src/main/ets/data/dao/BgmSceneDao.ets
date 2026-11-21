import { BgmSceneMark } from '../entities/BgmSceneMark';

/**
 * BgmSceneDao 存储契约 —— 上游 data/dao/BgmSceneDao.kt（7 个方法）逐方法复刻。
 * 上游是 Room 的同步 / Flow 形态，本端统一 Promise；方法上方注释保留上游 @Query 原文。
 * @Transaction 组合方法在实现里用 beginTransaction 包住，接口形态不变。
 */
export interface BgmSceneDao {
  /** 上游 Query：SELECT * FROM bgm_scene_marks WHERE bookUrl = :bookUrl AND chapterIndex = :chapterIndex ORDER BY paragraphOrdinal；返回 List<BgmSceneMark> */
  getChapter(bookUrl: string, chapterIndex: number): Promise<BgmSceneMark[]>;
  /** 上游 Query：SELECT COUNT(*) FROM bgm_scene_marks WHERE bookUrl = :bookUrl；返回 Int */
  countForBook(bookUrl: string): Promise<number>;
  /** 上游 Insert；返回 Unit */
  put(mark: BgmSceneMark): Promise<void>;
  /** 上游 Query：DELETE FROM bgm_scene_marks WHERE bookUrl = :bookUrl AND chapterIndex = :chapterIndex AND paragraphOrdinal = :ordinal；返回 Unit */
  delete(bookUrl: string, chapterIndex: number, ordinal: number): Promise<void>;
  /** 上游 Query：DELETE FROM bgm_scene_marks WHERE bookUrl = :bookUrl AND chapterIndex = :chapterIndex；返回 Unit */
  deleteChapter(bookUrl: string, chapterIndex: number): Promise<void>;
  /** 上游 Query：DELETE FROM bgm_scene_marks WHERE bookUrl = :bookUrl；返回 Unit */
  deleteForBook(bookUrl: string): Promise<void>;
  /** 上游 Query：UPDATE bgm_scene_marks SET trackName = :newName, updatedAt = :now ；返回 Unit */
  renameTrackInPools(oldName: string, newName: string, poolNames: string[], now: number): Promise<void>;
}
