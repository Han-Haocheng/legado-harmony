import {
  MangaBookPresentation, MangaChapterContent, MangaProgressState, OpenedMangaBook
} from '../model/manga/MangaReaderSessionModels';

/**
 * MangaReaderDataGateway —— 上游 domain/gateway/MangaReaderDataGateway.kt（41 行，10 个方法）逐项复刻。
 *
 * 形态差异：fun observeBookPresentation(...): Flow<X> -> Promise<X> 快照；suspend -> async；
 * Set<Int> -> Set<number>；上游两个带默认体（= Unit）的 suspend 方法在接口里只保留签名，
 * 语义「默认实现什么都不做」写在注释里（ArkTS 接口不能写默认实现）。
 * 上游注释（语义要保留）：retainChapterResources 会释放活动阅读窗口之外的章节级资源。
 */
export interface MangaReaderDataGateway {
  /** 上游 fun observeBookPresentation(bookUrl: String): Flow<MangaBookPresentation> */
  observeBookPresentation(bookUrl: string): Promise<MangaBookPresentation>;

  /** 上游 suspend fun openBook(bookUrl: String?, inBookshelf: Boolean, chapterChanged: Boolean): OpenedMangaBook */
  openBook(bookUrl: string | null, inBookshelf: boolean, chapterChanged: boolean): Promise<OpenedMangaBook>;

  /** 上游 suspend fun loadChapter(bookUrl: String, chapterIndex: Int): MangaChapterContent */
  loadChapter(bookUrl: string, chapterIndex: number): Promise<MangaChapterContent>;

  /** 上游 suspend fun prefetchChapter(bookUrl: String, chapterIndex: Int) */
  prefetchChapter(bookUrl: string, chapterIndex: number): Promise<void>;

  /** 上游 suspend fun retainChapterResources(bookUrl, chapterIndexes) = Unit：默认实现什么都不做 */
  retainChapterResources(bookUrl: string, chapterIndexes: Set<number>): Promise<void>;

  /** 上游 suspend fun releaseAllChapterResources() = Unit：默认实现什么都不做 */
  releaseAllChapterResources(): Promise<void>;

  /** 上游 suspend fun persistProgress(bookUrl, chapterIndex, pageIndex) */
  persistProgress(bookUrl: string, chapterIndex: number, pageIndex: number): Promise<void>;

  /** 上游 suspend fun applyProgress(bookUrl: String, progress: MangaProgressState) */
  applyProgress(bookUrl: string, progress: MangaProgressState): Promise<void>;

  /** 上游 suspend fun resume(bookUrl: String) */
  resume(bookUrl: string): Promise<void>;

  /** 上游 suspend fun pause(bookUrl: String, inBookshelf: Boolean) */
  pause(bookUrl: string, inBookshelf: boolean): Promise<void>;

  /** 上游 suspend fun syncProgress(bookUrl: String): MangaProgressState? */
  syncProgress(bookUrl: string): Promise<MangaProgressState | null>;
}
