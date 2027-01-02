package probe

class StubImage(val path: String, val parent: String, private val existsFlag: Boolean, val bytes: ByteArray) {
    fun exists(): Boolean = existsFlag
}
