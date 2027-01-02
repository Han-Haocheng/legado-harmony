package io.legado.app.model

import android.app.Application
import io.legado.app.data.entities.Book
import probe.Probe

class ReadAloudBookSession(var book: Book?)

/** 边界替身：model/ReadAloud 的 bookSession + resume/pause/stop（胶囊适配器的调用面）。 */
object ReadAloud {
    var bookSession: ReadAloudBookSession = ReadAloudBookSession(null)

    fun pause(application: Application) {
        Probe.record("readAloud.pause")
    }

    fun resume(application: Application) {
        Probe.record("readAloud.resume")
    }

    fun stop(application: Application) {
        Probe.record("readAloud.stop")
    }
}
