package io.legado.app.model

import io.legado.app.data.entities.Book
import probe.Probe

object ReadBook {
    fun onChapterListUpdated(newBook: Book) {
        Probe.record("readBook.onChapterListUpdated:" + newBook.bookUrl)
    }
}
