package io.legado.app.domain.model

/** ContentChunker.chunk 的基准生成器 */
object Main {

    private fun esc(s: String): String {
        val sb = StringBuilder("\"")
        for (c in s) {
            when (c) {
                '\\' -> sb.append("\\\\")
                '"' -> sb.append("\\\"")
                '\n' -> sb.append("\\n")
                '\r' -> sb.append("\\r")
                '\t' -> sb.append("\\t")
                else -> if (c < ' ') sb.append("\\u%04x".format(c.code)) else sb.append(c)
            }
        }
        return sb.append("\"").toString()
    }

    /** 把分块结果拼成一行可比较文本：每块用 | 分隔，块内换行用 \n */
    private fun render(chunks: List<TextChunk>): String {
        return chunks.joinToString("|") { it.content }
    }

    private fun emit(out: StringBuilder, name: String, text: String, maxChars: Int) {
        val chunks = ContentChunker.chunk(text, maxChars)
        out.append("{\"scenario\":").append(esc(name))
            .append(",\"pages\":[{\"text\":").append(esc(render(chunks))).append("}]}")
    }

    @JvmStatic
    fun main(args: Array<String>) {
        val out = StringBuilder("[")
        emit(out, "c1_empty", "", 3000); out.append(",")
        emit(out, "c2_short", "一段很短的正文。", 3000); out.append(",")
        emit(out, "c3_paragraphs", "第一段。\n\n第二段。\n\n第三段。", 3000); out.append(",")
        emit(out, "c4_crlf", "第一段。\r\n\r\n第二段。", 3000); out.append(",")
        emit(out, "c5_sentences", "第一句。第二句！第三句？第四句。", 12); out.append(",")
        emit(out, "c6_long", "这是一个很长的段落。".repeat(40), 100); out.append(",")
        emit(out, "c7_blank_lines", "\n\n\n", 3000); out.append(",")
        emit(out, "c8_mixed", "段落一。\n\n段落二很长很长很长很长很长很长。\n\n段落三。", 20)
        out.append("]")
        println(out)
    }
}