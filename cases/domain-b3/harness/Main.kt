package io.legado.app.domain.gateway

import io.legado.app.domain.model.BookDictionary
import io.legado.app.domain.model.DictPair

/**
 * domain 批 3 的 JVM golden harness（只产证据，不含被测逻辑）。
 *
 * 8 个目标是纯接口声明（无方法体），可比对的声明面是：
 *   1) 每个接口的成员名（方法 + 属性 getter）集合，经 Java 反射取 declaredMethods；
 *   2) 每个成员的参数个数（suspend 的 Continuation 不计入，默认参数生成的 $default 合成方法剔除）；
 *   3) 随本批归位的 BookDictionary：字段、默认 pairs 与 copy 语义。
 * 真实实现（Room/文件/网络/AppModule 装配）不在证据范围（见 README 证据边界）。
 */
object Main {
    private val scenarios = LinkedHashMap<String, MutableList<String>>()

    private val Q: Char = 0x22.toChar()
    private val BQ: Char = 0x5C.toChar()

    private fun rec(scenario: String, row: String) {
        scenarios.getOrPut(scenario) { mutableListOf() }.add(row)
    }

    private fun esc(s: String): String {
        val out = StringBuilder()
        for (c in s) {
            val code = c.code
            if (code == 0x22) {
                out.append(BQ).append(Q)
            } else if (code == 0x5C) {
                out.append(BQ).append(BQ)
            } else if (code < 0x20) {
                out.append(BQ).append('u').append("%04x".format(code))
            } else {
                out.append(c)
            }
        }
        return out.toString()
    }

    private fun quote(s: String): String = Q + s + Q

    private fun render(): String {
        val sb = StringBuilder("[")
        var first = true
        for ((name, rows) in scenarios) {
            if (!first) sb.append(',')
            first = false
            sb.append('{').append(quote("scenario")).append(':').append(quote(esc(name)))
            sb.append(',').append(quote("pages")).append(':').append('[')
            rows.forEachIndexed { i, row ->
                if (i > 0) sb.append(',')
                sb.append('{').append(quote("text")).append(':').append(quote(esc(row))).append('}')
            }
            sb.append(']').append('}')
        }
        sb.append(']')
        return sb.toString()
    }

    private class Member(val name: String, val arity: Int)

    private fun declaredMembers(cls: Class<*>): List<Member> {
        val out = mutableListOf<Member>()
        for (m in cls.declaredMethods) {
            if (m.isSynthetic || m.isBridge) continue
            if (m.name.contains('$')) continue
            val params = m.parameterTypes
            var count = params.size
            if (count > 0 && params[count - 1].name == "kotlin.coroutines.Continuation") count -= 1
            out.add(Member(m.name, count))
        }
        out.sortBy { it.name }
        return out
    }

    private fun report(scenario: String, simpleName: String, cls: Class<*>) {
        val members = declaredMembers(cls)
        rec(scenario, simpleName + ".members=" + members.joinToString(",") { it.name + ":" + it.arity })
        rec(scenario, simpleName + ".count=" + members.size)
    }

    private fun pairText(pairs: List<DictPair>): String =
        pairs.joinToString(",") { it.original + "->" + it.translation }

    @JvmStatic
    fun main(args: Array<String>) {
        report("s01_book_search_gateway", "BookSearchGateway", BookSearchGateway::class.java)
        report("s02_chapter_speech_gateway", "ChapterSpeechGateway", ChapterSpeechGateway::class.java)
        report("s03_dictionary_gateway", "DictionaryGateway", DictionaryGateway::class.java)
        report("s04_explore_books_gateway", "ExploreBooksGateway", ExploreBooksGateway::class.java)
        report("s05_manga_reader_session_factory", "MangaReaderSessionFactory", MangaReaderSessionFactory::class.java)
        report("s06_read_aloud_voice_gateway", "ReadAloudVoiceGateway", ReadAloudVoiceGateway::class.java)
        report("s07_webdav_backup_gateway", "WebDavBackupGateway", WebDavBackupGateway::class.java)
        report("s08_translation_cache_gateway", "TranslationCacheGateway", TranslationCacheGateway::class.java)

        val defaults = BookDictionary("u0")
        rec("s09_book_dictionary", "defaults=" + defaults.bookUrl + "|" + defaults.pairs.size)
        val dict = BookDictionary("u1", listOf(DictPair("a", "甲"), DictPair("b", "乙")), 123L)
        rec("s09_book_dictionary", "fields=" + dict.bookUrl + "|" + pairText(dict.pairs) + "|" + dict.updatedAt)
        val copied = dict.copy(pairs = listOf(DictPair("c", "丙")), updatedAt = 456L)
        rec("s09_book_dictionary", "copy=" + copied.bookUrl + "|" + pairText(copied.pairs) + "|" + copied.updatedAt)
        rec("s09_book_dictionary", "originalAfterCopy=" + dict.pairs.size + "|" + dict.updatedAt)

        print(render())
    }
}
