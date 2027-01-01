package android.content

import android.net.Uri
import android.os.ParcelFileDescriptor

/** [case-glue] 边界替身：ContentResolver.openFileDescriptor 走注册表。 */
class ContentResolver {
    val pfdByUriPath = HashMap<String, ParcelFileDescriptor>()
    val openCalls = ArrayList<String>()
    fun openFileDescriptor(uri: Uri, mode: String): ParcelFileDescriptor? {
        openCalls.add((uri.path ?: "") + "|" + mode)
        return pfdByUriPath[uri.path]
    }
}

/** [case-glue] 边界替身：Resources（只有 displayMetrics.widthPixels 被 SystemUtils 用）。 */
class Resources {
    class DisplayMetrics { var widthPixels: Int = 300 }
    val displayMetrics = DisplayMetrics()
}

/** [case-glue] 边界替身：Context（resources / contentResolver / getString）。 */
class Context {
    val resources = Resources()
    val contentResolver = ContentResolver()
    fun getString(resId: Int): String = "res#" + resId
}
