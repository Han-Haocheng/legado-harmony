// [case-generated] 由 prepare.mjs 从 pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd 的 help/book/BookHelp.kt 逐字抽取片段生成；
// 抽取行区间（1-based，含端点）：75-83, 88-88, 90-90, 229-274, 287-350, 352-380, 382-495, 532-542, 608-621, 624-712, 751-985
// 仅补包声明与裁剪后的 import（未抽取的方法/常量不在此文件；行内容不改一个字节）。
package io.legado.app.help.book

import android.graphics.BitmapFactory
import android.os.ParcelFileDescriptor
import android.system.Os
import androidx.collection.LruCache
import com.script.rhino.runScriptWithContext
import io.legado.app.constant.AppLog
import io.legado.app.constant.AppPattern
import io.legado.app.constant.EventBus
import io.legado.app.data.appDb
import io.legado.app.data.entities.Book
import io.legado.app.data.entities.BookChapter
import io.legado.app.data.entities.BookSource
import io.legado.app.domain.gateway.DownloadCacheSettingsGateway
import io.legado.app.domain.gateway.ReadSettingsGateway
import io.legado.app.help.glide.progress.ProgressManager
import io.legado.app.help.glide.progress.ProgressResponseBody
import io.legado.app.model.analyzeRule.AnalyzeUrl
import io.legado.app.model.localBook.LocalBook
import io.legado.app.model.localBook.TextFile
import io.legado.app.utils.FileUtils
import io.legado.app.utils.HtmlFormatter
import io.legado.app.utils.ImageUtils
import io.legado.app.utils.MD5Utils
import io.legado.app.utils.NetworkUtils
import io.legado.app.utils.StringUtils
import io.legado.app.utils.SvgUtils
import io.legado.app.utils.UrlUtil
import io.legado.app.utils.externalFiles
import io.legado.app.utils.getFile
import io.legado.app.utils.isContentScheme
import io.legado.app.utils.isWifiConnect
import io.legado.app.utils.onEachParallel
import io.legado.app.utils.postEvent
import kotlinx.coroutines.Dispatchers.IO
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.asFlow
import kotlinx.coroutines.flow.collect
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.flow.toList
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import org.koin.core.context.GlobalContext
import splitties.init.appCtx
import java.io.File
import java.io.IOException
import java.io.InputStream
import kotlin.math.max
import kotlin.math.min

object BookHelp {
    private val readGateway by lazy { GlobalContext.get().get<ReadSettingsGateway>() }
    private val cacheGateway by lazy { GlobalContext.get().get<DownloadCacheSettingsGateway>() }

    private const val CACHED_CONTENT_PREFIX_LENGTH = 1_024
    private val downloadDir: File = appCtx.externalFiles
    private const val cacheFolderName = "book_cache"
    private const val cacheImageFolderName = "images"
    private const val cacheEpubFolderName = "epub"
    private val imageFiles = BookImageFileStore(validate = ::checkImage)
    private val locatedChapterImages = LruCache<String, File>(256)
    val cachePath = FileUtils.getPath(downloadDir, cacheFolderName)
    fun saveContent(
        bookSource: BookSource,
        book: Book,
        bookChapter: BookChapter,
        content: String
    ) {
        try {
            saveText(book, bookChapter, content)
            //saveImages(bookSource, book, bookChapter, content)
            postEvent(EventBus.SAVE_CONTENT, Pair(book, bookChapter))
        } catch (e: Exception) {
            e.printStackTrace()
            AppLog.put("保存正文失败 ${book.name} ${bookChapter.title}", e)
        }
    }

