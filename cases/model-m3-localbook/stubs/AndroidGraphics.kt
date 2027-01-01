package android.graphics

import java.io.OutputStream

/** [case-glue] 边界替身：android.graphics.Bitmap 位图（数据面 + compress 输出确定性字节）。 */
class Bitmap(var width: Int = 0, var height: Int = 0, val byteCount: Int = width * height * 4, var isRecycled: Boolean = false) {
    var erasedColor: Int = 0
    var compressCalls: Int = 0
    var compressedFormat: CompressFormat? = null
    var compressedQuality: Int = 0
    enum class CompressFormat { JPEG, PNG, WEBP }
    fun eraseColor(color: Int) { erasedColor = color }
    fun compress(format: CompressFormat, quality: Int, stream: OutputStream): Boolean {
        compressCalls++
        compressedFormat = format
        compressedQuality = quality
        stream.write(("IMG|" + width + "x" + height + "|" + format.name + "|" + quality).toByteArray())
        stream.flush()
        return true
    }
}

/** [case-glue] 边界替身：Color.WHITE。 */
object Color {
    const val WHITE: Int = -1
}

/** [case-glue] 边界替身：BitmapFactory.decodeResource / decodeFile / decodeByteArray 走注册表。 */
class BitmapFactory {
    class Options {
        var inJustDecodeBounds: Boolean = false
        var outWidth: Int = -1
        var outHeight: Int = -1
    }
    companion object {
        val decodedFiles = HashMap<String, IntArray>()
        val decodeFileCalls = ArrayList<String>()
        val resourceBitmaps = HashMap<Int, Bitmap>()
        val decodeByteArrayCalls = ArrayList<String>()
        var decodeByteArrayResult: Bitmap? = null
        fun decodeResource(res: Any?, id: Int): Bitmap = resourceBitmaps[id] ?: Bitmap(0, 0)
        fun decodeFile(path: String, op: Options): Bitmap? {
            decodeFileCalls.add(path)
            val dims = decodedFiles[path] ?: return null
            if (op.inJustDecodeBounds) {
                op.outWidth = dims[0]
                op.outHeight = dims[1]
                return null
            }
            return Bitmap(dims[0], dims[1])
        }
        fun decodeByteArray(bytes: ByteArray, offset: Int, length: Int): Bitmap {
            val text = String(bytes, offset, length)
            decodeByteArrayCalls.add(text)
            return decodeByteArrayResult ?: Bitmap(8, 8)
        }
    }
}
