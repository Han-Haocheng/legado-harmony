package io.legado.app.help.readaloud.resolve

import io.legado.app.domain.model.readaloud.CanonicalSpeechParagraph
import io.legado.app.domain.model.readaloud.ChapterSpeechSegment
import io.legado.app.domain.model.readaloud.SpeakerCharacter
import io.legado.app.domain.model.readaloud.SpeechResolutionSource
import io.legado.app.domain.model.readaloud.SpeechRoleType

/**
 * local-character-resolver 切片的 golden harness —— 只产证据，不含被测逻辑。
 *
 * 段落文本、片段区间、角色表全部写死在这里：不读数据库、不取系统时间、不生成随机 id，
 * 因此同一输入跑多少次都逐字节一致。
 *
 * 每个 scenario 的每一行是一条 \`{text}\` 记录，形状与 verify-fidelity 默认契约一致。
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

    private fun pct(value: Float): Int = (value * 100f + 0.5f).toInt()

    private fun segment(
        id: String,
        paragraphIndex: Int,
        start: Int,
        end: Int,
        chapterPosition: Int,
        text: String,
        roleType: SpeechRoleType,
        characterId: String? = null,
        characterName: String = "",
        confidence: Float = 0f,
        userLocked: Boolean = false,
    ): ChapterSpeechSegment = ChapterSpeechSegment(
        id = id,
        analysisId = "analysis-1",
        bookUrl = "book://fixture",
        chapterIndex = 0,
        paragraphIndex = paragraphIndex,
        start = start,
        end = end,
        chapterPosition = chapterPosition,
        text = text,
        roleType = roleType,
        characterId = characterId,
        characterName = characterName,
        emotion = "",
        voiceEffect = "",
        confidence = confidence,
        source = SpeechResolutionSource.Rule,
        userLocked = userLocked,
        createdAt = 0L,
        updatedAt = 0L,
    )

    private fun character(id: String, name: String, vararg aliases: String): SpeakerCharacter =
        SpeakerCharacter(
            id = id,
            name = name,
            aliases = aliases.toList(),
            role = "",
            voiceGender = "unknown",
            voiceAgeBand = "unknown",
            updatedAt = 0L,
        )

    private fun paragraph(index: Int, text: String, chapterPosition: Int): CanonicalSpeechParagraph =
        CanonicalSpeechParagraph(index, text, chapterPosition)

    private fun run(
        scenario: String,
        label: String,
        paragraphs: List<CanonicalSpeechParagraph>,
        segments: List<ChapterSpeechSegment>,
        characters: List<SpeakerCharacter>,
    ) {
        val resolved = LocalCharacterSpeakerResolver.resolve(paragraphs, segments, characters)
        rec(
            scenario,
            "case=" + label + " in=" + segments.size + " chars=" + characters.size + " n=" + resolved.size,
        )
        resolved.forEachIndexed { index, item ->
            rec(
                scenario,
                "i=" + index + " id=" + item.id +
                    " p=" + item.paragraphIndex +
                    " s=" + item.start +
                    " e=" + item.end +
                    " role=" + item.roleType.storageValue +
                    " chId=" + (item.characterId ?: "<null>") +
                    " chName=[" + esc(item.characterName) + "]" +
                    " conf=" + pct(item.confidence) +
                    " src=" + item.source.storageValue +
                    " locked=" + (if (item.userLocked) "1" else "0") +
                    " text=[" + esc(item.text) + "]",
            )
        }
    }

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
        val zhang = character("c1", "张三")
        val li = character("c2", "李四", "“四哥”")

        // s01 片段为空：直接原样返回空表
        run(
            "s01_empty_segments", "empty_segments",
            listOf(paragraph(0, "张三：“你好。”", 0)),
            emptyList(),
            listOf(zhang),
        )
        // s02 角色表为空：认不出人，原样返回
        val p0 = paragraph(0, "张三：“你好。”", 0)
        run(
            "s02_empty_characters", "empty_characters",
            listOf(p0),
            listOf(segment("s1", 0, 3, 8, 3, "“你好。”", SpeechRoleType.Character)),
            emptyList(),
        )
        // s03 冒号提示语在前：张三： 命中 beforeSpeechRegex
        run(
            "s03_before_colon", "before_colon",
            listOf(p0),
            listOf(segment("s1", 0, 3, 8, 3, "“你好。”", SpeechRoleType.Character)),
            listOf(zhang),
        )
        // s04 说话动词 + 逗号在前：张三说道， 命中 beforeVerbRegex
        val p1 = paragraph(0, "张三说道，走了。", 0)
        run(
            "s04_before_verb", "before_verb",
            listOf(p1),
            listOf(segment("s1", 0, 5, 8, 5, "走了。", SpeechRoleType.Character)),
            listOf(zhang),
        )
        // s05 心声片段：只有心声动词算数
        val p2 = paragraph(0, "张三心想，后面什么都没有。", 0)
        run(
            "s05_thought", "thought",
            listOf(p2),
            listOf(segment("s1", 0, 6, 11, 6, "后面什么都没", SpeechRoleType.Thought)),
            listOf(zhang),
        )
        // s06 后置提示语：闭引号后接 张三说道，命中 afterRegex
        val p3 = paragraph(0, "“你好。”张三说道", 0)
        run(
            "s06_after", "after",
            listOf(p3),
            listOf(segment("s1", 0, 0, 6, 0, "“你好。”", SpeechRoleType.Character)),
            listOf(zhang),
        )
        // s07 同名候选人两人：distinctBy(id) 后 take(2) 有两条 → singleOrNull 为 null，不改
        run(
            "s07_ambiguous", "ambiguous",
            listOf(p0),
            listOf(segment("s1", 0, 3, 8, 3, "“你好。”", SpeechRoleType.Character)),
            listOf(zhang, character("c9", "张三")),
        )
        // s08 用户锁定：不参与本地解析
        run(
            "s08_user_locked", "user_locked",
            listOf(p0),
            listOf(segment("s1", 0, 3, 8, 3, "“你好。”", SpeechRoleType.Character, userLocked = true)),
            listOf(zhang),
        )
        // s09 已有角色：不再覆盖
        run(
            "s09_has_character", "has_character",
            listOf(p0),
            listOf(
                segment(
                    "s1", 0, 3, 8, 3, "“你好。”", SpeechRoleType.Character,
                    characterId = "c2", characterName = "李四", confidence = 0.8f,
                ),
            ),
            listOf(zhang),
        )
        // s10 旁白片段：角色类型不是说话/心声，不参与解析
        run(
            "s10_narrator", "narrator",
            listOf(p0),
            listOf(segment("s1", 0, 3, 8, 3, "“你好。”", SpeechRoleType.Narrator)),
            listOf(zhang),
        )
        // s11 段落缺失：paragraphIndex 在段落表里找不到，不改
        run(
            "s11_missing_paragraph", "missing_paragraph",
            listOf(p0),
            listOf(segment("s1", 7, 3, 8, 3, "“你好。”", SpeechRoleType.Character)),
            listOf(zhang),
        )
        // s12 别名归一化：别名“四哥”（带引号）归一后命中
        val p4 = paragraph(0, "四哥：来了。", 0)
        run(
            "s12_alias_normalized", "alias_normalized",
            listOf(p4),
            listOf(segment("s1", 0, 3, 6, 3, "来了。", SpeechRoleType.Character)),
            listOf(li, zhang),
        )
        // s13 别名前有字母：老张三 的「张三」不算提示语（负向断言 (?<![\p{L}\p{N}_])）
        val p5 = paragraph(0, "老张三：来了。", 0)
        run(
            "s13_negative_prefix", "negative_prefix",
            listOf(p5),
            listOf(segment("s1", 0, 4, 7, 4, "来了。", SpeechRoleType.Character)),
            listOf(zhang),
        )
        // s14 原置信度更高：maxOf(0.94f, 0.98f) 保留 0.98
        run(
            "s14_confidence_keep", "confidence_keep",
            listOf(p0),
            listOf(segment("s1", 0, 3, 8, 3, "“你好。”", SpeechRoleType.Character, confidence = 0.98f)),
            listOf(zhang),
        )
        // s15 无别名但名字命中：名字本身就是候选（listOf(name) + aliases）
        val p6 = paragraph(0, "李四：“嗯。”", 0)
        run(
            "s15_name_only", "name_only",
            listOf(p6),
            listOf(segment("s1", 0, 3, 6, 3, "“嗯。”", SpeechRoleType.Character)),
            listOf(li),
        )
        println(render())
    }
}