    fun saveText(
        book: Book,
        bookChapter: BookChapter,
        content: String,
        saveToSource: Boolean = false,
        // Initial EPUB extraction only populates a cache; its semantic source is unchanged.
        notifyContentChange: Boolean = true,
    ) {
        if (content.isEmpty()) return
        if (book.isLocalTxt && saveToSource) {
            try {
                saveToLocalTxt(book, bookChapter, content)
                TextFile.clear()
            } catch (e: Exception) {
                AppLog.put("修改本地TXT失败: ${e.localizedMessage}", e)
            }
        }
        // 保存阅读缓存文本(.nb)
        getChapterContentFile(book, bookChapter).apply { parentFile?.mkdirs() }.writeText(content)
        if (notifyContentChange) ContentProcessor.invalidateSemanticContent(book.bookUrl, bookChapter.index)
        if (book.isOnLineTxt && readGateway.currentSettings.tocCountWords) {
            // 正文里携带的 <img src="data:base64">、内联 SVG 等富文本源码会把章节字数虚抬
            // 几倍（3 页正文显示 3000+ 字）。这里剔除标签/Base64 后按可读纯文本计数，
            // 取代原先的 StringUtils.wordCountFormat(content.length)。
            val readableLength = HtmlFormatter.countReadableTextLength(content)
            val wordCount = StringUtils.wordCountFormat(readableLength)
            bookChapter.wordCount = wordCount
            appDb.bookChapterDao.update(bookChapter)
        }
    }
    private fun saveToLocalTxt(book: Book, bookChapter: BookChapter, content: String) {
        val start = bookChapter.start ?: return
        val end = bookChapter.end ?: return
        val uri = book.getLocalUri()
        val charset = book.fileCharset()
        val oldTitle = bookChapter.title

        val pfd = if (uri.isContentScheme()) {
            appCtx.contentResolver.openFileDescriptor(uri, "rw")
        } else {
            ParcelFileDescriptor.open(File(uri.path!!), ParcelFileDescriptor.MODE_READ_WRITE)
        }

        pfd?.use {
            val fd = it.fileDescriptor
            try {
                val totalLength = Os.fstat(fd).st_size

                // 尝试保留章节末尾的换行符
                val oldLength = end - start
                val readLen = if (oldLength > 32) 32 else oldLength.toInt()
                var gap = ""
                if (readLen > 0) {
                    val lastBytes = ByteArray(readLen)
                    Os.pread(fd, lastBytes, 0, readLen, end - readLen)
                    val lastString = String(lastBytes, charset)
                    gap = lastString.takeLastWhile { c -> c == '\n' || c == '\r' }
                }

                val newContent = oldTitle + "\n" + content + gap
                val newBytes = newContent.toByteArray(charset)
                val diff = newBytes.size - oldLength

                if (diff != 0L) {
                    val remaining = totalLength - end
                    if (remaining > 0) {
                        val buffer = ByteArray(1024 * 1024)
                        var pos = totalLength
                        while (pos > end) {
                            val readSize =
                                if (pos - end > buffer.size) buffer.size else (pos - end).toInt()
                            Os.pread(fd, buffer, 0, readSize, pos - readSize)
                            Os.pwrite(fd, buffer, 0, readSize, pos - readSize + diff)
                            pos -= readSize
                        }
                    }
                    if (diff < 0) {
                        Os.ftruncate(fd, totalLength + diff)
                    }
                }

                Os.pwrite(fd, newBytes, 0, newBytes.size, start)

                // 更新数据库中的偏移量
                if (diff != 0L) {
                    appDb.bookChapterDao.updateOffsets(book.bookUrl, bookChapter.index, diff)
                }
                bookChapter.end = start + newBytes.size
                appDb.bookChapterDao.update(bookChapter)
            } catch (e: Exception) {
                throw e
            }
        }
    }
    fun flowImages(bookChapter: BookChapter, content: String): Flow<String> {
        return flow {
            for (m in AppPattern.imgPattern.findAll(content)) {
                val src = m.groupValues[1].takeIf { it.isNotEmpty() } ?: continue
                val mSrc = NetworkUtils.getAbsoluteURL(bookChapter.url, src)
                emit(mSrc)
            }
        }
    }

    fun countImagesInContent(bookChapter: BookChapter, content: String): Int {
        var count = 0
        for (m in AppPattern.imgPattern.findAll(content)) {
            if (m.groupValues[1].isNotEmpty()) count++
        }
        return count
    }

