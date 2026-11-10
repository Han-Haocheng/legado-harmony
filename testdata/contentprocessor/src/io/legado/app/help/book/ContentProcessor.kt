package io.legado.app.help.book

import io.legado.app.data.entities.Book
import io.legado.app.data.entities.BookChapter
import io.legado.app.data.entities.ReplaceRule

/**
 * 简繁转换的平台边界（上游 ChineseUtils + quick-transfer 词典 + fixT2sDict 排除表）。
 *
 * 传 null 表示未接线：chineseConverterType 取 1/2 时也不转换（等价于上游 type = 0 的分支）。
 * 非 null 时 pipeline 只负责调用时机与异常兜底，不关心词典实现。
 */
fun interface ChineseConverter {
    /** type：1 = 繁转简（上游 t2s），2 = 简转繁（上游 s2t） */
    fun convert(text: String, type: Int): String
}

/** 上游 ContentProcessor.SettingsSnapshot（captureSettings 读 readGateway/otherGateway） */
data class SettingsSnapshot(
    val chineseConverterType: Int,
    val adaptSpecialStyle: Boolean,
    val replaceEnableDefault: Boolean,
)

/**
 * 上游 BookContent 的抽取版：去掉 localPresentation（平台边界）。
 * contents 是「已按段落切好」的列表；要字符串形态时上游的等价写法是 joinToString("\n")。
 */
data class BookContent(
    val sameTitleRemoved: Boolean,
    val contents: List<String>,
    val effectiveReplaceRules: List<ReplaceRule>,
)

// ---------------------------------------------------------------------------
// 上游来自 AppPattern / StringExtensions 的常量与扩展，抽取时内联（模式完全一致）
// ---------------------------------------------------------------------------

/** AppPattern.spaceRegex */
private val spaceRegex = "\\s+".toRegex()

/** AppPattern.rnRegex */
private val rnRegex = "[\\r\\n]".toRegex()

/** AppPattern.regexCharRegex */
private val regexCharRegex = "[{}()\\[\\].+*?^$\\\\|]".toRegex()

/** StringExtensions.escapeRegex() = replace(AppPattern.regexCharRegex, "\\\\$0") */
private fun String.escapeRegex(): String = replace(regexCharRegex, "\\\\$0")

/**
 * 正文处理管线。逐行对照上游 help/book/ContentProcessor.kt 的
 * getContent(book, chapter, content, includeTitle, useReplace, chineseConvert, reSegment,
 * paragraphIndent, settings, includePresentation, localPresentationProvider)（上游 179-381 行）。
 *
 * 阶段与顺序（与上游一致，不可交换）：
 *   0. 段落缩进 = paragraphIndent ?: 全局默认（上游 ReadBookConfig.paragraphIndent）
 *   1. content == "null" 哨兵：整个处理段跳过（仍会加标题并切段）
 *   2. 去重复标题：先按章节原标题匹配，未命中且允许净化时按「净化后的标题」再试一次
 *   3. 段落重排：reSegment 开关 且 book.reSegment 为真
 *   4. 简繁转换：chineseConverterType 1/2，注入式
 *   5. 替换净化：先逐行 trim，再按 sortOrder 顺序逐条替换（只记录真正改了正文的规则）
 *   6. 用户编辑正文 / 划线高亮：未翻译（Room 边界，见 getContent 内注释）
 *   7. 加章节标题：getDisplayTitle（标题作用域规则 + 简繁转换）
 *   8. Android 8 的 NBSP 修补：上游 isAndroid8 = SDK_INT in 26..27，这里参数化
 *   9. 切段：MixedContentSegments.paragraphs（标题行不缩进，其余每段加 indent）
 *
 * 与上游相比整段删除的只有 presentation/TextProjection 记账（除 includePresentation
 * 外全为 null 路径），以及 DB / jsoup / Rhino / Android Handler 四类平台边界。
 */
