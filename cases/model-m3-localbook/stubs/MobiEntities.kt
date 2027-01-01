package io.legado.app.lib.mobi.entities

/** [case-glue] 边界替身：TOC（label / href / subitems）。 */
class TOC(val label: String, val href: String, val subitems: List<TOC>? = null)
