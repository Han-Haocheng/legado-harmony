package org.jsoup.select

import org.jsoup.nodes.Element

/** [case-glue] 边界替身：jsoup Elements（first/remove/Iterable）。 */
class Elements(val list: List<Element>) : Iterable<Element> {
    override fun iterator(): Iterator<Element> = list.iterator()
    fun first(): Element? = list.firstOrNull()
    fun remove() { for (el in list) el.remove() }
    fun size(): Int = list.size
}
