package io.legado.app.domain.model.readaloud

/** 边界替身：domain/model/readaloud/ReadAloudSessionState.kt（enum + 状态数据类，字段面与上游逐字）。 */
enum class ReadAloudSessionStatus {
    Idle,
    Playing,
    Paused,
}

data class ReadAloudPlaybackInfo(
    val chapterTitle: String = "",
    val chapterIndex: Int = -1,
    val chapterPosition: Int = 0,
    val chapterLength: Int = 0,
)

data class ReadAloudSessionState(
    val status: ReadAloudSessionStatus = ReadAloudSessionStatus.Idle,
    val playback: ReadAloudPlaybackInfo = ReadAloudPlaybackInfo(),
    val timerMinutes: Int = 0,
    val timerChapters: Int = 0,
    val followReadAloudPosition: Boolean = true,
)
