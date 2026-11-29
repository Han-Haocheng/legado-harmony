package io.legado.app.domain.usecase

import io.legado.app.data.entities.BookMarking
import io.legado.app.domain.gateway.BookMarkingGateway
import io.legado.app.domain.model.TextProcessAnchor
import io.legado.app.domain.model.TextProcessStyle
import io.legado.app.utils.GSON
import io.legado.app.utils.MD5Utils
import io.legado.app.utils.fromJsonObject
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.FlowCollector
import kotlinx.coroutines.runBlockingStub

/**
 * golden harness for SaveMarkingUseCase（14 场景）。
 *
 * 只输出稳定事实：不打印 createdAt/updatedAt 的绝对毫秒值（那是真实时钟），只打印它们之间的关系；
 * 不打印新增标记的 uuid 原值，只打印长度/形状/版本位与「两次新增长度相同但值不同」。
 */
object Main {
    private val scenarios = LinkedHashMap<String, MutableList<String>>()

    private fun rec(scenario: String, s: String) {
        scenarios.getOrPut(scenario) { mutableListOf() }.add(s)
    }

    private fun esc(s: String): String {
        val b = StringBuilder()
        for (c in s) {
            when (c) {
                '"' -> b.append("\\\"")
                '\\' -> b.append("\\\\")
                '\n' -> b.append("\\n")
                '\r' -> b.append("\\r")
                '\t' -> b.append("\\t")
                else -> if (c.code < 0x20) b.append("\\u%04x".format(c.code)) else b.append(c)
            }
        }
        return b.toString()
    }

    private fun render(): String {
        val sb = StringBuilder("[")
        var first = true
        for ((name, rows) in scenarios) {
            if (!first) sb.append(',')
            first = false
            sb.append("{\"scenario\":\"").append(esc(name)).append("\",\"pages\":[")
            rows.forEachIndexed { i, row ->
                if (i > 0) sb.append(',')
                sb.append("{\"text\":\"").append(esc(row)).append("\"}")
            }
            sb.append("]}")
        }
        sb.append(']')
        return sb.toString()
    }

    /** BookMarkingGateway 的内存替身：只实现本切片消费到的读/写语义，另记调用流水供断言。 */
    private class MemoryGateway : BookMarkingGateway {
        val marks = mutableListOf<BookMarking>()
        val calls = mutableListOf<String>()
        val bookQueries = mutableListOf<String>()

        override fun flowAll(): Flow<List<BookMarking>> = snapshot(marks)

        override fun flowByBook(bookName: String, bookAuthor: String): Flow<List<BookMarking>> =
            snapshot(marks.filter { it.bookName == bookName && it.bookAuthor == bookAuthor })

        override suspend fun getByBook(
            bookName: String,
            bookAuthor: String,
            chapterIndex: Int?,
        ): List<BookMarking> {
            calls.add("getByBook")
            bookQueries.add(bookName + "|" + bookAuthor + "|" + (chapterIndex?.toString() ?: "null"))
            return marks.filter {
                it.bookName == bookName && it.bookAuthor == bookAuthor &&
                    (chapterIndex == null || it.chapterIndex == chapterIndex)
            }
        }

        override suspend fun getById(id: String): BookMarking? {
            calls.add("getById:" + mask(id))
            return marks.firstOrNull { it.id == id }
        }

        override suspend fun upsert(bookMarking: BookMarking) {
            calls.add("upsert:" + mask(bookMarking.id))
            val index = marks.indexOfFirst { it.id == bookMarking.id }
            if (index >= 0) {
                marks[index] = bookMarking
            } else {
                marks.add(bookMarking)
            }
        }

        override suspend fun setEnabled(id: String, enabled: Boolean) {
            calls.add("setEnabled:" + mask(id) + ":" + enabled)
        }

        override suspend fun delete(id: String) {
            calls.add("delete:" + mask(id))
            marks.removeAll { it.id == id }
        }

