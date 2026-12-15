import { Book } from '../entities/Book';
import { BookChapter } from '../entities/BookChapter';
import { BookSource } from '../entities/BookSource';
import { WebBook } from '../../model/webBook/WebBook';
import { FileUtils } from '../../utils/FileUtils';

/**
 * 上游 data/repository/VideoContentRepository.kt（115 行）—— 视频书源的规则/网络/缓存操作。
 *
 * 上游的 data class VideoMedia（mediaItem / playUrl / danmaku）依赖 androidx.media3 的 MediaItem，
 * 本端没有该类型；open class 的五个方法里，依赖现状：
 *   - model/webBook/WebBook         **已落地**：getBookInfoAwait(:284) / getChapterListAwait(:343) /
 *                                   getContentAwait(:389)——loadBookInfo 与 loadChapters 由此接上（本轮）。
 *   - utils/FileUtils               **已落子集**：createFolderIfNotExist(:85) / getPath(:126) / delete(:170)——
 *                                   clearTempFiles 由此接上（本轮）。
 *   - model/analyzeRule/AnalyzeUrl  已存在（entry/src/main/ets/model/analyzeRule/AnalyzeUrl.ets），
 *                                   但 getMediaItem() 是 ExoPlayer 的 MediaItem 构造，缺 MediaItem 类型。
 *   - 已存在的邻件：utils/MD5Utils.ets（md5Encode:149）、utils/FileUtils.writeTextAtomic:41、AnalyzeUrl.create:366。
 *   - 仍缺：help/book/getDanmaku（章节弹幕变量）、androidx.media3 MediaItem（播放器层）、
 *     utils/FileUtils.getCachePath（:155 显式抛错，上游 appCtx.externalCache 在本端没有全局对应物）。
 *
 * 接入状态（如实记，别当成「视频功能已修复」）：
 *   2026-12-15 已接线（issue #351）：di/AppModule.ets 注册 videoContentRepository（上游 appModule.kt:377
 *   singleOf(::VideoContentRepository) 的对应物），调用点在 ui/book/video/VideoPlayerScreen.ets——库中目录为空时
 *   按上游 model/VideoPlay.kt:208-219 走 loadBookInfo / loadChapters 并落库，屏销毁时走 clearTempFiles
 *   （上游 VideoPlay.kt:569）。仍然只覆盖「取目录」一半：loadMedia / resolvePlayUrl 未实现（缺 VideoMedia /
 *   播放器层 MediaItem），取链与弹幕仍不可用，别按「视频功能已修复」读。
 *
 * 三个已接方法（上游逐行对照）：
 *   loadBookInfo   -> WebBook.getBookInfoAwait(source, book)（book 原地改写；上游 withContext(Dispatchers.IO) 只是
 *                     切线程，ArkTS 的 async 本身在调用点挂起，不造线程替身）
 *   loadChapters   -> WebBook.getChapterListAwait(source, book)（上游 .getOrThrow()；本端该方法签名即「失败即抛」）
 *   clearTempFiles -> FileUtils.delete(videoTempDir)（videoTempDir 的建目录副作用也照抄：getter 里 createFolder）
 *
 * TODO(缓存目录来源)：上游
 *   private val videoTempDir get() = FileUtils.createFolderIfNotExist(File(FileUtils.getCachePath(), VIDEO_TEMP_PATH))
 *   本端 FileUtils.getCachePath() 是显式抛错的 C 类缺口（见 utils/FileUtils.ets 类注释 TODO），因此目录改为
 *   **构造时注入**，与 data/repository/TranslationCacheRepositoryImpl 的构造参数 cacheDirPath 同一做法
 *   （di/AppModule.ets 里 `new TranslationCacheRepositoryImpl(AppModule.context.cacheDir + '/translation')` 同一口径，
 *   本类在同一装配处 `new VideoContentRepository(AppModule.context.cacheDir)`，video_temp 仍由本类拼）。
 *   未注入时 clearTempFiles 显式抛错：不返回空串冒充成功，也不自己编一个上游没有的默认目录。
 *
 * TODO(缺 VideoMedia 类型)：上游
 *   data class VideoMedia(val mediaItem: MediaItem, val playUrl: String, val danmaku: String? = null)
 *   MediaItem 属于播放器层（本端播放器尚未接入），类型本身无法声明，故本文件不导出 VideoMedia。
 *
 * TODO(loadMedia / resolvePlayUrl)：两者都要 WebBook.getContentAwait(:389) + resolveMediaUrl + AnalyzeUrl。
 *   resolveMediaUrl 的三个分支：空串 -> null；不以 "<" 开头 -> 原样当地址；否则视为 DASH/MPD 清单文本 ->
 *   MD5(text).mpd 落 videoTempDir -> file:// 地址。
 *   依赖现状（复核过，别照旧说法写「缺 MD5Utils」）：getContentAwait 已落地、md5Encode(:149) 已有、
 *   createFileIfNotExist(:95) + 公开的 writeTextAtomic(:41) 可等价替掉上游的 createFileIfNotExist + File.writeText、
 *   AnalyzeUrl.create(:366) 已存在。**所以 resolvePlayUrl 的依赖基本齐了**；本轮没做，只因不在本次
 *   「过期断言」清单里（A/B/C 三处），要做得单开一张卡并核 AnalyzeUrl.create 的入参与 .url 取值点。
 *   loadMedia 另外还缺 VideoMedia 类型（getMediaItem 依赖 MediaItem），继续留占位。
 */
