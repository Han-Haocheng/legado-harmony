package io.legado.app.data.repository

import io.legado.app.data.entities.Book

/** 边界替身：ExportBookshelf 只调用 BookRepository.getBook(bookUrl)。 */
interface BookRepository {
    suspend fun getBook(bookUrl: String): Book?
}
