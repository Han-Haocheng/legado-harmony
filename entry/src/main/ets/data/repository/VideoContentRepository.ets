import { Book } from '../entities/Book';
import { BookChapter } from '../entities/BookChapter';
import { BookSource } from '../entities/BookSource';

/**
 * 上游 data/repository/VideoContentRepository.kt（115 行）—— 视频书源的规则/网络/缓存操作。
 *
 * 上游的 data class VideoMedia（mediaItem / playUrl / danmaku）依赖 androidx.media3 的 MediaItem，
 * 本端没有该类型；open class 的 5 个方法全部压在三个未移植模块上：
 *   - model/webBook/WebBook          （getBookInfoAwait / getChapterListAwait / getContentAwait）
 *   - model/analyzeRule/AnalyzeUrl   已存在（entry/src/main/ets/model/analyzeRule/AnalyzeUrl.ets），
 *     但 getMediaItem() 是 ExoPlayer 的 MediaItem 构造，缺 MediaItem 类型
 *   - help/book/getDanmaku（章节弹幕变量）、utils/FileUtils（临时目录与 .mpd 落盘）、utils/MD5Utils
 *
 * 处理方式（不造替身）：保留与上游一致的公开方法签名，方法体显式抛「未移植」；
 * 不返回 null 冒充「没有可播放媒体」，也不返回空串冒充「解析成功」。
 *
 * TODO(缺 VideoMedia 类型)：上游
 *   data class VideoMedia(val mediaItem: MediaItem, val playUrl: String, val danmaku: String? = null)
 *   MediaItem 属于播放器层（本端播放器尚未接入），类型本身无法声明，故本文件不导出 VideoMedia；
 *   loadMedia 的返回类型先留注释占位，接入播放器时连同 getMediaItem 一起补。
 *
 * TODO(resolveMediaUrl 的纯逻辑)：上游对正文做三种处理：
 *   空串 → null；不以 "<" 开头 → 原样当地址；否则视为 DASH/MPD 清单文本 → MD5(text).mpd 落临时目录 → file:// 地址。
 *   这段不依赖 WebBook，但后两个分支依赖 FileUtils 的缓存目录/建目录/建文件，本端缺 utils/FileUtils，故未落地。
 */
export class VideoContentRepository {
  /** 上游 open suspend fun loadBookInfo(source, book)（WebBook.getBookInfoAwait） */
  async loadBookInfo(_source: BookSource, _book: Book): Promise<void> {
    throw new Error('VideoContentRepository.loadBookInfo: model/webBook/WebBook 尚未移植');
  }

  /** 上游 open suspend fun loadChapters(source, book): List<BookChapter>（WebBook.getChapterListAwait(...).getOrThrow()） */
  async loadChapters(_source: BookSource, _book: Book): Promise<BookChapter[]> {
    throw new Error('VideoContentRepository.loadChapters: model/webBook/WebBook 尚未移植');
  }

  /*
   * TODO(缺 WebBook + MediaItem)：上游 open suspend fun loadMedia(source, book, chapter): VideoMedia?
   *   取正文 → resolveMediaUrl → AnalyzeUrl(mediaUrl, source, ruleData = book, chapter, coroutineContext)
   *   → VideoMedia(mediaItem = analyzeUrl.getMediaItem(), playUrl = analyzeUrl.url, danmaku = chapter.getDanmaku())
   *   返回类型 VideoMedia 无法声明（见类注释），方法整体留空。
   */

  /*
   * TODO(缺 WebBook)：上游 suspend fun resolvePlayUrl(source, book, chapter): String?
   *   取正文 → resolveMediaUrl → AnalyzeUrl(...).url。除正文抓取外都已在 product 就绪（AnalyzeUrl.url），
   *   等 WebBook 接入后本方法可 1:1 落地。
   */

  /** 上游 suspend fun clearTempFiles()：清 DASH/MPD 临时目录（video_temp），本端缺 FileUtils 缓存目录能力 */
  async clearTempFiles(): Promise<void> {
    throw new Error('VideoContentRepository.clearTempFiles: utils/FileUtils 尚未移植');
  }

  /*
   * 上游 companion object 两个常量，接入时一起补：
   *   private const val VIDEO_TEMP_PATH = "video_temp"
   *   private const val MPD_SUFFIX = ".mpd"
   */
}
