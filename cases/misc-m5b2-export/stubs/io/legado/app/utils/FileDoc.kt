package io.legado.app.utils

import android.net.Uri
import io.legado.app.help.book.StubImage
import java.io.IOException
import java.io.OutputStream
import probe.Probe

/** 边界替身：FileDoc / StubFs（内存虚拟文件树；txt 字节真实捕获，epub 写出只走端口事件）。 */
class FileDoc(val path: String) {
    val name: String get() = path.substringAfterLast("/")
    val isDir: Boolean get() = StubFs.nodes[path]?.isDir ?: false
    val uri: Uri get() = Uri(path)

    fun readBytes(): ByteArray = StubFs.nodes[path]?.bytes?.copyOf() ?: ByteArray(0)

    fun readText(): String = String(readBytes(), Charsets.UTF_8)

    override fun toString(): String = path

    companion object {
        fun fromDir(path: String): FileDoc {
            StubFs.ensureDir(path)
            return FileDoc(path)
        }

        fun fromFile(path: String): FileDoc {
            StubFs.ensureFile(path)
            return FileDoc(path)
        }
    }
}

object StubFs {
    class Node(val path: String, val isDir: Boolean) {
        var bytes: ByteArray = ByteArray(0)
    }

    val nodes: LinkedHashMap<String, Node> = LinkedHashMap()
    val failOpen: MutableSet<String> = mutableSetOf()

    fun reset() {
        nodes.clear()
        failOpen.clear()
    }

    private fun join(base: String, name: String): String {
        if (base.isEmpty() || base == "/") return "/" + name
        return base.trimEnd('/') + "/" + name
    }

    fun ensureDir(path: String) {
        if (path.isEmpty()) return
        val parts = path.split("/").filter { it.isNotEmpty() }
        var current = ""
        for (part in parts) {
            current = current + "/" + part
            val existing = nodes[current]
            if (existing == null) {
                nodes[current] = Node(current, true)
            }
        }
    }

    fun ensureFile(path: String): Node {
        val parent = path.substringBeforeLast("/", "")
        if (parent.isNotEmpty()) ensureDir(parent)
        val existing = nodes[path]
        if (existing != null) return existing
        val node = Node(path, false)
        nodes[path] = node
        return node
    }

    fun addFile(path: String, text: String) {
        val node = ensureFile(path)
        node.bytes = text.toByteArray(Charsets.UTF_8)
    }

    fun addBytes(path: String, bytes: ByteArray) {
        val node = ensureFile(path)
        node.bytes = bytes.copyOf()
    }

    private fun children(dir: String): ArrayList<FileDoc> {
        val prefix = if (dir == "/") "/" else dir.trimEnd('/') + "/"
        val out = ArrayList<FileDoc>()
        for (node in nodes.values) {
            if (!node.path.startsWith(prefix)) continue
            val rest = node.path.substring(prefix.length)
            if (rest.isNotEmpty() && !rest.contains("/")) {
                out.add(FileDoc(node.path))
            }
        }
        return out
    }

    fun removeRecursive(path: String) {
        val prefix = path.trimEnd('/') + "/"
        val keys = nodes.keys.filter { it == path || it.startsWith(prefix) }
        for (key in keys) nodes.remove(key)
    }

    fun dump(root: String): List<String> {
        val prefix = if (root == "/") "/" else root.trimEnd('/') + "/"
        val lines = ArrayList<String>()
        for (node in nodes.values) {
            if (node.path == root) continue
            if (!node.path.startsWith(prefix)) continue
            if (node.isDir) {
                lines.add("dir:" + node.path)
            } else {
                lines.add("file:" + node.path + "|bytes=" + node.bytes.size + "|text=" + Probe.esc(String(node.bytes, Charsets.UTF_8)))
            }
        }
        lines.sort()
        return lines
    }
}

fun FileDoc.find(name: String): FileDoc? {
    val prefix = if (path == "/") "/" else path.trimEnd('/') + "/"
    val target = prefix + name
    return if (StubFs.nodes.containsKey(target)) FileDoc(target) else null
}

fun FileDoc.delete(): Boolean {
    StubFs.removeRecursive(path)
    return true
}

fun FileDoc.createFileIfNotExist(fileName: String, vararg subDirs: String): FileDoc {
    var dir = path
    for (sub in subDirs) {
        dir = if (dir == "/") "/" + sub else dir.trimEnd('/') + "/" + sub
    }
    StubFs.ensureDir(dir)
    val target = if (dir == "/") "/" + fileName else dir.trimEnd('/') + "/" + fileName
    StubFs.ensureFile(target)
    return FileDoc(target)
}

fun FileDoc.list(): ArrayList<FileDoc>? {
    if (!isDir) return null
    val prefix = if (path == "/") "/" else path.trimEnd('/') + "/"
    val out = ArrayList<FileDoc>()
    for (node in StubFs.nodes.values) {
        if (!node.path.startsWith(prefix)) continue
        val rest = node.path.substring(prefix.length)
        if (rest.isNotEmpty() && !rest.contains("/")) out.add(FileDoc(node.path))
    }
    return out
}

fun FileDoc.openOutputStream(): Result<OutputStream> {
    if (StubFs.failOpen.contains(path)) {
        return Result.failure(IOException("open fail"))
    }
    StubFs.ensureFile(path)
    val target = path
    val stream = object : OutputStream() {
        override fun write(b: Int) {
            write(byteArrayOf(b.toByte()), 0, 1)
        }

        override fun write(b: ByteArray, off: Int, len: Int) {
            val node = StubFs.ensureFile(target)
            val old = node.bytes
            val next = ByteArray(old.size + len)
            System.arraycopy(old, 0, next, 0, old.size)
            System.arraycopy(b, off, next, old.size, len)
            node.bytes = next
        }
    }
    return Result.success(stream)
}

fun FileDoc.writeFile(file: StubImage) {
    val node = StubFs.ensureFile(path)
    node.bytes = file.bytes.copyOf()
}

fun FileDoc.writeFile(file: java.io.File) {
    val node = StubFs.ensureFile(path)
    node.bytes = file.readBytes()
}
