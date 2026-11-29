package io.legado.app.help.readaloud.segment

import io.legado.app.domain.model.readaloud.CanonicalSpeechParagraph
import io.legado.app.domain.model.readaloud.ContentSplitPolicy
import io.legado.app.domain.model.settings.ReadAloudContentSplitMode
import io.legado.app.domain.model.readaloud.SpeechSegmentDraft

/**
 * readaloud-segmenter 切片的 golden harness —— 只产证据，不含被测逻辑。
 *
 * 输入全部由本文件钉死：输入段落文本、章节起点、划分策略都在这里写常量，
 * 不读设置、不读数据库、不取系统时间，因此同一输入跑多少次都逐字节一致。
 *
 * 每个 scenario 的每一行是一条 `{text}` 记录，形状与 verify-fidelity 默认契约一致：
 * [{scenario, pages:[{text}]}]。
 */
object Main {
    private val scenarios = LinkedHashMap<String, MutableList<String>>()

    private fun rec(scenario: String, row: String) {
        scenarios.getOrPut(scenario) { mutableListOf() }.add(row)
    }

    private fun esc(s: String): String {
        val b = StringBuilder()
        for (c in s) {
            when {
                c == '"' -> b.append("\\\"")
                c == '\\' -> b.append("\\\\")
                c == '\n' -> b.append("\\n")
                c == '\r' -> b.append("\\r")
                c == '\t' -> b.append("\\t")
                c.code < 0x20 || c.code == 0x7F -> b.append("\\u").append(c.code.toString(16).padStart(4, '0'))
                else -> b.append(c)
            }
        }
        return b.toString()
    }

    /** Kotlin Float 的百分比取整：两侧都用「乘 100 加 0.5 再截断」，避免依赖平台格式化。 */
    private fun pct(value: Float): Int = (value * 100f + 0.5f).toInt()

    private fun row(index: Int, d: SpeechSegmentDraft): String =
        "i=" + index +
            " p=" + d.paragraphIndex +
            " s=" + d.start +
            " e=" + d.end +
            " cp=" + d.chapterPosition +
            " role=" + d.roleType.storageValue +
            " src=" + d.source.storageValue +
            " conf=" + pct(d.confidence) +
            " emo=" + d.emotion +
            " t=[" + esc(d.text) + "]"

    private fun paragraphs(vararg texts: String, startPosition: Int = 0): List<CanonicalSpeechParagraph> {
        val list = ArrayList<CanonicalSpeechParagraph>()
        var position = startPosition
        texts.forEachIndexed { index, text ->
            list.add(CanonicalSpeechParagraph(index, text, position))
            position += text.length
        }
        return list
    }

    private fun run(
        scenario: String,
        label: String,
        paragraphs: List<CanonicalSpeechParagraph>,
        policy: ContentSplitPolicy?,
    ) {
        val segments = RuleBasedSpeechSegmenter.segment(paragraphs, policy)
        val policyLabel = if (policy == null) "<null>" else policy.identifier
        rec(scenario, "case=" + label + " in=" + paragraphs.size + " policy=" + policyLabel + " n=" + segments.size)
        segments.forEachIndexed { index, draft -> rec(scenario, row(index, draft)) }
    }

    private fun sentenceLevel(): ContentSplitPolicy = ContentSplitPolicy(
        mode = ReadAloudContentSplitMode.Symbols,
        symbols = setOf('。', '！', '？', '…'),
        allowRoleSplits = true,
    )

    private fun paragraphLevel(): ContentSplitPolicy = ContentSplitPolicy(
        mode = ReadAloudContentSplitMode.Paragraph,
        symbols = emptySet(),
        allowRoleSplits = false,
    )

    private fun pageLevel(): ContentSplitPolicy = ContentSplitPolicy(
        mode = ReadAloudContentSplitMode.Page,
        symbols = emptySet(),
        allowRoleSplits = false,
    )

    private fun render(): String {
        val sb = StringBuilder("[")
        var first = true
        for ((name, rows) in scenarios) {
            if (!first) sb.append(',')
            first = false
            sb.append("{\"scenario\":\"").append(esc(name)).append("\",\"pages\":[")
            var i = 0
            for (line in rows) {
                if (i > 0) sb.append(',')
                i++
                sb.append("{\"text\":\"").append(esc(line)).append("\"}")
            }
            sb.append("]}")
        }
        sb.append(']')
        return sb.toString()
    }

    @JvmStatic
    fun main(args: Array<String>) {
        // s01 空输入：段落为空直接返回空表
        run("s01_empty", "empty", emptyList(), null)
        // s02 纯旁白：无引号无冒号 → 单条 0.95 旁白
        run("s02_plain_narrator", "plain", paragraphs("他走了出去。"), null)
        // s03 引号台词：冒号提示语拆旁白 + 引号内台词按置信度 0.72
        run("s03_quoted_speech", "cue_and_quote", paragraphs("他说：“你好。”"), null)
        // s04 未闭合引号跨段续接：前段 0.68 角色，后段从闭引号起 0.68 同角色
        run("s04_open_quote_carry", "carry", paragraphs("他说：“我先走了", "。然后离开了。”"), null)
        // s05 心声提示语 → Thought 角色
        run("s05_thought", "thought_cue", paragraphs("他心想：‘这下完了。’"), null)
        // s06 英文撇号：don't 里的 ' 不算引号对
        run("s06_apostrophe", "apostrophe", paragraphs("\"don't stop,\" he said."), null)
        // s07 提示语过长（>24 字）：不切，整段旁白
        run("s07_long_cue", "long_cue", paragraphs("这是一个很长很长很长很长很长很长很长的句子而没有说：后面还有字"), null)
        // s08 半角冒号提示语
        run("s08_halfwidth_colon", "half_colon", paragraphs("他问道:走吗？"), null)
        // s09 相邻同角色同情绪片段合并（合并后 confidence 取小）
        run("s09_merge_adjacent", "merge", paragraphs("“好。”“走。”"), null)
        // s10 短引号（内文 <6 字且无句末标点）→ 判给旁白并与前段合并
        run("s10_short_quote", "short_quote", paragraphs("他说‘嗯’"), null)
        // s11 整段划分：段内不再拆角色，空段丢弃，每条 0.95 旁白
        run("s11_policy_paragraph", "paragraph_policy", paragraphs("他说：“你好。”", "", "另一段。"), paragraphLevel())
        // s12 整页划分：与整段同判据，只是 mode 不同
        run("s12_policy_page", "page_policy", paragraphs("他说：“你好。”"), pageLevel())
        // s13 章节坐标：chapterPosition 非零时 cp = chapterPosition + start
        run("s13_chapter_offset", "offset", paragraphs("第一段。", "第二段。", startPosition = 1000), null)
        // s14 多种引号对：全角弯引号 / 「」/『』
        run("s14_quote_kinds", "kinds", paragraphs("他说“甲”，她道「乙」，他喊『丙』。"), null)
        // s15 冒号在段首（提示语为空）：不切，整段旁白
        run("s15_empty_cue", "empty_cue", paragraphs("：开头就是冒号"), null)
        // s16 句级策略显式传入：与 null 同口径（allowRoleSplits=true）
        run("s16_sentence_policy", "sentence_policy", paragraphs("他说：“你好。”"), sentenceLevel())
        println(render())
    }
}