    /** 显式下载还需要当前章节的保留引用，不能仅凭在线文件命中跳过升级。 */
    fun hasExplicitImageContent(book: Book, chapter: BookChapter): Boolean {
        if (!hasContent(book, chapter)) return false
        var complete = true
        forEachImageSrc(book, chapter) { src ->
            val image = getImage(book, chapter, src)
            if (!imageFiles.hasDownloadChapter(image, "${chapter.index}.${MD5Utils.md5Encode16(chapter.url)}") ||
                !imageFiles.isValid(image)) complete = false
        }
        return complete
    }
    /** @return 失败的图片数量（0 表示全部成功或无需下载） */
    suspend fun saveImages(
        bookSource: BookSource,
        book: Book,
        bookChapter: BookChapter,
        content: String,
        concurrency: Int = cacheGateway.currentSettings.threadCount,
        onProgress: (suspend (completed: Int, total: Int) -> Unit)? = null,
        explicitDownload: Boolean = false,
    ): Int = coroutineScope {
        val imageUrls = flowImages(bookChapter, content).toList()
        val total = imageUrls.size
        onProgress?.invoke(0, total)
        if (total == 0) return@coroutineScope 0
        val progressMutex = Mutex()
        var completed = 0
        var failures = 0
        imageUrls.asFlow().onEachParallel(concurrency) { mSrc ->
            val ok = saveImage(
                bookSource, book, mSrc, bookChapter,
                explicitDownloadChapter = if (explicitDownload) {
                    "${bookChapter.index}.${MD5Utils.md5Encode16(bookChapter.url)}"
                } else null,
            )
            progressMutex.withLock {
                if (!ok) failures++
                completed++
                onProgress?.invoke(completed, total)
            }
        }.collect()
        failures
    }

    /** @return true 表示已复用有效图片，或本次获取、校验并原子发布成功。 */
    suspend fun saveImage(
        bookSource: BookSource?,
        book: Book,
        src: String,
        chapter: BookChapter? = null,
        onlineOnly: Boolean = false,
        loadOnlyWifi: Boolean = false,
        onDownload: () -> Unit = {},
        explicitDownloadChapter: String? = null,
    ): Boolean = saveImageFile(
        bookSource = bookSource,
        book = book,
        src = src,
        image = if (chapter != null) getImage(book, chapter, src) else getImage(book, src),
        chapterTitle = chapter?.title,
        onlineOnly = onlineOnly,
        loadOnlyWifi = loadOnlyWifi,
        onDownload = onDownload,
        explicitDownloadChapter = explicitDownloadChapter,
    )

    private suspend fun saveImageFile(
        bookSource: BookSource?,
        book: Book,
        src: String,
        image: File,
        chapterTitle: String?,
        onlineOnly: Boolean,
        loadOnlyWifi: Boolean,
        onDownload: () -> Unit,
        explicitDownloadChapter: String? = null,
        forceRefresh: Boolean = false,
    ): Boolean = withContext(IO) {
        try {
            // 按实际书籍文件串行获取；等待者重新检查有效性，成功时不重复联网。
            imageFiles.withFileLock(image) {
                explicitDownloadChapter?.let { imageFiles.retainDownload(image, it) }
                if (!forceRefresh && imageFiles.isValid(image)) {
                    if (!onlineOnly) imageFiles.setOnline(image, false)
                    imageFiles.touch(image)
                    return@withFileLock true
                }
                onDownload()
                val context = currentCoroutineContext()
                val analyzeUrl = AnalyzeUrl(src, source = bookSource, coroutineContext = context)
                if (onlineOnly && loadOnlyWifi && !appCtx.isWifiConnect &&
                    !analyzeUrl.urlNoQuery.startsWith("data:", true)
                ) throw IOException("WiFi not available, loadOnlyWifi enabled")
                // 同文件获取互斥，跨图片并发只遵循书源自身的限流配置。
                if (!onlineOnly) imageFiles.setOnline(image, false)
                else if (!image.exists()) imageFiles.setOnline(image, true)
                if (ImageUtils.skipDecode(bookSource, isCover = false)) {
                    imageInputStream(analyzeUrl, src, onlineOnly).use { input ->
                        imageFiles.write(image, input) { context.ensureActive() }
                    }
                    true
                } else {
                    val bytes =
                        imageInputStream(analyzeUrl, src, onlineOnly).use(InputStream::readBytes)
                    val decoded = runScriptWithContext {
                        ImageUtils.decode(src, bytes, isCover = false, bookSource, book)
                    }
                    if (decoded == null) {
                        AppLog.put("${book.name} ${chapterTitle} 图片 $src 下载失败 解码为空")
                        false
                    } else {
                        decoded.inputStream().use { input ->
                            imageFiles.write(image, input) { context.ensureActive() }
                        }
                        true
                    }
                }
            }
        } catch (e: Exception) {
            currentCoroutineContext().ensureActive()
            val msg = "${book.name} ${chapterTitle} 图片 $src 下载失败\n${e.localizedMessage}"
            AppLog.put(msg, e)
            false
        }
    }
    private suspend fun imageInputStream(analyzeUrl: AnalyzeUrl, src: String, reportProgress: Boolean): InputStream {
        if (!reportProgress || analyzeUrl.urlNoQuery.startsWith("data:", true)) {
            return analyzeUrl.getInputStreamAwait()
        }
        val response = analyzeUrl.getResponseAwait()
        if (!response.isSuccessful) {
            response.close()
            throw IOException("HTTP ${response.code}")
        }
        return ProgressResponseBody(src, ProgressManager.LISTENER, response.body).byteStream()
    }
    fun isChapterImageCacheComplete(failures: Int, filesCached: Boolean): Boolean {
        return io.legado.app.help.book.isChapterImageCacheComplete(failures, filesCached)
    }

