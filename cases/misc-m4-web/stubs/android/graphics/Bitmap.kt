package android.graphics

import java.io.OutputStream

/** 边界替身：android.graphics.Bitmap / Bitmap.CompressFormat（KtorServer.kt 的 respondReturnData）。 */
class Bitmap {
    enum class CompressFormat { PNG }

    fun compress(format: CompressFormat, quality: Int, out: OutputStream): Boolean {
        out.write(byteArrayOf(0x89.toByte(), 0x50, 0x4e, 0x47))
        return true
    }
}
