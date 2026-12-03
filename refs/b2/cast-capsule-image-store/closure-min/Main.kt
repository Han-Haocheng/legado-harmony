import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import io.legado.app.feature.reader.core.cast.CastCapsuleStyle
import io.legado.app.help.readaloud.cast.CastCapsuleImageCache
import io.legado.app.help.readaloud.cast.CastCapsuleStyleStore
import splitties.init.appCtx
import java.io.File
import java.nio.file.Files
import java.util.Locale
import kotlin.coroutines.Continuation
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.startCoroutine

/**
 * 卡 B harness：在 JVM 上跑上游 CastCapsuleStyleStore 的底图三方法 + CastCapsuleImageCache，
 * 输出 11 个场景的稳定文本（golden 侧）。
 *
 * 桩（manual-extractions 内联）：android.content.Context/ContentResolver/SharedPreferences、android.net.Uri、
 * android.graphics.Bitmap/BitmapFactory/Rect/RectF、androidx.collection.LruCache、splitties.init.appCtx、
 * io.legado.app.utils.GSON、io.legado.app.help.config.ReadStyleResolver。
 * 桩只做「记录 + 可配置输入」，不含被测算术（采样、居中裁切都在上游代码里）。
 *
 * coroutine-lite：本 harness 不引 kotlinx-coroutines（gen-golden 的 classpath 只有 kotlin-stdlib），
 * 用 stdlib 的 startCoroutine 驱动 suspend 调用；被测代码的桩不会真挂起，故可用。
 */

private class Rows {
    private val items = mutableListOf<Array<String>>()

    fun add(scenario: String, text: String) {
        items.add(arrayOf(scenario, text))
    }

    fun toJson(): String {
        val order = mutableListOf<String>()
        val byScenario = LinkedHashMap<String, MutableList<String>>()
        for (item in items) {
            if (!byScenario.containsKey(item[0])) {
                order.add(item[0])
                byScenario[item[0]] = mutableListOf()
            }
            byScenario.getValue(item[0]).add(item[1])
        }
        val out = StringBuilder("[")
        for ((index, scenario) in order.withIndex()) {
            if (index > 0) out.append(",")
            out.append("\n  {\"scenario\":\"").append(scenario).append("\",\"pages\":[")
            val texts = byScenario.getValue(scenario)
            for ((ti, text) in texts.withIndex()) {
                if (ti > 0) out.append(",")
                out.append("{\"text\":\"").append(text).append("\"}")
            }
            out.append("]}")
        }
        out.append("\n]")
        return out.toString()
    }
}

private class Box(val width: Int, val height: Int, val left: Float, val top: Float, val right: Float, val bottom: Float)

private val rows = Rows()

private val NAME_SHAPE = Regex("^capsule_[0-9]+[.]img$")

private fun bytes(vararg values: Int): ByteArray = ByteArray(values.size) { values[it].toByte() }

private fun imageDir(root: File): File = File(root, "cast_capsule_images")

private fun imageNames(root: File): List<String> =
    imageDir(root).listFiles()?.map { it.name }?.sorted() ?: emptyList()

private fun fmt(value: Float): String = String.format(Locale.ROOT, "%.3f", value)

private fun <T> runBlockingLite(block: suspend () -> T): T {
    var result: Result<T>? = null
    block.startCoroutine(object : Continuation<T> {
        override val context = EmptyCoroutineContext

        override fun resumeWith(r: Result<T>) {
            result = r
        }
    })
    return requireNotNull(result) { "coroutine-lite: 桩不应真挂起" }.getOrThrow()
}

