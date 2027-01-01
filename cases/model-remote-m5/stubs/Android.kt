package android.net

import java.io.ByteArrayOutputStream

class Uri private constructor(private val raw: String) {
    val path: String?
        get() {
            val s = raw
            val schemeEnd = s.indexOf("://")
            if (schemeEnd < 0) return s
            val afterScheme = s.substring(schemeEnd + 3)
            val slash = afterScheme.indexOf("/")
            if (slash < 0) return null
            return afterScheme.substring(slash)
        }
    override fun toString(): String = raw
    companion object {
        fun parse(uriString: String): Uri = Uri(uriString)
        private fun hex(c: Char): Int = when (c) {
            in '0'..'9' -> c - '0'
            in 'a'..'f' -> c - 'a' + 10
            in 'A'..'F' -> c - 'A' + 10
            else -> -1
        }
        private fun decodeSegment(s: String): String {
            val bytes = ByteArrayOutputStream()
            val literal = StringBuilder()
            var i = 0
            var changed = false
            while (i < s.length) {
                val c = s[i]
                if (c == '%' && i + 2 < s.length) {
                    val hi = hex(s[i + 1]); val lo = hex(s[i + 2])
                    if (hi >= 0 && lo >= 0) {
                        val seg = ByteArrayOutputStream()
                        var j = i
                        while (j + 2 < s.length && s[j] == '%') {
                            val h2 = hex(s[j + 1]); val l2 = hex(s[j + 2])
                            if (h2 < 0 || l2 < 0) break
                            seg.write(h2 * 16 + l2)
                            j += 3
                        }
                        literal.append(String(seg.toByteArray(), Charsets.UTF_8))
                        i = j
                        changed = true
                        continue
                    }
                }
                literal.append(c)
                i++
            }
            return literal.toString()
        }
        fun decode(s: String): String {
            return decodeSegment(s)
        }
    }
}
