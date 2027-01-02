package io.legado.app.constant

/** [case-glue] 边界替身：BookType 常量（上游 constant/BookType.kt:16-81，位值逐项一致）。 */
object BookType {
    const val video = 0b100
    const val text = 0b1000
    const val updateError = 0b10000
    const val audio = 0b100000
    const val image = 0b1000000
    const val webFile = 0b10000000
    const val local = 0b100000000
    const val archive = 0b1000000000
    const val notShelf = 0b100_0000_0000
    const val localTag = "loc_book"
    const val webDavTag = "webDav::"
}

/** [case-glue] 边界替身：AppLog（只记录调用；日志文案不进 golden 行）。 */
object AppLog {
    val errors = ArrayList<String>()
    fun put(msg: String) { errors.add(msg) }
    fun put(msg: String, e: Throwable?) { errors.add(msg) }
}

/** [case-glue] 边界替身：EventBus.SAVE_CONTENT 事件名。 */
object EventBus {
    const val SAVE_CONTENT = "saveContent"
}
