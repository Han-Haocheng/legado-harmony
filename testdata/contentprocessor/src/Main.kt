package io.legado.app.help.book

import io.legado.app.data.entities.Book
import io.legado.app.data.entities.BookChapter
import io.legado.app.data.entities.ReplaceRule

/**
 * ContentProcessor.getContent 的 golden 场景生成器。
 *
 * 输出结构 [{scenario, pages:[{text, sameTitleRemoved, rules, logs}]}]，
 * 其中 text = contents.joinToString("\n")（上游 BookContent.contents 的字符串形态）。
 * text 对应 verify-fidelity 的默认 --items pages / --field text；
 * sameTitleRemoved / rules / logs 用 --field 再各跑一遍门禁，避免"只比正文"漏掉阶段证据。
 *
 * 场景设计覆盖：各阶段顺序、空正文、只有标题、规则不命中、多阶段叠加、
 * null 哨兵、标题兜底、简繁转换成功/失败、替换链、useReplace 双闸门、切段缩进、
 * NBSP 修补、usehtml 富文本段、空书名、标点前缀、下载缓存跳过、@js 边界。
 */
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

    /** 与 TS replay.ts 逐字相同的 t2s 假词典（真实词典属平台边界，见 README）。 */
    private object T2sConverter : ChineseConverter {
        private val map = mapOf(
            '這' to '这', '裡' to '里', '個' to '个', '開' to '开',
            '學' to '学', '啟' to '启', '東' to '东',
        )
        override fun convert(text: String, type: Int): String {
            if (type != 1) return text
            val sb = StringBuilder(text.length)
            for (ch in text) sb.append(map[ch] ?: ch)
            return sb.toString()
        }
    }

    private object ThrowingConverter : ChineseConverter {
        override fun convert(text: String, type: Int): String {
            throw IllegalStateException("词典未就绪")
        }
    }

    private class Case(
        val name: String,
        val content: String,
        val chapterTitle: String = "第一章 开始",
        val bookName: String = "测试书",
        val settings: SettingsSnapshot = SettingsSnapshot(0, false, true),
        val titleRules: List<ReplaceRule> = emptyList(),
        val contentRules: List<ReplaceRule> = emptyList(),
        val includeTitle: Boolean = true,
        val useReplace: Boolean = true,
        val chineseConvert: Boolean = true,
        val reSegment: Boolean = true,
        val bookReSegment: Boolean = false,
        val paragraphIndent: String? = null,
        val isAndroid8: Boolean = false,
        val cachedFileNames: Set<String> = emptySet(),
        val converter: ChineseConverter? = null,
        val bookUseReplaceRule: Boolean? = null,
    )

    private const val FILE_NAME = "00000-7f3a.nr"

    private fun rule(
        name: String,
        pattern: String,
        replacement: String,
        isRegex: Boolean = true,
        scopeTitle: Boolean = false,
        scopeContent: Boolean = true,
        order: Int = 0,
    ) = ReplaceRule(
        name = name, pattern = pattern, replacement = replacement,
        isRegex = isRegex, scopeTitle = scopeTitle, scopeContent = scopeContent, order = order,
    )

    private fun emit(out: StringBuilder, c: Case) {
        val logs = mutableListOf<String>()
        val processor = ContentProcessor(
            book = Book(
                name = c.bookName,
                useReplaceRule = c.bookUseReplaceRule,
                reSegment = c.bookReSegment,
            ),
            chapter = BookChapter(title = c.chapterTitle, index = 0, url = "chapter-0"),
            settings = c.settings,
            titleReplaceRules = c.titleRules,
            contentReplaceRules = c.contentRules,
            removeSameTitleCache = c.cachedFileNames,
            chapterFileName = FILE_NAME,
            chineseConverter = c.converter,
            isAndroid8 = c.isAndroid8,
            logger = { message -> logs.add(message) },
        )
        val result = processor.getContent(
            content = c.content,
            includeTitle = c.includeTitle,
            useReplace = c.useReplace,
            chineseConvert = c.chineseConvert,
            reSegment = c.reSegment,
            paragraphIndent = c.paragraphIndent,
        )
        out.append("{\"scenario\":").append(esc(c.name)).append(",\"pages\":[{")
            .append("\"text\":").append(esc(result.contents.joinToString("\n")))
            .append(",\"sameTitleRemoved\":").append(result.sameTitleRemoved)
            .append(",\"rules\":").append(esc(result.effectiveReplaceRules.joinToString("|") { it.name }))
            .append(",\"logs\":").append(esc(logs.joinToString("\n")))
            .append("}]}")
    }

    private val titleBracketRule = rule("标题方括号", "^\\[(.*)\\]$", "$1")

    @JvmStatic
    fun main(args: Array<String>) {
        val cases = listOf(
            // 1. 空正文：只剩标题一行（firstUnindented）
            Case("s01_empty_content", ""),
            // 2. 只有标题：整段被"去重复标题"删空，再加回标题
            Case("s02_title_only", "第一章 开始"),
            // 3. null 哨兵：整段处理跳过，正文保留字面量 null
            Case("s03_null_sentinel", "null"),
            // 4. 去标题 + 替换叠加（顺序：先删标题，再替换）
            Case(
                "s04_title_then_replace",
                "第一章 开始\n这是<bad>内容。",
                contentRules = listOf(rule("删标记", "<bad>", "", isRegex = false)),
            ),
            // 5. 规则不命中：正文与规则命中前后一致，effectiveReplaceRules 为空
            Case(
                "s05_rules_no_match",
                "第一章 开始\n干净正文。",
                contentRules = listOf(rule("不命中", "不存在", "X")),
            ),
            // 6. 原标题匹配不到 → 用"净化后的标题"兜底（标题规则在删标题阶段就已生效）
            Case(
                "s06_display_title_fallback",
                "[第一章 开始]\n正文。",
                chapterTitle = "[第一章 开始]",
                contentRules = listOf(titleBracketRule),
            ),
            // 7. 简繁转换在替换之前：规则能命中"转换后"的简体
            Case(
                "s07_convert_then_replace",
                "第一章\n這裡開啟了東西。",
                chapterTitle = "第一章",
                settings = SettingsSnapshot(1, false, true),
                contentRules = listOf(rule("开启", "开启", "打开", isRegex = false)),
                converter = T2sConverter,
            ),
            // 8. 简繁转换抛错：正文转换这一级被兜住（正文不变，后面阶段照常）。
            //    注意 includeTitle = false：上游加标题那一步的 getDisplayTitle 不兜错，
            //    转换器抛错会让整次 getContent 抛出（本用例只验证正文级的 catch）。
            Case(
                "s08_convert_throws",
                "第一章\n這裡開啟了東西。",
                settings = SettingsSnapshot(1, false, true),
                contentRules = listOf(rule("开启", "开启", "打开", isRegex = false)),
                includeTitle = false,
                converter = ThrowingConverter,
            ),
            // 9. 多条规则链式叠加（后一条规则吃前一条的输出）
            Case(
                "s09_rule_chain",
                "第一章\n甲乙。",
                chapterTitle = "第一章",
                contentRules = listOf(
                    rule("链甲", "甲", "乙", isRegex = false, order = 1),
                    rule("链乙", "乙", "丙", isRegex = false, order = 2),
                ),
            ),
            // 10. 规则命中但替换结果相同 → 不计入 effective
            Case(
                "s10_rule_unchanged",
                "第一章\n一二三",
                chapterTitle = "第一章",
                contentRules = listOf(rule("无变化", "一", "一", isRegex = false)),
            ),
            // 11. pattern 为空的规则直接跳过
            Case(
                "s11_empty_pattern",
                "第一章\n正文。",
                chapterTitle = "第一章",
                contentRules = listOf(rule("空模式", "", "X", isRegex = false)),
            ),
            // 12. 正则捕获组反向引用（Java appendReplacement 语义）
            Case(
                "s12_regex_group_ref",
                "第一章\n第12章第345节",
                chapterTitle = "第一章",
                contentRules = listOf(rule("加括号", "(\\d+)", "[$1]")),
            ),
            // 13. includeTitle = false：标题不输出，首段也要缩进
            Case(
                "s13_include_title_false",
                "第一章 开始\n第一段\n第二段",
                includeTitle = false,
            ),
            // 14. 段落重排在替换之前（book.reSegment 双开关都打开才跑）
            Case(
                "s14_resegment_on",
                "第一章 开始\n第一段没有结束\n第二段接上。",
                bookReSegment = true,
            ),
            // 15. Android 8 的 NBSP 修补（参数 isAndroid8）
            Case(
                "s15_nbsp_android8",
                "第一章\n甲\u00A0乙",
                chapterTitle = "第一章",
                isAndroid8 = true,
            ),
            // 16. usehtml 富文本段：plain 段照常 trim/替换，rich 段原样
            Case(
                "s16_usehtml",
                "第一章\n<usehtml><p>甲&amp;乙</p></usehtml>正文<bad>尾",
                settings = SettingsSnapshot(0, true, true),
                contentRules = listOf(rule("删标记", "<bad>", "", isRegex = false)),
            ),
            // 17. 标题前是全角空格：Java 的 \s 不含 U+3000，标题不该被删
            Case(
                "s17_ideographic_space_prefix",
                "　第一章 开始\n正文",
            ),
            // 18. 替换阶段先逐行 trim（Kotlin trim：含 U+3000 与 NBSP）
            Case(
                "s18_trim_lines",
                "第一章 开始\n　行一 \t\n行二\u00A0",
            ),
            // 19. useReplace = false：正文替换整段跳过，但标题仍做简繁转换
            Case(
                "s19_use_replace_false",
                "開學第一天\n正文<bad>尾",
                chapterTitle = "開學第一天",
                settings = SettingsSnapshot(1, false, true),
                contentRules = listOf(rule("删标记", "<bad>", "", isRegex = false)),
                useReplace = false,
                converter = T2sConverter,
            ),
            // 20. 书名为空：正则里的书名分支退化为空
            Case(
                "s20_empty_book_name",
                "第一章 开始\n正文",
                bookName = "",
            ),
            // 21. 标题前有标点与空白：(\s|\p{P})* 前缀被吃掉，尾部标点留下
            Case(
                "s21_punct_prefix",
                "【 第一章 开始 】\n正文",
            ),
            // 22. 下载阶段已去标题（removeSameTitleCache 命中）→ 不再删标题
            Case(
                "s22_cache_skip",
                "第一章 开始\n正文",
                cachedFileNames = setOf(FILE_NAME),
            ),
            // 23. 标题自身的简繁转换（getDisplayTitle 的 chineseConvert 默认 true）
            Case(
                "s23_title_conversion",
                "開學第一天\n正文",
                chapterTitle = "開學第一天",
                settings = SettingsSnapshot(1, false, true),
                converter = T2sConverter,
            ),
            // 24. paragraphIndent 覆盖为 ""（每段不缩进）
            Case(
                "s24_indent_override",
                "第一章 开始\n正文",
                includeTitle = false,
                paragraphIndent = "",
            ),
            // 25. 字面量规则的 @js: 前缀不是特殊语法（上游只有正则路径才跑 JS）→ 按字面量替换
            Case(
                "s25_js_literal_rule",
                "第一章\n甲",
                chapterTitle = "第一章",
                contentRules = listOf(rule("字面量 JS 文本", "甲", "@js: result + '乙'", isRegex = false)),
            ),
            // 25b. 正则规则的 @js: 替换属平台边界（Rhino）：显式失败 → 保留原文 + 记日志
            Case(
                "s25b_js_regex_unsupported",
                "第一章\n甲",
                chapterTitle = "第一章",
                contentRules = listOf(rule("JS 规则", "甲", "@js: result + '乙'", isRegex = true)),
            ),
            // 26. Book.getUseReplaceRule 返回 false（书配置显式关闭净化）
            Case(
                "s26_book_disables_replace",
                "第一章 开始\n这是<bad>内容。",
                contentRules = listOf(rule("删标记", "<bad>", "", isRegex = false)),
                bookUseReplaceRule = false,
            ),
        )
        val out = StringBuilder("[")
        cases.forEachIndexed { index, case ->
            if (index > 0) out.append(",")
            emit(out, case)
        }
        out.append("]")
        println(out)
    }
}