        /** 调用流水里的 id 做遮蔽：新增标记的 uuid 是随机的，原值会让 golden 两次运行不一致。 */
        private fun mask(id: String): String = if (UUID_RE.matches(id)) "uuid" else id

        private fun snapshot(source: List<BookMarking>): Flow<List<BookMarking>> =
            object : Flow<List<BookMarking>> {
                override suspend fun collect(collector: FlowCollector<List<BookMarking>>) {
                    collector.emit(source.toList())
                }
            }
    }

    private val UUID_RE =
        Regex("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$")

    private fun style(
        underlineMode: Int = 0,
        underlineColor: Int? = null,
        bgColor: Int? = null,
        textColor: Int? = null,
        underlineWidth: Float = 1f,
        underlineOffset: Float = 2f,
        underlineSvgPath: String? = null,
    ): TextProcessStyle = TextProcessStyle(
        textColor = textColor,
        bgColor = bgColor,
        underlineMode = underlineMode,
        underlineColor = underlineColor,
        underlineWidth = underlineWidth,
        underlineOffset = underlineOffset,
        underlineSvgPath = underlineSvgPath,
    )

    private fun markLine(m: BookMarking): String =
        "url=" + m.bookUrl + "|name=" + m.bookName + "|author=" + m.bookAuthor +
            "|ci=" + (m.chapterIndex?.toString() ?: "null") +
            "|cn=" + m.chapterName + "|note=" + m.note + "|en=" + m.enabled +
            "|anchor=" + m.anchorJson + "|style=" + m.styleJson

    private fun idLine(m: BookMarking): String =
        "idLen=" + m.id.length + "|idShape=" + UUID_RE.matches(m.id) +
            "|idVersion=" + (if (m.id.length == 36) m.id[14].toString() else "-")

    private fun timeLine(m: BookMarking): String =
        "createdEqUpdated=" + (m.createdAt == m.updatedAt) +
            "|updatedGteCreated=" + (m.updatedAt >= m.createdAt)

    private fun seed(
        id: String,
        bookUrl: String,
        bookName: String,
        bookAuthor: String,
        chapterIndex: Int,
        chapterPosition: Int?,
        selectedText: String,
        chapterName: String,
        note: String,
        style: TextProcessStyle,
        enabled: Boolean = true,
        createdAt: Long = 1000L,
        rawAnchorJson: String? = null,
    ): BookMarking {
        val anchor = TextProcessAnchor(
            chapterIndex = chapterIndex,
            chapterPosition = chapterPosition,
            selectedText = selectedText,
            contextBefore = "",
            contextAfter = "",
            normalizedTextHash = MD5Utils.md5Encode(selectedText),
        )
        return BookMarking(
            id = id,
            bookUrl = bookUrl,
            bookName = bookName,
            bookAuthor = bookAuthor,
            chapterIndex = chapterIndex,
            anchorJson = rawAnchorJson ?: GSON.toJson(anchor),
            styleJson = GSON.toJson(style),
            note = note,
            chapterName = chapterName,
            enabled = enabled,
            createdAt = createdAt,
            updatedAt = createdAt,
        )
    }

    private fun anchorOf(mark: BookMarking): TextProcessAnchor? =
        GSON.fromJsonObject<TextProcessAnchor>(mark.anchorJson).getOrNull()

