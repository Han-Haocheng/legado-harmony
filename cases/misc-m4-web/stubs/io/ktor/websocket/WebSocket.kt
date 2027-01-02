package io.ktor.websocket

/** 边界替身：io.ktor.websocket 的 Frame / CloseReason / send / close / readText。 */
interface WebSocketSession {
    val sent: MutableList<String>
    val closed: MutableList<CloseReason>
}

class CloseReason(val code: Codes, val message: String) {
    enum class Codes(val number: Int) {
        NORMAL(1000),
        INTERNAL_ERROR(1011)
    }
}

sealed class Frame {
    class Text(val data: String) : Frame()
    class Binary(val data: ByteArray) : Frame()
    class Close(val reason: CloseReason) : Frame()
}

fun Frame.readText(): String = (this as Frame.Text).data

suspend fun WebSocketSession.send(text: String) {
    sent.add(text)
}

suspend fun WebSocketSession.close(reason: CloseReason) {
    closed.add(reason)
}
