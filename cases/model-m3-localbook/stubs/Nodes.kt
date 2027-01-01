package org.jsoup.nodes

/** [case-glue] 边界替身：jsoup Element/Document（只覆盖 MobiFile 用到的 API + 极简 HTML 解析/选择器）。 */
open class Element(val tag: String) {
    val attrs = LinkedHashMap<String, String>()
    val children = ArrayList<Any>()
    var parent: Element? = null

    fun attr(name: String): String = attrs[name] ?: ""
    fun attr(name: String, value: String) { attrs[name] = value }
    fun removeAttr(name: String) { attrs.remove(name) }

    fun text(): String {
        val sb = StringBuilder()
        collectText(this, sb)
        return sb.toString().replace(Regex("\\s+"), " ").trim()
    }

    open fun outerHtml(): String {
        val inner = renderInner()
        if (tag == "document") return inner
        val sb = StringBuilder("<").append(tag)
        for ((k, v) in attrs) sb.append(" ").append(k).append("=\"").append(escapeAttr(v)).append("\"")
        if (tag in VOID_TAGS) return sb.append(">").toString()
        sb.append(">").append(inner).append("</").append(tag).append(">")
        return sb.toString()
    }

    private fun renderInner(): String {
        val sb = StringBuilder()
        for (child in children) {
            when (child) {
                is Element -> sb.append(child.outerHtml())
                is String -> sb.append(escapeText(child))
            }
        }
        return sb.toString()
    }

    fun remove() {
        parent?.children?.remove(this)
        parent = null
    }

    fun getElementsByTag(tagName: String): List<Element> {
        val out = ArrayList<Element>()
        collectTag(this, tagName.lowercase(), out)
        return out
    }

    fun select(selector: String): org.jsoup.select.Elements {
        val out = ArrayList<Element>()
        selectInto(this, selector, out)
        return org.jsoup.select.Elements(out)
    }

    companion object {
        val VOID_TAGS = setOf("img", "br", "hr", "meta", "link", "input")
        fun escapeText(s: String): String = s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
        fun escapeAttr(s: String): String = s.replace("&", "&amp;").replace("\"", "&quot;").replace("<", "&lt;").replace(">", "&gt;")
        private fun collectText(el: Element, sb: StringBuilder) {
            for (child in el.children) {
                when (child) {
                    is Element -> { collectText(child, sb); sb.append(" ") }
                    is String -> sb.append(child)
                }
            }
        }
        private fun collectTag(el: Element, tag: String, out: ArrayList<Element>) {
            if (el.tag == tag) out.add(el)
            for (child in el.children) if (child is Element) collectTag(child, tag, out)
        }
        private fun selectInto(root: Element, selector: String, out: ArrayList<Element>) {
            if (matches(root, selector)) out.add(root)
            for (child in root.children) if (child is Element) selectInto(child, selector, out)
        }
        private fun matches(el: Element, selector: String): Boolean {
            if (selector.startsWith("[")) {
                if (!selector.endsWith("]")) return false
                return matchAttr(el, selector.substring(1, selector.length - 1))
            }
            val lb = selector.indexOf('[')
            val tag = if (lb < 0) selector.lowercase() else selector.substring(0, lb).lowercase()
            if (el.tag != tag) return false
            if (lb < 0) return true
            return matchAttr(el, selector.substring(lb + 1, selector.length - 1))
        }
        private fun matchAttr(el: Element, expr: String): Boolean {
            val star = expr.indexOf("*=")
            if (star >= 0) {
                val name = expr.substring(0, star).lowercase()
                val value = expr.substring(star + 2).lowercase()
                val actual = el.attrs[name] ?: return false
                return actual.lowercase().contains(value)
            }
            return el.attrs.containsKey(expr.lowercase())
        }
    }
}

class Document : Element("document") {
    override fun outerHtml(): String {
        val sb = StringBuilder()
        for (child in children) {
            when (child) {
                is Element -> sb.append(child.outerHtml())
                is String -> sb.append(escapeText(child))
            }
        }
        return sb.toString()
    }
}

/** [case-glue] 极简 HTML 解析：标签/属性/文本节点，仅供本案夹具。 */
object HtmlParser {
    fun parse(html: String): Document {
        val doc = Document()
        val stack = ArrayDeque<Element>()
        stack.addLast(doc)
        var i = 0
        while (i < html.length) {
            val lt = html.indexOf('<', i)
            if (lt < 0) { appendText(stack.last(), html.substring(i)); break }
            if (lt > i) appendText(stack.last(), html.substring(i, lt))
            if (html.startsWith("<!--", lt)) {
                val end = html.indexOf("-->", lt + 4)
                i = if (end < 0) html.length else end + 3
                continue
            }
            val gt = html.indexOf('>', lt)
            if (gt < 0) { appendText(stack.last(), html.substring(lt)); break }
            val raw = html.substring(lt + 1, gt).trim()
            i = gt + 1
            if (raw.startsWith("/")) {
                val name = raw.substring(1).trim().lowercase()
                var hit = -1
                for (idx in stack.indices.reversed()) {
                    if (idx > 0 && stack[idx].tag == name) { hit = idx; break }
                }
                if (hit > 0) { while (stack.size > hit) stack.removeLast() }
                continue
            }
            val selfClose = raw.endsWith("/")
            val body = if (selfClose) raw.dropLast(1).trim() else raw
            var ne = 0
            while (ne < body.length && !body[ne].isWhitespace()) ne++
            val name = body.substring(0, ne).lowercase()
            if (name.isEmpty()) continue
            val el = Element(name)
            var j = ne
            while (j < body.length) {
                while (j < body.length && body[j].isWhitespace()) j++
                if (j >= body.length) break
                val start = j
                while (j < body.length && !body[j].isWhitespace() && body[j] != '=') j++
                val attrName = body.substring(start, j).lowercase()
                var value = ""
                while (j < body.length && body[j].isWhitespace()) j++
                if (j < body.length && body[j] == '=') {
                    j++
                    while (j < body.length && body[j].isWhitespace()) j++
                    if (j < body.length && (body[j] == '"' || body[j] == '\'')) {
                        val q = body[j]
                        j++
                        val vs = j
                        while (j < body.length && body[j] != q) j++
                        value = body.substring(vs, j)
                        if (j < body.length) j++
                    } else {
                        val vs = j
                        while (j < body.length && !body[j].isWhitespace()) j++
                        value = body.substring(vs, j)
                    }
                }
                if (attrName.isNotEmpty()) el.attrs[attrName] = value
            }
            el.parent = stack.last()
            stack.last().children.add(el)
            if (!selfClose && name !in Element.VOID_TAGS) stack.addLast(el)
        }
        return doc
    }

    private fun appendText(el: Element, text: String) {
        if (text.isEmpty()) return
        val last = el.children.lastOrNull()
        if (last is String) el.children[el.children.size - 1] = last + text else el.children.add(text)
    }
}