    @JvmStatic
    fun main(args: Array<String>) {
        // s1 新增：空白归一化 + anchor/style JSON 形状 + id 形状
        run {
            val gw = MemoryGateway()
            val uc = SaveMarkingUseCase(gw)
            val mark = runBlockingStub {
                uc.save(
                    bookName = "Book One",
                    bookAuthor = "Author A",
                    bookUrl = "src-1",
                    chapterIndex = 1,
                    chapterPosition = 10,
                    selectedText = "  Hello World  ",
                    style = style(),
                    chapterName = "第一章",
                    note = "备注一",
                    contextBefore = "前文",
                    contextAfter = "后文",
                )
            }
            rec("s1_save_new", markLine(mark))
            rec("s1_save_new", "id=" + idLine(mark))
            rec("s1_save_new", "time=" + timeLine(mark))
            rec("s1_save_new", "normalized=" + (anchorOf(mark)?.selectedText ?: "null"))
            rec("s1_save_new", "calls=" + gw.calls.joinToString(",") + "|stored=" + gw.marks.size)
        }

        // s2 同锚点已存在：原地更新（保 id 与 createdAt，刷新 style/anchor/note/bookUrl/enabled）
        run {
            val gw = MemoryGateway()
            gw.marks.add(
                seed(
                    id = "seed-1", bookUrl = "old-src", bookName = "Book One", bookAuthor = "Author A",
                    chapterIndex = 1, chapterPosition = 10, selectedText = "Hello World",
                    chapterName = "旧章", note = "旧备注", style = style(underlineMode = 1, underlineColor = 0xFF0000FF.toInt()),
                    enabled = false,
                ),
            )
            val uc = SaveMarkingUseCase(gw)
            val mark = runBlockingStub {
                uc.save(
                    bookName = "Book One",
                    bookAuthor = "Author A",
                    bookUrl = "new-src",
                    chapterIndex = 1,
                    chapterPosition = 10,
                    selectedText = " Hello World ",
                    style = style(underlineMode = 3, underlineColor = 0xFFFF0000.toInt()),
                    chapterName = "",
                    note = "新备注",
                    contextBefore = "新前文",
                    contextAfter = "",
                )
            }
            rec("s2_update_existing", markLine(mark))
            rec("s2_update_existing", "id=" + mark.id + "|createdAt=" + mark.createdAt + "|updatedGtCreated=" + (mark.updatedAt > mark.createdAt))
            rec("s2_update_existing", "calls=" + gw.calls.joinToString(",") + "|stored=" + gw.marks.size)
            rec("s2_update_existing", "storedId=" + (gw.marks.firstOrNull()?.id ?: "null"))
        }

        // s3 传了 chapterName 就用传入值（ifBlank 的另一分支）
        run {
            val gw = MemoryGateway()
            gw.marks.add(
                seed(
                    id = "seed-2", bookUrl = "s", bookName = "B", bookAuthor = "A",
                    chapterIndex = 2, chapterPosition = 5, selectedText = "Hello World",
                    chapterName = "旧章", note = "", style = style(),
                ),
            )
            val uc = SaveMarkingUseCase(gw)
            val mark = runBlockingStub {
                uc.save("B", "A", "s", 2, 5, "Hello World", style(), chapterName = "新章")
            }
            rec("s3_chapter_name_given", "cn=" + mark.chapterName + "|id=" + mark.id + "|stored=" + gw.marks.size)
        }

        // s4 选中文本归一化后为空白：require 抛 IllegalArgumentException
        run {
            val gw = MemoryGateway()
            val uc = SaveMarkingUseCase(gw)
            var text = "no-throw"
            try {
                runBlockingStub { uc.save("B", "A", "u", 1, 2, "  \t \n  ", style()) }
            } catch (e: IllegalArgumentException) {
                text = "IllegalArgumentException|msg=" + (e.message ?: "null")
            }
            rec("s4_require_blank", "ex=" + text)
            rec("s4_require_blank", "calls=" + gw.calls.joinToString(",") + "|stored=" + gw.marks.size)
        }

        // s5 归一化细节：行内制表符保留、行首尾空白与全角空格剥离、换行保留
        run {
            val gw = MemoryGateway()
            val uc = SaveMarkingUseCase(gw)
            val mark = runBlockingStub {
                uc.save("B", "A", "u", 1, 3, " a\tb \n c\u3000d ", style())
            }
            rec("s5_normalize", "normalized=" + (anchorOf(mark)?.selectedText ?: "null").replace("\n", "<LF>").replace("\t", "<TAB>"))
            rec("s5_normalize", markLine(mark))
        }

        // s6 按锚点命中：文本按归一化比较，chapterIndex 透传给 getByBook
        run {
            val gw = MemoryGateway()
            gw.marks.add(
                seed(
                    id = "seed-a", bookUrl = "s", bookName = "B", bookAuthor = "A",
                    chapterIndex = 1, chapterPosition = 10, selectedText = "Hello World",
                    chapterName = "c", note = "", style = style(),
                ),
            )
            val uc = SaveMarkingUseCase(gw)
            val hit = runBlockingStub { uc.find("B", "A", 1, 10, "\t Hello World\u3000") }
            rec("s6_find_hit", "id=" + (hit?.id ?: "null"))
            rec("s6_find_hit", "anchor=" + (hit?.anchorJson ?: "null"))
            rec("s6_find_hit", "queries=" + gw.bookQueries.joinToString(","))
        }

        // s7 位置或章节不同：不命中，且 chapterIndex 参与 gateway 查询
        run {
            val gw = MemoryGateway()
            gw.marks.add(
                seed(
                    id = "seed-b", bookUrl = "s", bookName = "B", bookAuthor = "A",
                    chapterIndex = 1, chapterPosition = 10, selectedText = "Hello World",
                    chapterName = "c", note = "", style = style(),
                ),
            )
            val uc = SaveMarkingUseCase(gw)
            val byPosition = runBlockingStub { uc.find("B", "A", 1, 11, "Hello World") }
            val byChapter = runBlockingStub { uc.find("B", "A", 2, 10, "Hello World") }
            rec("s7_find_miss", "byPosition=" + (byPosition?.id ?: "null"))
            rec("s7_find_miss", "byChapter=" + (byChapter?.id ?: "null"))
            rec("s7_find_miss", "queries=" + gw.bookQueries.joinToString(","))
        }

        // s8 anchorJson 不可解析或缺字段：anchor() 返回 null → 跳过该行，不抛异常
        run {
            val gw = MemoryGateway()
            gw.marks.add(
                seed(
                    id = "seed-broken", bookUrl = "s", bookName = "B", bookAuthor = "A",
                    chapterIndex = 1, chapterPosition = 10, selectedText = "Hello World",
                    chapterName = "c", note = "", style = style(),
                    rawAnchorJson = "not-a-json",
                ),
            )
            gw.marks.add(
                seed(
                    id = "seed-empty", bookUrl = "s", bookName = "B", bookAuthor = "A",
                    chapterIndex = 1, chapterPosition = 10, selectedText = "Hello World",
                    chapterName = "c", note = "", style = style(),
                    rawAnchorJson = "{}",
                ),
            )
            val uc = SaveMarkingUseCase(gw)
            val hit = runBlockingStub { uc.find("B", "A", 1, 10, "Hello World") }
            rec("s8_broken_anchor", "id=" + (hit?.id ?: "null"))
            rec("s8_broken_anchor", "stored=" + gw.marks.size)
        }

        // s9 findById：命中返还原对象，缺失返回 null
        run {
            val gw = MemoryGateway()
            gw.marks.add(
                seed(
                    id = "seed-c", bookUrl = "u-9", bookName = "B", bookAuthor = "A",
                    chapterIndex = 1, chapterPosition = 1, selectedText = "x",
                    chapterName = "c", note = "n", style = style(),
                ),
            )
            val uc = SaveMarkingUseCase(gw)
            val hit = runBlockingStub { uc.findById("seed-c") }
            val miss = runBlockingStub { uc.findById("no-such-id") }
            rec("s9_find_by_id", "hit=" + (hit?.let { it.id + "|" + it.bookUrl } ?: "null"))
            rec("s9_find_by_id", "miss=" + (miss?.id ?: "null"))
            rec("s9_find_by_id", "calls=" + gw.calls.joinToString(","))
        }

        // s10 delete：直转 gateway.delete，不做额外校验
        run {
            val gw = MemoryGateway()
            gw.marks.add(
                seed(
                    id = "seed-d", bookUrl = "s", bookName = "B", bookAuthor = "A",
                    chapterIndex = 1, chapterPosition = 1, selectedText = "x",
                    chapterName = "c", note = "", style = style(),
                ),
            )
            val uc = SaveMarkingUseCase(gw)
            runBlockingStub { uc.delete("seed-d") }
            rec("s10_delete", "stored=" + gw.marks.size + "|calls=" + gw.calls.joinToString(","))
        }

        // s11 MD5 向量：UTF-8 字节 → 小写十六进制（normalizedTextHash 的算法本体）
        rec("s11_md5_vectors", "empty=" + MD5Utils.md5Encode(""))
        rec("s11_md5_vectors", "abc=" + MD5Utils.md5Encode("abc"))
        rec("s11_md5_vectors", "cn=" + MD5Utils.md5Encode("中文标记"))
        rec("s11_md5_vectors", "ws=" + MD5Utils.md5Encode("a\tb\nc"))

        // s12 styleJson：null 字段省略、整数/浮点原样、svg 路径转义
        run {
            val variants = listOf(
                "solid" to style(underlineMode = 1, underlineColor = 0xFF63C37D.toInt()),
                "wave" to style(underlineMode = 3, underlineColor = 0xFF00FF00.toInt(), underlineWidth = 1.5f, underlineOffset = 3.25f),
                "bg" to style(bgColor = 0x3363C37D),
                "text" to style(textColor = 0xFF112233.toInt()),
                "svg" to style(underlineMode = 2, underlineSvgPath = "M0 0 L10 10", underlineWidth = 2f),
                "defaults" to style(),
            )
            variants.forEachIndexed { index, pair ->
                val gw = MemoryGateway()
                val uc = SaveMarkingUseCase(gw)
                val mark = runBlockingStub {
                    uc.save("B", "A", "u", 1, 100 + index, "text-" + index, pair.second)
                }
                rec("s12_style_json", pair.first + "=" + mark.styleJson)
            }
        }

        // s13 同锚点连续两次保存（双击去重）：第二次是更新，不新增行
        run {
            val gw = MemoryGateway()
            val uc = SaveMarkingUseCase(gw)
            val first = runBlockingStub { uc.save("B", "A", "u", 1, 10, "Hello World", style(), note = "first") }
            val second = runBlockingStub {
                uc.save("B", "A", "u", 1, 10, "Hello World", style(underlineMode = 1, underlineColor = 0xFF00FF00.toInt()), note = "second")
            }
            rec("s13_double_save", "stored=" + gw.marks.size + "|sameId=" + (first.id == second.id) + "|idLen=" + second.id.length)
            rec("s13_double_save", markLine(second))
            rec("s13_double_save", "calls=" + gw.calls.joinToString(","))
            rec("s13_double_save", "createdAtPreserved=" + (first.createdAt == second.createdAt))
        }

        // s14 作者不同不算同锚点：新增第二行
        run {
            val gw = MemoryGateway()
            gw.marks.add(
                seed(
                    id = "seed-e", bookUrl = "s", bookName = "B", bookAuthor = "Author A",
                    chapterIndex = 1, chapterPosition = 10, selectedText = "Hello World",
                    chapterName = "c", note = "", style = style(),
                ),
            )
            val uc = SaveMarkingUseCase(gw)
            val mark = runBlockingStub { uc.save("B", "Author B", "s", 1, 10, "Hello World", style()) }
            rec("s14_author_isolation", "stored=" + gw.marks.size + "|newId=" + (mark.id != "seed-e") + "|author=" + mark.bookAuthor)
            rec("s14_author_isolation", "queries=" + gw.bookQueries.joinToString(","))
        }

        println(render())
    }
}
