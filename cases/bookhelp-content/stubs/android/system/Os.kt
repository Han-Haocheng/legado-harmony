package android.system

import android.os.FileDescriptor
import java.io.FileDescriptor as JFileDescriptor

/** [case-glue] 边界替身：android.system.Os（pread/pwrite/ftruncate/fstat 用 RandomAccessFile 承载）。 */
class Stat(val st_size: Long)

object Os {
    fun fstat(fd: FileDescriptor): Stat = Stat(fd.raf.length())

    fun pread(fd: FileDescriptor, bytes: ByteArray, byteOffset: Int, byteCount: Int, fileOffset: Long): Int {
        val raf = fd.raf
        if (fileOffset >= raf.length()) return 0
        raf.seek(fileOffset)
        val max = minOf(byteCount.toLong(), raf.length() - fileOffset).toInt()
        raf.readFully(bytes, byteOffset, max)
        return max
    }

    fun pwrite(fd: FileDescriptor, bytes: ByteArray, byteOffset: Int, byteCount: Int, fileOffset: Long): Int {
        val raf = fd.raf
        raf.seek(fileOffset)
        raf.write(bytes, byteOffset, byteCount)
        return byteCount
    }

    fun ftruncate(fd: FileDescriptor, length: Long) {
        fd.raf.setLength(length)
    }
}
