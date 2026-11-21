import { ReadAloudAudioDownload } from '../entities/ReadAloudAudioDownload';

/**
 * ReadAloudAudioDownloadDao 存储契约 —— 上游 data/dao/ReadAloudAudioDownloadDao.kt（6 个方法）逐方法复刻。
 * 上游是 Room 的同步 / Flow 形态，本端统一 Promise；方法注释保留上游 @Query 原文。
 */
export interface ReadAloudAudioDownloadDao {
  /** 上游 Query： SELECT * FROM read_aloud_audio_downloads WHERE bookUrl = :bookUrl ORDER BY chapterIndex ；返回 List<ReadAloudAudioDownload> */
  getForBook(bookUrl: string): Promise<ReadAloudAudioDownload[]>;
  /** 上游 Query： SELECT chapterIndex FROM read_aloud_audio_downloads WHERE bookUrl = :bookUrl ；返回 List<Int> */
  getDownloadedChapters(bookUrl: string): Promise<number[]>;
  /** 上游 Query： SELECT chapterIndex FROM read_aloud_audio_downloads WHERE bookUrl = :bookUrl ；返回 Flow<List<Int>> */
  flowDownloadedChapters(bookUrl: string): Promise<number[]>;
  /** 上游 Query： SELECT * FROM read_aloud_audio_downloads WHERE bookUrl = :bookUrl AND chapterIndex = :chapterIndex ；返回 ReadAloudAudioDownload? */
  getOne(bookUrl: string, chapterIndex: number): Promise<ReadAloudAudioDownload | null>;
  /** 上游 Query：DELETE FROM read_aloud_audio_downloads WHERE bookUrl = :bookUrl AND chapterIndex = :chapterIndex；返回 Unit */
  delete(bookUrl: string, chapterIndex: number): Promise<void>;
  /** 上游 Query：DELETE FROM read_aloud_audio_downloads WHERE bookUrl = :bookUrl；返回 Unit */
  deleteForBook(bookUrl: string): Promise<void>;
  /** 上游 @Upsert（Room 的 insert-or-update），本端用 INSERT OR REPLACE 等价实现 */
  upsert(item: ReadAloudAudioDownload): Promise<void>;
  /** 上游 vararg 的批量等价 */
  upsertAll(items: ReadAloudAudioDownload[]): Promise<void>;
}
