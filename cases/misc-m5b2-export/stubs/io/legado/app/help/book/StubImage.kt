package io.legado.app.help.book

/** BookHelp.getImage 的 File 替身（上游 File → 固定虚拟路径 + exists 控制 + 字节内容）。 */
class StubImage(val path: String, val parent: String, private val existsFlag: Boolean, val bytes: ByteArray) {
    fun exists(): Boolean = existsFlag
}
