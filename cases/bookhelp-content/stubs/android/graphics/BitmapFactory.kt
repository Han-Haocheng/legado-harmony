package android.graphics

import java.io.InputStream

class Bitmap(val width: Int = 0, val height: Int = 0)

/**
 * [case-glue] 边界替身：BitmapFactory（BookHelp.checkImage 只读 outWidth/outHeight）。
 * 约定：文件字节为文本 `BMP:<w>x<h>` 前缀即视为位图 w×h（与产品重放 @kit.ImageKit 垫片同规则）。
 */
class BitmapFactory {
    class Options {
        var inJustDecodeBounds: Boolean = false
        var outWidth: Int = -1
        var outHeight: Int = -1
    }
    companion object {
        fun decodeStream(input: InputStream, outPadding: Any?, opts: Options): Bitmap? {
            val bytes = try { input.readBytes() } catch (_: Exception) { return null }
            val text = bytes.toString(Charsets.UTF_8)
            val m = Regex("^BMP:(\\d+)x(\\d+)").find(text) ?: return null
            opts.outWidth = m.groupValues[1].toInt()
            opts.outHeight = m.groupValues[2].toInt()
            return null
        }
    }
}
