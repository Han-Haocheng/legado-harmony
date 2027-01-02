package android.content

import android.net.Uri
import android.os.ParcelFileDescriptor
import java.io.File

class ContentResolver {
    val openCalls = ArrayList<String>()
    fun openFileDescriptor(uri: Uri, mode: String): ParcelFileDescriptor? {
        openCalls.add((uri.path ?: "") + "|" + mode)
        return uri.path?.let { ParcelFileDescriptor.open(File(it), ParcelFileDescriptor.MODE_READ_WRITE) }
    }
}

/** [case-glue] 边界替身：android.content.Context（externalFilesDir / contentResolver）。 */
class Context {
    var externalFilesDir: File = File(".")
    var filesDir: File = externalFilesDir
    val contentResolver = ContentResolver()
    fun getExternalFilesDir(type: String?): File = externalFilesDir
}
