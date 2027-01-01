package io.legado.app.help.book

import io.legado.app.data.entities.Book

/** 边界替身：上游 help/book/BookExtensions.kt 的 val Book.isLocal 扩展属性。 */
val Book.isLocal: Boolean get() = local
