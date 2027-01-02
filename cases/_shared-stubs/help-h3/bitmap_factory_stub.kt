package android.graphics

import java.io.File

/** 边界替身：android.graphics.BitmapFactory（内容编码 raster:WxH:tag；inJustDecodeBounds 只读尺寸） */
object BitmapFactory {
    class Options {
        var inJustDecodeBounds: Boolean = false
        var inSampleSize: Int = 1
        var outWidth: Int = 0
        var outHeight: Int = 0
    }

    fun decodeFile(path: String, options: Options?): Bitmap? {
        val f = File(path)
        if (!f.exists()) return null
        val text = f.readText().trim()
        if (!text.startsWith("raster:")) return null
        val parts = text.split(":")
        if (parts.size < 3) return null
        val dims = parts[1].split("x")
        if (dims.size != 2) return null
        val w = dims[0].toIntOrNull() ?: return null
        val h = dims[1].toIntOrNull() ?: return null
        val tag = parts[2]
        if (options != null && options.inJustDecodeBounds) {
            options.outWidth = w
            options.outHeight = h
            return null
        }
        val sample = options?.inSampleSize ?: 1
        return Bitmap("raster:" + tag + ":" + sample, w / sample, h / sample)
    }
}