    fun isChapterImageCacheComplete(
        book: Book,
        bookChapter: BookChapter,
        failures: Int,
    ): Boolean {
        return io.legado.app.help.book.isChapterImageCacheComplete(
            failures,
            failures == 0 && hasImageContent(book, bookChapter),
        )
    }
    private fun getChapterContentDir(book: Book, bookChapter: BookChapter): File =
        downloadDir.getFile(
            cacheFolderName,
            book.getFolderName(),
            bookChapter.getFileName().substringBeforeLast('.')
        )

    /** 章节正文文件：book_cache/<书>/<章节名主体>/<章节文件名>。 */
    fun getChapterContentFile(
        book: Book,
        bookChapter: BookChapter,
        suffix: String = "nb",
    ): File = File(getChapterContentDir(book, bookChapter), bookChapter.getFileName(suffix))

    private fun legacyChapterContentFile(book: Book, chapter: BookChapter, suffix: String = "nb") =
        File(downloadDir.getFile(cacheFolderName, book.getFolderName()), chapter.getFileName(suffix))

    /** 新缓存优先；历史缓存保留原位，避免升级时搬动仍在读取的文件。 */
    private fun cachedChapterContentFile(book: Book, chapter: BookChapter, suffix: String = "nb"): File =
        getChapterContentFile(book, chapter, suffix).let { current ->
            if (current.isFile) current else legacyChapterContentFile(book, chapter, suffix)
        }

    /** 文本渲染/图片查看/Web 等旧调用方只有 URL，也必须能复用章节下载的原图。 */
    fun getImage(book: Book, src: String): File {
        val legacy = getImageFile(bookImageDir(book), src)
        if (legacy.isFile) return legacy
        val cached = locatedChapterImages[legacy.absolutePath]
        if (cached?.isFile == true) return cached
        val bookDir = legacy.parentFile?.parentFile
        val located = bookDir?.listFiles()?.asSequence()
            ?.filter { it.isDirectory && it.name != cacheImageFolderName }
            ?.map { File(File(it, cacheImageFolderName), legacy.name) }
            ?.firstOrNull { it.isFile }
        if (located != null) {
            locatedChapterImages.put(legacy.absolutePath, located)
            return located
        }
        // 刷新仅删除原图时沿用原目的地，调用方持有的路径与重下载后的路径保持一致。
        if (cached?.parentFile?.isDirectory == true) return cached
        locatedChapterImages.remove(legacy.absolutePath)
        return legacy
    }

    fun getImage(book: Book, bookChapter: BookChapter, src: String): File =
        chapterImageFile(book, chapterImageDir(book, bookChapter), src)

    private fun chapterImageFile(book: Book, dir: File, src: String): File {
        val current = getImageFile(dir, src)
        val legacy = getImageFile(bookImageDir(book), src)
        // 历史原图及其 .online/.downloads 索引一起保留，不能搬走共享章或活动租约的文件。
        return if (!current.isFile && legacy.isFile) legacy else current
    }

    private fun getImageFile(dir: File, src: String): File =
        File(dir, "${MD5Utils.md5Encode16(src)}.${getImageSuffix(src)}")

    private fun bookImageDir(book: Book): File =
        downloadDir.getFile(cacheFolderName, book.getFolderName(), cacheImageFolderName)

    private fun chapterImageDir(book: Book, bookChapter: BookChapter): File =
        File(getChapterContentDir(book, bookChapter), cacheImageFolderName)

