package io.legado.app.model

import android.app.Application
import io.legado.app.data.entities.Book
import io.legado.app.data.entities.BookChapter
import probe.Probe

/** 边界替身：model/AudioPlay 的对象态字段（胶囊适配器的读数面）+ 动作记录。 */
object AudioPlay {
    var book: Book? = null
    var status: Int = 0
    var durChapterPos: Int = 0
    var durAudioSize: Int = 0
    var inBookshelf: Boolean = false
    var durChapter: BookChapter? = null
    var durChapterIndex: Int = 0

    fun pause(application: Application) {
        Probe.record("audioPlay.pause")
    }

    fun resume(application: Application) {
        Probe.record("audioPlay.resume")
    }

    fun stop() {
        Probe.record("audioPlay.stop")
    }

    fun loadOrUpPlayUrl() {
        Probe.record("audioPlay.loadOrUpPlayUrl")
    }
}
