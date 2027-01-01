package io.legado.app.feature.reader.platform

import io.legado.app.feature.reader.core.source.ReaderLocalPresentation

/** [case-glue] 边界替身：ReaderLocalPresentationResolver.resolve（presentation 分支；本案不覆盖）。 */
object ReaderLocalPresentationResolver {
    fun resolve(html: String, decodeEntities: Boolean = false): ReaderLocalPresentation? = ReaderLocalPresentation(html)
}