fun main() {
    val root = Files.createTempDirectory("capsule-image-store").toFile()
    val context = Context()
    context.filesDir = root
    appCtx.filesDir = root

    // S1 saveImage：目录/命名/字节/返回形态
    context.contentResolver.bytes = bytes(1, 2, 3, 4)
    val uri1 = CastCapsuleStyleStore.saveImage(context, Uri.parse("content://media/pick/1"))
    val file1 = File(Uri.parse(uri1).path)
    rows.add("s1_saveImage", "dirIsDir=" + imageDir(root).isDirectory)
    rows.add("s1_saveImage", "nameShape=" + NAME_SHAPE.matches(file1.name))
    rows.add("s1_saveImage", "size=" + file1.length())
    rows.add("s1_saveImage", "uriIsFileScheme=" + uri1.startsWith("file:///"))
    rows.add("s1_saveImage", "uriMatchesPath=" + (uri1 == "file://" + file1.absolutePath))

    // S2 连拍两个（睡 5ms 避开同一毫秒撞名）
    Thread.sleep(5)
    context.contentResolver.bytes = bytes(7, 8)
    val uri2 = CastCapsuleStyleStore.saveImage(context, Uri.parse("content://media/pick/2"))
    rows.add("s2_saveTwice", "count=" + imageNames(root).size)
    rows.add("s2_saveTwice", "namesDistinct=" + (uri1 != uri2))
    rows.add("s2_saveTwice", "secondSize=" + File(Uri.parse(uri2).path).length())

    // S3 deleteImage：自己目录里的文件被删
    CastCapsuleStyleStore.deleteImage(uri2)
    rows.add("s3_deleteOwn", "removed=" + !File(Uri.parse(uri2).path).exists())
    rows.add("s3_deleteOwn", "count=" + imageNames(root).size)

    // S4 deleteImage：目录外文件不删（含 .. 绕过）
    val otherDir = File(root, "other")
    otherDir.mkdirs()
    val outside = File(otherDir, "x.img")
    outside.writeBytes(bytes(5, 6))
    CastCapsuleStyleStore.deleteImage("file://" + outside.absolutePath)
    rows.add("s4_deleteOutside", "kept=" + outside.exists())
    CastCapsuleStyleStore.deleteImage("file://" + otherDir.absolutePath + "/../other/x.img")
    rows.add("s4_deleteOutside", "dotDotKept=" + outside.exists())

    // S5 空串
    CastCapsuleStyleStore.deleteImage("")
    rows.add("s5_deleteBlank", "count=" + imageNames(root).size)

    // S6 非法串
    CastCapsuleStyleStore.deleteImage("garbage")
    rows.add("s6_deleteMalformed", "noThrow=true")
    rows.add("s6_deleteMalformed", "count=" + imageNames(root).size)

    // S7 cached：空/未命中/命中同一实例
    BitmapFactory.boundWidth = 64
    BitmapFactory.boundHeight = 64
    BitmapFactory.decodeWidth = 64
    BitmapFactory.decodeHeight = 64
    rows.add("s7_cached", "emptyNull=" + (CastCapsuleImageCache.cached("") == null))
    rows.add("s7_cached", "missNull=" + (CastCapsuleImageCache.cached(uri1) == null))
    val loaded1 = runBlockingLite { CastCapsuleImageCache.load(uri1) }
    val cached1 = CastCapsuleImageCache.cached(uri1)
    rows.add("s7_cached", "loadedNotNull=" + (loaded1 != null))
    rows.add("s7_cached", "sameInstance=" + (loaded1 === cached1))

    // S8 load：解码失败→null 且不入缓存；命中后不再解码
    val badUri = "file://" + File(root, "not-an-image.img").absolutePath
    BitmapFactory.boundWidth = 0
    BitmapFactory.boundHeight = 0
    val bad = runBlockingLite { CastCapsuleImageCache.load(badUri) }
    rows.add("s8_load", "badNull=" + (bad == null))
    rows.add("s8_load", "badNotCached=" + (CastCapsuleImageCache.cached(badUri) == null))

    BitmapFactory.boundWidth = 800
    BitmapFactory.boundHeight = 600
    BitmapFactory.decodeWidth = 800
    BitmapFactory.decodeHeight = 600
    val goodUri = "file://" + File(root, "s8-good.img").absolutePath
    val calls0 = BitmapFactory.decodeCalls
    val good1 = runBlockingLite { CastCapsuleImageCache.load(goodUri) }
    val calls1 = BitmapFactory.decodeCalls
    val good2 = runBlockingLite { CastCapsuleImageCache.load(goodUri) }
    val calls2 = BitmapFactory.decodeCalls
    rows.add("s8_load", "goodNotNull=" + (good1 != null))
    rows.add("s8_load", "decodeDeltaFirst=" + (calls1 - calls0))
    rows.add("s8_load", "sameOnSecond=" + (good1 === good2))
    rows.add("s8_load", "decodeDeltaSecond=" + (calls2 - calls1))

    // S9 采样算术（经 load 触发，桩记录 Options.inSampleSize）
    val dims = listOf(2048 to 1024, 1024 to 1024, 5000 to 3000, 500 to 400, 0 to 0)
    for ((width, height) in dims) {
        BitmapFactory.boundWidth = width
        BitmapFactory.boundHeight = height
        BitmapFactory.decodeWidth = width
        BitmapFactory.decodeHeight = height
        BitmapFactory.lastSample = -1
        val uri = "file://" + File(root, "s9-" + width + "x" + height + ".img").absolutePath
        val decoded = runBlockingLite { CastCapsuleImageCache.load(uri) }
        val sample = if (width > 0 && height > 0 && decoded != null) BitmapFactory.lastSample.toString() else "none"
        rows.add("s9_sample", width.toString() + "x" + height + "=sample:" + sample + ",null:" + (decoded == null))
    }

    // S10 coverRects：只用可精确表示的缩放比，避开 float 打印差
    val boxes = listOf(
        Box(800, 400, 0f, 0f, 400f, 400f),
        Box(400, 800, 0f, 0f, 400f, 400f),
        Box(200, 100, 0f, 0f, 400f, 400f),
        Box(800, 800, 0f, 0f, 400f, 400f),
        Box(800, 400, 10f, 20f, 410f, 420f),
        Box(800, 400, 0f, 0f, 0f, 400f),
    )
    for (box in boxes) {
        val rects = CastCapsuleImageCache.coverRects(Bitmap(box.width, box.height), box.left, box.top, box.right, box.bottom)
        val label = box.width.toString() + "x" + box.height + "@" + fmt(box.left) + "," + fmt(box.top) + "," + fmt(box.right) + "," + fmt(box.bottom)
        val value = if (rects == null) "null" else
            rects.first.left.toString() + "," + rects.first.top + "," + rects.first.right + "," + rects.first.bottom + "|" +
                fmt(rects.second.left) + "," + fmt(rects.second.top) + "," + fmt(rects.second.right) + "," + fmt(rects.second.bottom)
        rows.add("s10_coverRects", label + "=" + value)
    }

    // S11 preload：空 bgImage 不解码；非空解一次
    val emptyStyle = CastCapsuleStyle()
    val callsA = BitmapFactory.decodeCalls
    runBlockingLite { CastCapsuleStyleStore.preload(emptyStyle) }
    val callsB = BitmapFactory.decodeCalls
    rows.add("s11_preload", "emptyDelta=" + (callsB - callsA))

    BitmapFactory.boundWidth = 300
    BitmapFactory.boundHeight = 300
    BitmapFactory.decodeWidth = 300
    BitmapFactory.decodeHeight = 300
    val preloadUri = "file://" + File(root, "s11-preload.img").absolutePath
    val withImage = emptyStyle.copy(bgImage = preloadUri)
    val callsC = BitmapFactory.decodeCalls
    runBlockingLite { CastCapsuleStyleStore.preload(withImage) }
    val callsD = BitmapFactory.decodeCalls
    rows.add("s11_preload", "nonEmptyDelta=" + (callsD - callsC))

    println(rows.toJson())
    root.deleteRecursively()
}