export class VideoContentRepository {
  /** 缓存根目录（上游 FileUtils.getCachePath() 的值）。接调用点时传 context.cacheDir 之类的绝对路径。 */
  private readonly cachePath: string;
  /** 上游 companion object 常量之一；MPD_SUFFIX 等 resolveMediaUrl 落地时一起补。 */
  private static readonly VIDEO_TEMP_PATH: string = 'video_temp';

  constructor(cachePath: string = '') {
    this.cachePath = cachePath;
  }

  /** 上游 open suspend fun loadBookInfo(source, book)（WebBook.getBookInfoAwait） */
  async loadBookInfo(source: BookSource, book: Book): Promise<void> {
    await WebBook.getBookInfoAwait(source, book);
  }

  /** 上游 open suspend fun loadChapters(source, book): List<BookChapter>（WebBook.getChapterListAwait(...).getOrThrow()） */
  async loadChapters(source: BookSource, book: Book): Promise<BookChapter[]> {
    return await WebBook.getChapterListAwait(source, book);
  }

  /*
   * TODO(缺 VideoMedia 类型)：上游 open suspend fun loadMedia(source, book, chapter): VideoMedia?
   *   取正文 -> resolveMediaUrl -> AnalyzeUrl(mediaUrl, source, ruleData = book, chapter, coroutineContext)
   *   -> VideoMedia(mediaItem = analyzeUrl.getMediaItem(), playUrl = analyzeUrl.url, danmaku = chapter.getDanmaku())
   *   返回类型 VideoMedia 无法声明（见类注释），方法整体留空。
   */

  /*
   * TODO(本轮未做，依赖已基本齐)：上游 suspend fun resolvePlayUrl(source, book, chapter): String?
   *   取正文 -> resolveMediaUrl -> AnalyzeUrl(...).url。AnalyzeUrl.url 已就绪，getContentAwait / md5Encode /
   *   createFileIfNotExist + writeTextAtomic 也都在；缺的只是 resolveMediaUrl 这一段的落地动作本身
   *   （见类注释 TODO(loadMedia / resolvePlayUrl)）。不在本次「过期断言」范围内，故未实现。
   */

  /**
   * 上游 suspend fun clearTempFiles()：清 DASH/MPD 临时目录（video_temp）。
   * 目录由 videoTempDir() 按上游 getter 语义先建（createFolderIfNotExist），再交 FileUtils.delete 默认口径
   * （deleteRootDir = false，与上游 `FileUtils.delete(videoTempDir)` 逐字一致：清空内容、保留目录本身）。
   */
  async clearTempFiles(): Promise<void> {
    FileUtils.delete(this.videoTempDir());
  }

  /** 上游 private val videoTempDir: File get() = createFolderIfNotExist(File(getCachePath(), VIDEO_TEMP_PATH)) */
  private videoTempDir(): string {
    if (this.cachePath.length === 0) {
      throw new Error('VideoContentRepository.clearTempFiles: 缓存目录未注入（本端 FileUtils.getCachePath '
        + '无 ApplicationContext 对应物），请在构造时传 cachePath');
    }
    return FileUtils.createFolderIfNotExist(
      FileUtils.getPath(this.cachePath, [VideoContentRepository.VIDEO_TEMP_PATH]));
  }
}
