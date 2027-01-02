package me.ag2s.epublib.epub

import java.io.OutputStream
import io.legado.app.service.ExportBookService
import me.ag2s.epublib.domain.EpubBook
import probe.Probe

interface EpubWriterProcessor {
    interface Callback {
        fun onProgressing(total: Int, progress: Int)
    }
}

object EpubHarness {
    var currentBookUrl: String = ""
}

class EpubWriter {
    private var callback: EpubWriterProcessor.Callback? = null

    fun setCallback(callback: EpubWriterProcessor.Callback): EpubWriter {
        this.callback = callback
        return this
    }

    fun write(book: EpubBook, out: OutputStream) {
        Probe.record("epub.write:start")
        val cb = callback
        if (cb != null) {
            cb.onProgressing(2, 1)
            Probe.record("epub.progress:" + (ExportBookService.exportProgress[EpubHarness.currentBookUrl] ?: -1))
            cb.onProgressing(2, 2)
            Probe.record("epub.progress:" + (ExportBookService.exportProgress[EpubHarness.currentBookUrl] ?: -1))
        }
        Probe.record("epub.write:end")
    }
}