    private fun chapterImageDir(book: Book, chapterSubject: String): File =
        File(
            downloadDir.getFile(cacheFolderName, book.getFolderName(), chapterSubject),
            cacheImageFolderName,
        )

    @Synchronized
    fun writeImage(book: Book, src: String, bytes: ByteArray) {
        bytes.inputStream().use { imageFiles.write(getImage(book, src), it) }
    }

    @Synchronized
    fun writeImage(book: Book, bookChapter: BookChapter, src: String, bytes: ByteArray) {
        bytes.inputStream().use { imageFiles.write(getImage(book, bookChapter, src), it) }
    }

    @Synchronized
    fun isImageExist(book: Book, src: String): Boolean = getImage(book, src).exists()

    @Synchronized
    fun isImageExist(book: Book, bookChapter: BookChapter, src: String): Boolean =
        getImage(book, bookChapter, src).exists()

    fun getImageSuffix(src: String): String {
        return UrlUtil.getSuffix(src, "jpg")
    }
    fun getChapterFiles(book: Book): HashSet<String> {
        val fileNames = hashSetOf<String>()
        if (book.isLocalTxt) {
            return fileNames
        }
        val bookDir = FileUtils.createFolderIfNotExist(
            downloadDir,
            subDirs = arrayOf(cacheFolderName, book.getFolderName())
        )
        bookDir.list()?.forEach { name ->
            val entry = File(bookDir, name)
            if (entry.isDirectory) {
                // 正文按章分子目录存放：子目录名是章节主体，文件在目录里。
                entry.list()?.let { fileNames.addAll(it) }
            } else {
                fileNames.add(name)
            }
        }
        return fileNames
    }

    /**
     * 检测该章节是否下载
     */
    fun countCachedChapters(book: Book): Int {
        return appDb.bookChapterDao.getChapterList(book.bookUrl).count { chapter ->
            chapter.isVolume || hasContent(book, chapter)
        }
    }

    fun isChapterCacheComplete(book: Book, bookChapter: BookChapter): Boolean {
        return if (book.isLocal) {
            hasContent(book, bookChapter)
        } else {
            hasImageFilesCached(book, bookChapter)
        }
    }

    fun hasContent(book: Book, bookChapter: BookChapter): Boolean {
        return if (book.isLocalTxt ||
            (bookChapter.isVolume && bookChapter.url.startsWith(bookChapter.title))
        ) {
            true
        } else {
            cachedChapterContentFile(book, bookChapter).isFile
        }
    }

    /**
     * UI/队列用：仅检查图片文件是否都存在，不做 bitmap 解码校验。
     */
    fun hasImageFilesCached(book: Book, bookChapter: BookChapter): Boolean {
        if (!hasContent(book, bookChapter)) {
            return false
        }
        var ret = true
        forEachImageSrc(book, bookChapter) { src ->
            if (!isImageExist(book, bookChapter, src)) {
                ret = false
                return@forEachImageSrc
            }
        }
        return ret
    }

    /**
     * 检测图片是否下载（含 bitmap 解码校验，用于实际下载决策）
     */
    fun hasImageContent(book: Book, bookChapter: BookChapter): Boolean {
        if (!hasContent(book, bookChapter)) {
            return false
        }
        var ret = true
        forEachImageSrc(book, bookChapter) { src ->
            if (!imageFiles.isValid(getImage(book, bookChapter, src))) ret = false
        }
        return ret
    }

    private inline fun forEachImageSrc(
        book: Book,
        bookChapter: BookChapter,
        action: (String) -> Unit
    ) {
        val file = cachedChapterContentFile(book, bookChapter)
        if (file.exists()) {
            forEachImageSrc(file) { src ->
                action(NetworkUtils.getAbsoluteURL(bookChapter.url, src))
            }
            return
        }
        getContent(book, bookChapter)?.let { content ->
            for (m in AppPattern.imgPattern.findAll(content)) {
                val src = m.groupValues[1].takeIf { it.isNotEmpty() } ?: continue
                action(NetworkUtils.getAbsoluteURL(bookChapter.url, src))
            }
        }
    }

    private inline fun forEachImageSrc(file: File, action: (String) -> Unit) {
        val chars = CharArray(8192)
        val buffer = StringBuilder()
        file.bufferedReader().use { reader ->
            while (true) {
                val readSize = reader.read(chars)
                if (readSize < 0) break
                buffer.append(chars, 0, readSize)
                consumeImageSrcMatches(buffer, action)
                trimImageScanBuffer(buffer)
            }
            consumeImageSrcMatches(buffer, action)
        }
    }

