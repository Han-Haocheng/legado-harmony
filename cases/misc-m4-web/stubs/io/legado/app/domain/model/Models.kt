package io.legado.app.domain.model

/** 边界替身：BookSearchScope（WebSocket 只把偏好串原样包进去）。 */
class BookSearchScope(val raw: String)

/** 边界替身：MatchMode（value + companion of）。 */
enum class MatchMode(val value: Int) {
    DEFAULT(0),
    EXACT(1);

    companion object {
        fun of(value: Int): MatchMode = entries.getOrElse(value) { DEFAULT }
    }
}