class ContentProcessor(
    private val book: Book,
    private val chapter: BookChapter,
    private val settings: SettingsSnapshot,
    /** 上游 titleReplaceRules = appDb.replaceRuleDao.findEnabledByTitleScope(bookName, bookOrigin) */
    private val titleReplaceRules: List<ReplaceRule>,
    /** 上游 contentReplaceRules = appDb.replaceRuleDao.findEnabledByContentScope(bookName, bookOrigin) */
    private val contentReplaceRules: List<ReplaceRule>,
    /**
     * 上游 removeSameTitleCache：下载阶段已经去掉标题的章节文件名（BookHelp.getChapterFiles(book)
     * 里以 "nr" 结尾的那些）。鸿蒙端没有下载阶段，调用方传空集即可。
     */
    private val removeSameTitleCache: Set<String>,
    /** 上游 chapter.getFileName("nr")（index + title MD5 + 后缀；MD5 属工具函数，改由调用方给） */
    private val chapterFileName: String,
    /** 上游 ReadBookConfig.paragraphIndent（默认两个全角空格） */
    private val defaultParagraphIndent: String = "　　",
    /** 平台边界；null = 不做简繁转换 */
    private val chineseConverter: ChineseConverter? = null,
    /** 上游 isAndroid8 = Build.VERSION.SDK_INT in 26..27 */
    private val isAndroid8: Boolean = false,
    /** 上游 AppLog.put / toastOnUi；默认丢弃，golden 里可注入收集器 */
    private val logger: (String) -> Unit = {},
) {

    fun getContent(
        content: String,
        includeTitle: Boolean = true,
        useReplace: Boolean = true,
        chineseConvert: Boolean = true,
        reSegment: Boolean = true,
        paragraphIndent: String? = null,
    ): BookContent {
        // 上游: val indent = paragraphIndent ?: ReadBookConfig.paragraphIndent
        val indent = paragraphIndent ?: defaultParagraphIndent
        var mContent = content
        var sameTitleRemoved = false
        var effectiveReplaceRules: ArrayList<ReplaceRule>? = null
        if (content != "null") {
            //去除重复标题
            if (!removeSameTitleCache.contains(chapterFileName)) try {
                val name = Regex.escape(book.name)
                var title = chapter.title.escapeRegex().replace(spaceRegex, "\\\\s*")
                var match = Regex("^(\\s|\\p{P}|${name})*${title}(\\s)*")
                    .find(mContent)
                if (match != null) {
                    mContent = mContent.substring(match.range.last + 1)
                    sameTitleRemoved = true
                } else if (useReplace && book.getUseReplaceRule(settings.replaceEnableDefault)) {
                    title = Regex.escape(
                        getDisplayTitle(
                            contentReplaceRules,
                            chineseConvert = false,
                            chineseConverterType = settings.chineseConverterType,
                        )
                    )
                    match = Regex("^(\\s|\\p{P}|${name})*${title}(\\s)*")
                        .find(mContent)
                    if (match != null) {
                        mContent = mContent.substring(match.range.last + 1)
                        sameTitleRemoved = true
                    }
                }
            } catch (e: Exception) {
                logger("去除重复标题出错\n${e.message}")
            }
            if (reSegment && book.getReSegment()) {
                mContent = ContentHelp.reSegment(mContent, chapter.title)
            }
            if (chineseConvert) {
                try {
                    val converter = chineseConverter
                    val converterType = settings.chineseConverterType
                    val convert: ((String) -> String)? = when (converterType) {
                        1, 2 -> if (converter != null) {
                            { text: String -> converter.convert(text, converterType) }
                        } else null

                        else -> null
                    }
                    if (convert != null) mContent = MixedContentSegments.transform(
                        mContent,
                        plain = { MixedContentSegments.transformPlainText(it, convert) },
                        // 上游 rich = { MixedContentSegments.transformHtmlText(it, convert) }：jsoup 解析
                        // DOM 改文本节点，属平台边界，抽取版退化为恒等（usehtml 段原样保留）。
                        rich = { it },
                    )
                } catch (_: Exception) {
                    logger("简繁转换出错")
                }
            }
            if (useReplace && book.getUseReplaceRule(settings.replaceEnableDefault)) {
                //替换
                effectiveReplaceRules = arrayListOf()
                fun trimLines(text: String) = text.lines().joinToString("\n") { it.trim() }
                mContent = if (settings.adaptSpecialStyle) MixedContentSegments.transform(
                    mContent,
                    plain = ::trimLines, rich = { it }
                ) else trimLines(mContent)
                contentReplaceRules.forEach { item ->
                    if (item.pattern.isEmpty()) {
                        return@forEach
                    }
                    try {
                        fun replaceText(text: String): String = if (item.isRegex) {
                            // 上游: text.replace(item.regex, item.replacement, remaining, chapter,
                            //        replaceBook, onReplace = ...)
                            //   1. 超时看门狗（main Handler + 协程 + 超时重启应用）是 Android 平台机制，
                            //      抽取版剥离；超时抛的 RegexTimeoutException 分支因此不可达。
                            //   2. replacement 以 @js: 开头时上游跑 Rhino eval，属平台边界：
                            //      这里显式抛错，落进下面的逐条 catch（保留原文 + 记日志），
                            //      绝不静默把它当字面量替换。
                            if (item.replacement.startsWith("@js:")) {
                                throw UnsupportedOperationException("@js: 替换需要 Rhino")
                            }
                            text.replace(item.regex, item.replacement)
                        } else text.replace(item.pattern, item.replacement)
                        val tmp = if (settings.adaptSpecialStyle) MixedContentSegments.transform(
                            mContent,
                            plain = ::replaceText,
                            rich = { it }
                        ) else replaceText(mContent)
                        if (mContent != tmp) {
                            effectiveReplaceRules.add(item)
                            mContent = tmp
                        }
                    } catch (e: Exception) {
                        logger("替换净化: 规则 ${item.name}替换出错.\n${mContent}")
                    }
                }
            }
            // 用户编辑正文（appDb.bookContentProcessDao.getForChapterSync）与划线/高亮
            // （appDb.bookMarkingDao.getForChapterSync → BookContentProcessEngine.apply）：
            // 都依赖 Room + 编辑引擎，本抽取版未翻译。上游整段被
            // if (contentProcesses.isNotEmpty() || markings.isNotEmpty()) 包住，
            // 两表为空时是空操作 —— 即「没有用户编辑」时跳过与上游行为等价。
            // 代价：effectiveContentProcesses 恒为空，BookContent 里也不再返回它。
        }
        if (includeTitle) {
            mContent = getDisplayTitle(
                titleReplaceRules,
                useReplace = useReplace && book.getUseReplaceRule(settings.replaceEnableDefault),
                chineseConverterType = settings.chineseConverterType,
            ) + "\n" + mContent
        }
        if (isAndroid8) mContent = mContent.replace('\u00A0', ' ')
        val contents = MixedContentSegments.paragraphs(
            mContent, indent, settings.adaptSpecialStyle,
            firstUnindented = includeTitle
        )
        return BookContent(sameTitleRemoved, contents, effectiveReplaceRules ?: emptyList())
    }

    /**
     * 上游 BookChapter.getDisplayTitle（102-143 行）搬到这里 —— 逻辑逐行保留，
     * 只为注入 ChineseConverter 与 logger（上游直接调 ChineseUtils / AppLog / toastOnUi / appDb）。
     *
     * 注意上游的 useReplace 对标题也生效，且 chineseConvert 默认 true：
     * 传 useReplace = false 时标题规则整段跳过，但简繁转换照做。
     */
    private fun getDisplayTitle(
        replaceRules: List<ReplaceRule>? = null,
        useReplace: Boolean = true,
        chineseConvert: Boolean = true,
        chineseConverterType: Int,
    ): String {
        var displayTitle = chapter.title.replace(rnRegex, "")
        if (chineseConvert) {
            val converter = chineseConverter
            if (converter != null) {
                when (chineseConverterType) {
                    1, 2 -> displayTitle = converter.convert(displayTitle, chineseConverterType)
                }
            }
        }
        if (useReplace && replaceRules != null) run {
            replaceRules.forEach { item ->
                if (item.pattern.isNotEmpty()) {
                    try {
                        val mDisplayTitle = if (item.isRegex) {
                            // 同上：@js: 与超时看门狗均为平台边界
                            if (item.replacement.startsWith("@js:")) {
                                throw UnsupportedOperationException("@js: 替换需要 Rhino")
                            }
                            displayTitle.replace(item.regex, item.replacement)
                        } else {
                            displayTitle.replace(item.pattern, item.replacement)
                        }
                        if (mDisplayTitle.isNotBlank()) {
                            displayTitle = mDisplayTitle
                        }
                    } catch (e: Exception) {
                        logger("${item.name}替换出错\n替换内容\n${displayTitle}")
                    }
                }
            }
        }
        return displayTitle
    }
}
