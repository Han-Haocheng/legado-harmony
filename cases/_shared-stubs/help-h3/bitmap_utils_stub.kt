package io.legado.app.utils

import android.content.Context
import android.graphics.Bitmap
import java.io.File

/** 边界替身：上游 utils/BitmapUtils.kt 的 decodeBitmap/decodeAssetsBitmap + Bitmap.stackBlur/resizeAndRecycle（文件内容编码尺寸/描述） */
object BitmapUtils {
    fun decodeBitmap(path: String, width: Int, height: Int): Bitmap? {
        val f = File(path)
        if (!f.exists()) return null
        val text = f.readText().trim()
        if (!text.startsWith("img:")) return null
        return Bitmap("decoded:" + text + ":" + width + "x" + height, width, height)
    }

    fun decodeAssetsBitmap(context: Context, path: String, width: Int, height: Int): Bitmap? {
        if (path.contains("missing")) return null
        return Bitmap("asset:" + path + ":" + width + "x" + height, width, height)
    }
}

fun Bitmap.stackBlur(radius: Int = 8, scale: Int = 2): Bitmap {
    return Bitmap("blur:" + this.desc + ":" + radius, this.width, this.height)
}

fun Bitmap.resizeAndRecycle(width: Int, height: Int): Bitmap {
    return Bitmap("resized:" + this.desc + ":" + width + "x" + height, width, height)
}