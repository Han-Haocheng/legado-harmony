package android.os

import java.io.Closeable
import java.io.File
import java.io.RandomAccessFile

/** [case-glue] 边界替身：java.io.FileDescriptor 的随机读写句柄（只走 Os.* 与 ParcelFileDescriptor.open）。 */
class FileDescriptor(val raf: RandomAccessFile)

/** [case-glue] 边界替身：ParcelFileDescriptor（open 打开真实文件，供 Os.pread/pwrite/fstat/ftruncate）。 */
class ParcelFileDescriptor(private val raf: RandomAccessFile) : Closeable {
    val fileDescriptor: FileDescriptor get() = FileDescriptor(raf)
    override fun close() { raf.close() }
    companion object {
        const val MODE_READ_ONLY: Int = 0
        const val MODE_READ_WRITE: Int = 1
        fun open(file: File, mode: Int): ParcelFileDescriptor? {
            return try {
                ParcelFileDescriptor(RandomAccessFile(file, "rw"))
            } catch (_: Exception) {
                null
            }
        }
    }
}
