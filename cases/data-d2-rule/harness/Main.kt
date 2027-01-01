package io.legado.app.data.entities.rule

import com.google.gson.JsonElement
import com.google.gson.JsonObject
import com.google.gson.JsonParser
import io.legado.app.utils.GSON
import io.legado.app.utils.fromJsonObject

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

    private fun t(v: String?): String = if (v == null) "null" else "[" + v + "]"
    private fun compact(json: String): String = JsonParser.parseString(json).toString()

    /** 共享 Gson stub 的 serializePojo 会把 null 字段写成 null；真实 Gson 默认 serializeNulls=false 不写 null。
     *  这里剔除 JsonNull 成员得到真实 Gson 形状（产品侧 toJson 必须自己省略 null 键，不享受本归一化）。 */
    private fun stripNulls(el: JsonElement): JsonElement {
        if (el.isJsonObject) {
            val out = JsonObject()
            for ((k, v) in el.asJsonObject.entrySet()) {
                if (v != null && !v.isJsonNull) out.add(k, stripNulls(v))
            }
            return out
        }
        return el
    }

    private fun compactNoNulls(json: String): String = stripNulls(JsonParser.parseString(json)).toString()

    private fun dSearchRule(r: SearchRule?): String {
        if (r == null) return "null"
        return "rule|checkKeyWord=" + t(r.checkKeyWord) + "|bookList=" + t(r.bookList) + "|name=" + t(r.name) + "|author=" + t(r.author) + "|intro=" + t(r.intro) + "|kind=" + t(r.kind) + "|lastChapter=" + t(r.lastChapter) + "|updateTime=" + t(r.updateTime) + "|bookUrl=" + t(r.bookUrl) + "|coverUrl=" + t(r.coverUrl) + "|wordCount=" + t(r.wordCount) + "|".dropLast(1)
    }

    private val SEARCH_FULL = "{\"checkKeyWord\":\"kw\",\"bookList\":\"@css:list\",\"name\":\"@css:name\",\"author\":\"@css:author\",\"intro\":\"@css:intro\",\"kind\":\"@css:kind\",\"lastChapter\":\"@css:last\",\"updateTime\":\"@css:ut\",\"bookUrl\":\"@css:bu\",\"coverUrl\":\"@css:cu\",\"wordCount\":\"@css:wc\"}"
    private val SEARCH_PARTIAL = "{\"name\":\"@css:name\",\"unknownField\":\"ignored\"}"
    private val SEARCH_COERCE = "{\"checkKeyWord\":123,\"bookList\":true,\"name\":{\"a\":1,\"b\":[2]},\"author\":[\"x\",\"y\"],\"intro\":\"\",\"kind\":null}"

    private fun dExploreRule(r: ExploreRule?): String {
        if (r == null) return "null"
        return "rule|bookList=" + t(r.bookList) + "|name=" + t(r.name) + "|author=" + t(r.author) + "|intro=" + t(r.intro) + "|kind=" + t(r.kind) + "|lastChapter=" + t(r.lastChapter) + "|updateTime=" + t(r.updateTime) + "|bookUrl=" + t(r.bookUrl) + "|coverUrl=" + t(r.coverUrl) + "|wordCount=" + t(r.wordCount) + "|pageParam=" + t(r.pageParam) + "|".dropLast(1)
    }

    private val EXPLORE_FULL = "{\"bookList\":\"@css:list\",\"name\":\"@css:name\",\"author\":\"@css:author\",\"intro\":\"@css:intro\",\"kind\":\"@css:kind\",\"lastChapter\":\"@css:last\",\"updateTime\":\"@css:ut\",\"bookUrl\":\"@css:bu\",\"coverUrl\":\"@css:cu\",\"wordCount\":\"@css:wc\",\"pageParam\":\"pageNo\"}"
    private val EXPLORE_PARTIAL = "{\"pageParam\":\"p\",\"unknownField\":\"ignored\"}"
    private val EXPLORE_COERCE = "{\"bookList\":42,\"name\":false,\"author\":{\"x\":\"y\"},\"intro\":[1,2],\"kind\":\"\",\"lastChapter\":null}"

    private fun dBookInfoRule(r: BookInfoRule?): String {
        if (r == null) return "null"
        return "rule|init=" + t(r.init) + "|name=" + t(r.name) + "|author=" + t(r.author) + "|intro=" + t(r.intro) + "|kind=" + t(r.kind) + "|lastChapter=" + t(r.lastChapter) + "|updateTime=" + t(r.updateTime) + "|coverUrl=" + t(r.coverUrl) + "|tocUrl=" + t(r.tocUrl) + "|wordCount=" + t(r.wordCount) + "|canReName=" + t(r.canReName) + "|downloadUrls=" + t(r.downloadUrls) + "|relatedBooks=" + t(r.relatedBooks) + "|".dropLast(1)
    }

    private val BOOKINFO_FULL = "{\"init\":\"@js:init\",\"name\":\"@css:name\",\"author\":\"@css:author\",\"intro\":\"@css:intro\",\"kind\":\"@css:kind\",\"lastChapter\":\"@css:last\",\"updateTime\":\"@css:ut\",\"coverUrl\":\"@css:cu\",\"tocUrl\":\"@css:toc\",\"wordCount\":\"@css:wc\",\"canReName\":\"true\",\"downloadUrls\":\"@css:dl\",\"relatedBooks\":\"@css:rb\"}"
    private val BOOKINFO_PARTIAL = "{\"tocUrl\":\"@css:toc\",\"unknownField\":\"ignored\"}"
    private val BOOKINFO_COERCE = "{\"init\":7,\"name\":true,\"author\":{\"z\":null},\"intro\":[\"a\"],\"kind\":\"\",\"lastChapter\":null}"

    private fun dTocRule(r: TocRule?): String {
        if (r == null) return "null"
        return "rule|preUpdateJs=" + t(r.preUpdateJs) + "|chapterList=" + t(r.chapterList) + "|chapterName=" + t(r.chapterName) + "|chapterUrl=" + t(r.chapterUrl) + "|formatJs=" + t(r.formatJs) + "|isVolume=" + t(r.isVolume) + "|isVip=" + t(r.isVip) + "|isPay=" + t(r.isPay) + "|updateTime=" + t(r.updateTime) + "|nextTocUrl=" + t(r.nextTocUrl) + "|".dropLast(1)
    }

    private val TOC_FULL = "{\"preUpdateJs\":\"@js:pre\",\"chapterList\":\"@css:list\",\"chapterName\":\"@css:name\",\"chapterUrl\":\"@css:url\",\"formatJs\":\"@js:fmt\",\"isVolume\":\"@css:vol\",\"isVip\":\"@css:vip\",\"isPay\":\"@css:pay\",\"updateTime\":\"@css:ut\",\"nextTocUrl\":\"@css:next\"}"
    private val TOC_PARTIAL = "{\"chapterName\":\"@css:name\",\"unknownField\":\"ignored\"}"
    private val TOC_COERCE = "{\"preUpdateJs\":1,\"chapterList\":false,\"chapterName\":{\"k\":\"v\"},\"chapterUrl\":[\"c\"],\"formatJs\":\"\",\"isVolume\":null}"

    private fun dContentRule(r: ContentRule?): String {
        if (r == null) return "null"
        return "rule|content=" + t(r.content) + "|subContent=" + t(r.subContent) + "|title=" + t(r.title) + "|nextContentUrl=" + t(r.nextContentUrl) + "|webJs=" + t(r.webJs) + "|sourceRegex=" + t(r.sourceRegex) + "|replaceRegex=" + t(r.replaceRegex) + "|imageStyle=" + t(r.imageStyle) + "|imageDecode=" + t(r.imageDecode) + "|payAction=" + t(r.payAction) + "|callBackJs=" + t(r.callBackJs) + "|".dropLast(1)
    }

    private val CONTENT_FULL = "{\"content\":\"@css:content\",\"subContent\":\"@css:sub\",\"title\":\"@css:title\",\"nextContentUrl\":\"@css:next\",\"webJs\":\"@js:web\",\"sourceRegex\":\"src\",\"replaceRegex\":\"rep\",\"imageStyle\":\"FULL\",\"imageDecode\":\"@js:dec\",\"payAction\":\"act\",\"callBackJs\":\"@js:cb\"}"
    private val CONTENT_PARTIAL = "{\"content\":\"@css:c\",\"unknownField\":\"ignored\"}"
    private val CONTENT_COERCE = "{\"content\":5,\"subContent\":true,\"title\":{\"t\":1},\"nextContentUrl\":[\"n\"],\"webJs\":\"\",\"sourceRegex\":null}"

    private fun dReviewRule(r: ReviewRule?): String {
        if (r == null) return "null"
        return "rule|reviewUrl=" + t(r.reviewUrl) + "|avatarRule=" + t(r.avatarRule) + "|contentRule=" + t(r.contentRule) + "|postTimeRule=" + t(r.postTimeRule) + "|reviewQuoteUrl=" + t(r.reviewQuoteUrl) + "|voteUpUrl=" + t(r.voteUpUrl) + "|voteDownUrl=" + t(r.voteDownUrl) + "|postReviewUrl=" + t(r.postReviewUrl) + "|postQuoteUrl=" + t(r.postQuoteUrl) + "|deleteUrl=" + t(r.deleteUrl) + "|".dropLast(1)
    }

    private val REVIEW_FULL = "{\"reviewUrl\":\"u1\",\"avatarRule\":\"a1\",\"contentRule\":\"c1\",\"postTimeRule\":\"p1\",\"reviewQuoteUrl\":\"q1\",\"voteUpUrl\":\"v1\",\"voteDownUrl\":\"v2\",\"postReviewUrl\":\"p2\",\"postQuoteUrl\":\"q2\",\"deleteUrl\":\"d1\"}"
    private val REVIEW_PARTIAL = "{\"reviewUrl\":\"u1\",\"unknownField\":\"ignored\"}"
    private val REVIEW_COERCE = "{\"reviewUrl\":9,\"avatarRule\":false,\"contentRule\":{\"r\":1},\"postTimeRule\":[\"p\"],\"reviewQuoteUrl\":\"\",\"voteUpUrl\":null}"

    private fun bookListProjection(r: BookListRule): String =
        "bookList=" + t(r.bookList) + "|name=" + t(r.name) + "|author=" + t(r.author) + "|intro=" + t(r.intro) +
            "|kind=" + t(r.kind) + "|lastChapter=" + t(r.lastChapter) + "|updateTime=" + t(r.updateTime) +
            "|bookUrl=" + t(r.bookUrl) + "|coverUrl=" + t(r.coverUrl) + "|wordCount=" + t(r.wordCount)

    @JvmStatic
    fun main(args: Array<String>) {
        // s01_search_rule: SearchRule 默认值 / 对象绑定 / JSON 字符串 primitive / null / 数组 / 字段类型 / 序列化 / parse
        run {
            val s = "s01_search_rule"
            rec(s, "defaults|" + dSearchRule(SearchRule()))
            rec(s, "bindFull|" + dSearchRule(GSON.fromJson(SEARCH_FULL, SearchRule::class.java)))
            rec(s, "fromJsonObject|" + dSearchRule(GSON.fromJson(JsonParser.parseString(SEARCH_FULL), SearchRule::class.java)))
            rec(s, "partialUnknown|" + dSearchRule(GSON.fromJson(SEARCH_PARTIAL, SearchRule::class.java)))
            rec(s, "primitiveString|" + dSearchRule(GSON.fromJson(GSON.toJson(SEARCH_FULL), SearchRule::class.java)))
            rec(s, "nullLiteral|" + dSearchRule(GSON.fromJson("null", SearchRule::class.java)))
            rec(s, "arrayLiteral|" + dSearchRule(GSON.fromJson("[]", SearchRule::class.java)))
            rec(s, "fieldCoercion|" + dSearchRule(GSON.fromJson(SEARCH_COERCE, SearchRule::class.java)))
            rec(s, "serialize|" + compactNoNulls(GSON.toJson(GSON.fromJson(SEARCH_FULL, SearchRule::class.java))))
            rec(s, "serializePartial|" + compactNoNulls(GSON.toJson(GSON.fromJson(SEARCH_PARTIAL, SearchRule::class.java))))
            rec(s, "parseObject|" + dSearchRule(GSON.fromJsonObject<SearchRule>(SEARCH_FULL).getOrNull()))
            rec(s, "parseJsonString|" + dSearchRule(GSON.fromJsonObject<SearchRule>(GSON.toJson(SEARCH_FULL)).getOrNull()))
            rec(s, "parseEmptyObject|" + dSearchRule(GSON.fromJsonObject<SearchRule>("{}").getOrNull()))
            rec(s, "parseNullLiteral|" + dSearchRule(GSON.fromJsonObject<SearchRule>("null").getOrNull()))
            rec(s, "parseArray|" + dSearchRule(GSON.fromJsonObject<SearchRule>("[]").getOrNull()))
            rec(s, "parseNumber|" + dSearchRule(GSON.fromJsonObject<SearchRule>("123").getOrNull()))
            rec(s, "parseBool|" + dSearchRule(GSON.fromJsonObject<SearchRule>("true").getOrNull()))
            rec(s, "parseEmpty|" + dSearchRule(GSON.fromJsonObject<SearchRule>("").getOrNull()))
            rec(s, "parseBad|" + dSearchRule(GSON.fromJsonObject<SearchRule>("{").getOrNull()))
            rec(s, "parseNullInput|" + dSearchRule(GSON.fromJsonObject<SearchRule>(null as String?).getOrNull()))
            rec(s, "parseStringNonObject|" + dSearchRule(GSON.fromJsonObject<SearchRule>("\"abc\"").getOrNull()))
            rec(s, "parseStringArray|" + dSearchRule(GSON.fromJsonObject<SearchRule>("\"[]\"").getOrNull()))
            rec(s, "parseDoubleEncoded|" + dSearchRule(GSON.fromJsonObject<SearchRule>(GSON.toJson(GSON.toJson(SEARCH_FULL))).getOrNull()))
        }

        // s02_explore_rule: ExploreRule 默认值 / 对象绑定 / JSON 字符串 primitive / null / 数组 / 字段类型 / 序列化 / parse
        run {
            val s = "s02_explore_rule"
            rec(s, "defaults|" + dExploreRule(ExploreRule()))
            rec(s, "bindFull|" + dExploreRule(GSON.fromJson(EXPLORE_FULL, ExploreRule::class.java)))
            rec(s, "fromJsonObject|" + dExploreRule(GSON.fromJson(JsonParser.parseString(EXPLORE_FULL), ExploreRule::class.java)))
            rec(s, "partialUnknown|" + dExploreRule(GSON.fromJson(EXPLORE_PARTIAL, ExploreRule::class.java)))
            rec(s, "primitiveString|" + dExploreRule(GSON.fromJson(GSON.toJson(EXPLORE_FULL), ExploreRule::class.java)))
            rec(s, "nullLiteral|" + dExploreRule(GSON.fromJson("null", ExploreRule::class.java)))
            rec(s, "arrayLiteral|" + dExploreRule(GSON.fromJson("[]", ExploreRule::class.java)))
            rec(s, "fieldCoercion|" + dExploreRule(GSON.fromJson(EXPLORE_COERCE, ExploreRule::class.java)))
            rec(s, "serialize|" + compactNoNulls(GSON.toJson(GSON.fromJson(EXPLORE_FULL, ExploreRule::class.java))))
            rec(s, "serializePartial|" + compactNoNulls(GSON.toJson(GSON.fromJson(EXPLORE_PARTIAL, ExploreRule::class.java))))
            rec(s, "parseObject|" + dExploreRule(GSON.fromJsonObject<ExploreRule>(EXPLORE_FULL).getOrNull()))
            rec(s, "parseJsonString|" + dExploreRule(GSON.fromJsonObject<ExploreRule>(GSON.toJson(EXPLORE_FULL)).getOrNull()))
            rec(s, "parseEmptyObject|" + dExploreRule(GSON.fromJsonObject<ExploreRule>("{}").getOrNull()))
            rec(s, "parseNullLiteral|" + dExploreRule(GSON.fromJsonObject<ExploreRule>("null").getOrNull()))
            rec(s, "parseArray|" + dExploreRule(GSON.fromJsonObject<ExploreRule>("[]").getOrNull()))
            rec(s, "parseNumber|" + dExploreRule(GSON.fromJsonObject<ExploreRule>("123").getOrNull()))
            rec(s, "parseBool|" + dExploreRule(GSON.fromJsonObject<ExploreRule>("true").getOrNull()))
            rec(s, "parseEmpty|" + dExploreRule(GSON.fromJsonObject<ExploreRule>("").getOrNull()))
            rec(s, "parseBad|" + dExploreRule(GSON.fromJsonObject<ExploreRule>("{").getOrNull()))
            rec(s, "parseNullInput|" + dExploreRule(GSON.fromJsonObject<ExploreRule>(null as String?).getOrNull()))
            rec(s, "parseStringNonObject|" + dExploreRule(GSON.fromJsonObject<ExploreRule>("\"abc\"").getOrNull()))
            rec(s, "parseStringArray|" + dExploreRule(GSON.fromJsonObject<ExploreRule>("\"[]\"").getOrNull()))
            rec(s, "parseDoubleEncoded|" + dExploreRule(GSON.fromJsonObject<ExploreRule>(GSON.toJson(GSON.toJson(EXPLORE_FULL))).getOrNull()))
        }

        // s03_book_info_rule: BookInfoRule 默认值 / 对象绑定 / JSON 字符串 primitive / null / 数组 / 字段类型 / 序列化 / parse
        run {
            val s = "s03_book_info_rule"
            rec(s, "defaults|" + dBookInfoRule(BookInfoRule()))
            rec(s, "bindFull|" + dBookInfoRule(GSON.fromJson(BOOKINFO_FULL, BookInfoRule::class.java)))
            rec(s, "fromJsonObject|" + dBookInfoRule(GSON.fromJson(JsonParser.parseString(BOOKINFO_FULL), BookInfoRule::class.java)))
            rec(s, "partialUnknown|" + dBookInfoRule(GSON.fromJson(BOOKINFO_PARTIAL, BookInfoRule::class.java)))
            rec(s, "primitiveString|" + dBookInfoRule(GSON.fromJson(GSON.toJson(BOOKINFO_FULL), BookInfoRule::class.java)))
            rec(s, "nullLiteral|" + dBookInfoRule(GSON.fromJson("null", BookInfoRule::class.java)))
            rec(s, "arrayLiteral|" + dBookInfoRule(GSON.fromJson("[]", BookInfoRule::class.java)))
            rec(s, "fieldCoercion|" + dBookInfoRule(GSON.fromJson(BOOKINFO_COERCE, BookInfoRule::class.java)))
            rec(s, "serialize|" + compactNoNulls(GSON.toJson(GSON.fromJson(BOOKINFO_FULL, BookInfoRule::class.java))))
            rec(s, "serializePartial|" + compactNoNulls(GSON.toJson(GSON.fromJson(BOOKINFO_PARTIAL, BookInfoRule::class.java))))
            rec(s, "parseObject|" + dBookInfoRule(GSON.fromJsonObject<BookInfoRule>(BOOKINFO_FULL).getOrNull()))
            rec(s, "parseJsonString|" + dBookInfoRule(GSON.fromJsonObject<BookInfoRule>(GSON.toJson(BOOKINFO_FULL)).getOrNull()))
            rec(s, "parseEmptyObject|" + dBookInfoRule(GSON.fromJsonObject<BookInfoRule>("{}").getOrNull()))
            rec(s, "parseNullLiteral|" + dBookInfoRule(GSON.fromJsonObject<BookInfoRule>("null").getOrNull()))
            rec(s, "parseArray|" + dBookInfoRule(GSON.fromJsonObject<BookInfoRule>("[]").getOrNull()))
            rec(s, "parseNumber|" + dBookInfoRule(GSON.fromJsonObject<BookInfoRule>("123").getOrNull()))
            rec(s, "parseBool|" + dBookInfoRule(GSON.fromJsonObject<BookInfoRule>("true").getOrNull()))
            rec(s, "parseEmpty|" + dBookInfoRule(GSON.fromJsonObject<BookInfoRule>("").getOrNull()))
            rec(s, "parseBad|" + dBookInfoRule(GSON.fromJsonObject<BookInfoRule>("{").getOrNull()))
            rec(s, "parseNullInput|" + dBookInfoRule(GSON.fromJsonObject<BookInfoRule>(null as String?).getOrNull()))
            rec(s, "parseStringNonObject|" + dBookInfoRule(GSON.fromJsonObject<BookInfoRule>("\"abc\"").getOrNull()))
            rec(s, "parseStringArray|" + dBookInfoRule(GSON.fromJsonObject<BookInfoRule>("\"[]\"").getOrNull()))
            rec(s, "parseDoubleEncoded|" + dBookInfoRule(GSON.fromJsonObject<BookInfoRule>(GSON.toJson(GSON.toJson(BOOKINFO_FULL))).getOrNull()))
        }

        // s04_toc_rule: TocRule 默认值 / 对象绑定 / JSON 字符串 primitive / null / 数组 / 字段类型 / 序列化 / parse
        run {
            val s = "s04_toc_rule"
            rec(s, "defaults|" + dTocRule(TocRule()))
            rec(s, "bindFull|" + dTocRule(GSON.fromJson(TOC_FULL, TocRule::class.java)))
            rec(s, "fromJsonObject|" + dTocRule(GSON.fromJson(JsonParser.parseString(TOC_FULL), TocRule::class.java)))
            rec(s, "partialUnknown|" + dTocRule(GSON.fromJson(TOC_PARTIAL, TocRule::class.java)))
            rec(s, "primitiveString|" + dTocRule(GSON.fromJson(GSON.toJson(TOC_FULL), TocRule::class.java)))
            rec(s, "nullLiteral|" + dTocRule(GSON.fromJson("null", TocRule::class.java)))
            rec(s, "arrayLiteral|" + dTocRule(GSON.fromJson("[]", TocRule::class.java)))
            rec(s, "fieldCoercion|" + dTocRule(GSON.fromJson(TOC_COERCE, TocRule::class.java)))
            rec(s, "serialize|" + compactNoNulls(GSON.toJson(GSON.fromJson(TOC_FULL, TocRule::class.java))))
            rec(s, "serializePartial|" + compactNoNulls(GSON.toJson(GSON.fromJson(TOC_PARTIAL, TocRule::class.java))))
            rec(s, "parseObject|" + dTocRule(GSON.fromJsonObject<TocRule>(TOC_FULL).getOrNull()))
            rec(s, "parseJsonString|" + dTocRule(GSON.fromJsonObject<TocRule>(GSON.toJson(TOC_FULL)).getOrNull()))
            rec(s, "parseEmptyObject|" + dTocRule(GSON.fromJsonObject<TocRule>("{}").getOrNull()))
            rec(s, "parseNullLiteral|" + dTocRule(GSON.fromJsonObject<TocRule>("null").getOrNull()))
            rec(s, "parseArray|" + dTocRule(GSON.fromJsonObject<TocRule>("[]").getOrNull()))
            rec(s, "parseNumber|" + dTocRule(GSON.fromJsonObject<TocRule>("123").getOrNull()))
            rec(s, "parseBool|" + dTocRule(GSON.fromJsonObject<TocRule>("true").getOrNull()))
            rec(s, "parseEmpty|" + dTocRule(GSON.fromJsonObject<TocRule>("").getOrNull()))
            rec(s, "parseBad|" + dTocRule(GSON.fromJsonObject<TocRule>("{").getOrNull()))
            rec(s, "parseNullInput|" + dTocRule(GSON.fromJsonObject<TocRule>(null as String?).getOrNull()))
            rec(s, "parseStringNonObject|" + dTocRule(GSON.fromJsonObject<TocRule>("\"abc\"").getOrNull()))
            rec(s, "parseStringArray|" + dTocRule(GSON.fromJsonObject<TocRule>("\"[]\"").getOrNull()))
            rec(s, "parseDoubleEncoded|" + dTocRule(GSON.fromJsonObject<TocRule>(GSON.toJson(GSON.toJson(TOC_FULL))).getOrNull()))
        }

        // s05_content_rule: ContentRule 默认值 / 对象绑定 / JSON 字符串 primitive / null / 数组 / 字段类型 / 序列化 / parse
        run {
            val s = "s05_content_rule"
            rec(s, "defaults|" + dContentRule(ContentRule()))
            rec(s, "bindFull|" + dContentRule(GSON.fromJson(CONTENT_FULL, ContentRule::class.java)))
            rec(s, "fromJsonObject|" + dContentRule(GSON.fromJson(JsonParser.parseString(CONTENT_FULL), ContentRule::class.java)))
            rec(s, "partialUnknown|" + dContentRule(GSON.fromJson(CONTENT_PARTIAL, ContentRule::class.java)))
            rec(s, "primitiveString|" + dContentRule(GSON.fromJson(GSON.toJson(CONTENT_FULL), ContentRule::class.java)))
            rec(s, "nullLiteral|" + dContentRule(GSON.fromJson("null", ContentRule::class.java)))
            rec(s, "arrayLiteral|" + dContentRule(GSON.fromJson("[]", ContentRule::class.java)))
            rec(s, "fieldCoercion|" + dContentRule(GSON.fromJson(CONTENT_COERCE, ContentRule::class.java)))
            rec(s, "serialize|" + compactNoNulls(GSON.toJson(GSON.fromJson(CONTENT_FULL, ContentRule::class.java))))
            rec(s, "serializePartial|" + compactNoNulls(GSON.toJson(GSON.fromJson(CONTENT_PARTIAL, ContentRule::class.java))))
            rec(s, "parseObject|" + dContentRule(GSON.fromJsonObject<ContentRule>(CONTENT_FULL).getOrNull()))
            rec(s, "parseJsonString|" + dContentRule(GSON.fromJsonObject<ContentRule>(GSON.toJson(CONTENT_FULL)).getOrNull()))
            rec(s, "parseEmptyObject|" + dContentRule(GSON.fromJsonObject<ContentRule>("{}").getOrNull()))
            rec(s, "parseNullLiteral|" + dContentRule(GSON.fromJsonObject<ContentRule>("null").getOrNull()))
            rec(s, "parseArray|" + dContentRule(GSON.fromJsonObject<ContentRule>("[]").getOrNull()))
            rec(s, "parseNumber|" + dContentRule(GSON.fromJsonObject<ContentRule>("123").getOrNull()))
            rec(s, "parseBool|" + dContentRule(GSON.fromJsonObject<ContentRule>("true").getOrNull()))
            rec(s, "parseEmpty|" + dContentRule(GSON.fromJsonObject<ContentRule>("").getOrNull()))
            rec(s, "parseBad|" + dContentRule(GSON.fromJsonObject<ContentRule>("{").getOrNull()))
            rec(s, "parseNullInput|" + dContentRule(GSON.fromJsonObject<ContentRule>(null as String?).getOrNull()))
            rec(s, "parseStringNonObject|" + dContentRule(GSON.fromJsonObject<ContentRule>("\"abc\"").getOrNull()))
            rec(s, "parseStringArray|" + dContentRule(GSON.fromJsonObject<ContentRule>("\"[]\"").getOrNull()))
            rec(s, "parseDoubleEncoded|" + dContentRule(GSON.fromJsonObject<ContentRule>(GSON.toJson(GSON.toJson(CONTENT_FULL))).getOrNull()))
        }

        // s06_review_rule: ReviewRule 默认值 / 对象绑定 / JSON 字符串 primitive / null / 数组 / 字段类型 / 序列化 / parse
        run {
            val s = "s06_review_rule"
            rec(s, "defaults|" + dReviewRule(ReviewRule()))
            rec(s, "bindFull|" + dReviewRule(GSON.fromJson(REVIEW_FULL, ReviewRule::class.java)))
            rec(s, "fromJsonObject|" + dReviewRule(GSON.fromJson(JsonParser.parseString(REVIEW_FULL), ReviewRule::class.java)))
            rec(s, "partialUnknown|" + dReviewRule(GSON.fromJson(REVIEW_PARTIAL, ReviewRule::class.java)))
            rec(s, "primitiveString|" + dReviewRule(GSON.fromJson(GSON.toJson(REVIEW_FULL), ReviewRule::class.java)))
            rec(s, "nullLiteral|" + dReviewRule(GSON.fromJson("null", ReviewRule::class.java)))
            rec(s, "arrayLiteral|" + dReviewRule(GSON.fromJson("[]", ReviewRule::class.java)))
            rec(s, "fieldCoercion|" + dReviewRule(GSON.fromJson(REVIEW_COERCE, ReviewRule::class.java)))
            rec(s, "serialize|" + compactNoNulls(GSON.toJson(GSON.fromJson(REVIEW_FULL, ReviewRule::class.java))))
            rec(s, "serializePartial|" + compactNoNulls(GSON.toJson(GSON.fromJson(REVIEW_PARTIAL, ReviewRule::class.java))))
            rec(s, "parseObject|" + dReviewRule(GSON.fromJsonObject<ReviewRule>(REVIEW_FULL).getOrNull()))
            rec(s, "parseJsonString|" + dReviewRule(GSON.fromJsonObject<ReviewRule>(GSON.toJson(REVIEW_FULL)).getOrNull()))
            rec(s, "parseEmptyObject|" + dReviewRule(GSON.fromJsonObject<ReviewRule>("{}").getOrNull()))
            rec(s, "parseNullLiteral|" + dReviewRule(GSON.fromJsonObject<ReviewRule>("null").getOrNull()))
            rec(s, "parseArray|" + dReviewRule(GSON.fromJsonObject<ReviewRule>("[]").getOrNull()))
            rec(s, "parseNumber|" + dReviewRule(GSON.fromJsonObject<ReviewRule>("123").getOrNull()))
            rec(s, "parseBool|" + dReviewRule(GSON.fromJsonObject<ReviewRule>("true").getOrNull()))
            rec(s, "parseEmpty|" + dReviewRule(GSON.fromJsonObject<ReviewRule>("").getOrNull()))
            rec(s, "parseBad|" + dReviewRule(GSON.fromJsonObject<ReviewRule>("{").getOrNull()))
            rec(s, "parseNullInput|" + dReviewRule(GSON.fromJsonObject<ReviewRule>(null as String?).getOrNull()))
            rec(s, "parseStringNonObject|" + dReviewRule(GSON.fromJsonObject<ReviewRule>("\"abc\"").getOrNull()))
            rec(s, "parseStringArray|" + dReviewRule(GSON.fromJsonObject<ReviewRule>("\"[]\"").getOrNull()))
            rec(s, "parseDoubleEncoded|" + dReviewRule(GSON.fromJsonObject<ReviewRule>(GSON.toJson(GSON.toJson(REVIEW_FULL))).getOrNull()))
        }

        // s07_book_list_rule: BookListRule 接口的 10 个公共字段（经两个实现类投影）
        run {
            val s = "s07_book_list_rule"
            rec(s, "search|" + bookListProjection(SearchRule()))
            rec(s, "explore|" + bookListProjection(ExploreRule()))
        }
        println(render())
    }
}