    private inline fun consumeImageSrcMatches(
        buffer: StringBuilder,
        action: (String) -> Unit
    ) {
        var lastEnd = 0
        for (m in AppPattern.imgPattern.findAll(buffer)) {
            val src = m.groupValues[1].takeIf { it.isNotEmpty() } ?: continue
            action(src)
            lastEnd = m.range.last + 1
        }
        if (lastEnd > 0) {
            buffer.delete(0, lastEnd)
        }
    }

    private fun trimImageScanBuffer(buffer: StringBuilder) {
        val maxBufferSize = 16 * 1024
        if (buffer.length <= maxBufferSize) return
        val partialImgStart = buffer.lastIndexOf("<img")
        val keepFrom = when {
            partialImgStart >= 0 -> partialImgStart
            else -> max(buffer.length - 1024, 0)
        }
        buffer.delete(0, keepFrom)
    }

    private fun checkImage(file: File): Boolean {
        val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        file.inputStream().use { BitmapFactory.decodeStream(it, null, options) }
        if (options.outWidth > 0 && options.outHeight > 0) return true
        // SvgUtils 的路径重载不负责关闭输入流；这里明确拥有并关闭。
        return file.inputStream().use { input ->
            SvgUtils.getSize(input)?.let { it.width > 0 && it.height > 0 } == true
        }
    }

    /**
     * 读取章节内容
     */
    fun getContent(book: Book, bookChapter: BookChapter): String? {
        val file = cachedChapterContentFile(book, bookChapter)
        if (file.exists()) {
            val string = file.readText()
            if (string.isNotEmpty()) {
                return string
            }
            // A stale empty cache (e.g. a title-only chapter cached before blank
            // pages were supported) must not read as a load failure: drop it and
            // reload. Local books reparse to a blank page; online books fall
            // through to null so the caller still triggers a download.
            file.delete()
        }
        if (book.isLocal) {
            val string = LocalBook.getContent(book, bookChapter)
            if (string != null && book.isEpub) {
                saveText(book, bookChapter, string, notifyContentChange = false)
            }
            return string
        }
        return null
    }

    /**
     * 只统计已经落盘的章节缓存，不读取本地书源，也不会触发网络请求。
     */
    fun getCachedContentLength(book: Book, bookChapter: BookChapter): Int? {
        return getCachedContentInfo(book, bookChapter)?.contentLength
    }

    /**
     * 流式读取已落盘正文，只保留用于页数缓存校验的短前缀，不加载本地书源或网络正文。
     */
    fun getCachedContentInfo(book: Book, bookChapter: BookChapter): CachedContentInfo? {
        val file = cachedChapterContentFile(book, bookChapter)
        if (!file.isFile) return null

        return try {
            var length = 0L
            val prefix = StringBuilder(CACHED_CONTENT_PREFIX_LENGTH)
            file.bufferedReader().use { reader ->
                val buffer = CharArray(DEFAULT_BUFFER_SIZE)
                while (true) {
                    val readCount = reader.read(buffer)
                    if (readCount < 0) break
                    length += readCount
                    if (prefix.length < CACHED_CONTENT_PREFIX_LENGTH) {
                        prefix.append(
                            buffer,
                            0,
                            min(readCount, CACHED_CONTENT_PREFIX_LENGTH - prefix.length),
                        )
                    }
                    if (length > Int.MAX_VALUE) {
                        return CachedContentInfo(Int.MAX_VALUE, prefix.toString())
                    }
                }
            }
            length.toInt().takeIf { it > 0 }?.let {
                CachedContentInfo(it, prefix.toString())
            }
        } catch (_: IOException) {
            null
        }
    }

    data class CachedContentInfo(
        val contentLength: Int,
        val prefix: String,
    )

    /**
     * 删除章节内容
     */
    fun delContent(book: Book, bookChapter: BookChapter) {
        val file = getChapterContentFile(book, bookChapter)
        file.delete()
        legacyChapterContentFile(book, bookChapter).delete()
        // 章节目录里可能还有图片，非空时 delete 会失败，不会误删。
        file.parentFile?.delete()
        ContentProcessor.invalidateSemanticContent(book.bookUrl, bookChapter.index)
    }
}
