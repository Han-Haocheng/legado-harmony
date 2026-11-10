package probe

import io.legado.app.domain.model.ContentChunker
import io.legado.app.domain.model.TextChunk
import java.io.File
import java.util.Base64

/**
 * 差分探针（Kotlin 侧）：读 corpus.txt，输出 "case<TAB>render 的 UTF-16 code unit<TAB>merge 的 UTF-16 code unit"。
 * 刻意不用 UTF-8 输出：切分超长句时会产生孤立代理项，Java 的 UTF-8 编码器把它写成 '?'，
 * 而 Node 写成 U+FFFD —— 那是探针的编码差异，不是分块逻辑差异。code unit 序列是无损的。
 */
object DiffProbe {

    private fun render(chunks: List<TextChunk>): String =
        chunks.joinToString("|") { it.content }

    private fun units(s: String): String =
        s.map { it.code.toString() }.joinToString(",")

    @JvmStatic
    fun main(args: Array<String>) {
        val lines = File(args[0]).readLines()
        val out = StringBuilder()
        var i = 0
        for (line in lines) {
            if (line.isEmpty()) continue
            val tab = line.indexOf('\t')
            val maxChars = line.substring(0, tab).toInt()
            val text = String(Base64.getDecoder().decode(line.substring(tab + 1)), Charsets.UTF_8)
            val chunks = ContentChunker.chunk(text, maxChars)
            out.append(i).append('\t').append(units(render(chunks)))
                .append('\t').append(units(ContentChunker.merge(chunks))).append('\n')
            i++
        }
        print(out)
    }
}
