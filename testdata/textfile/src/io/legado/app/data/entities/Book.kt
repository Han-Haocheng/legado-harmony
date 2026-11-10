package io.legado.app.data.entities

import java.nio.charset.Charset

/**
 * 上游 io.legado.app.data.entities.Book 的**可编译最小集**：只保留 TextFile 分章/读取用到的字段。
 *
 * 与上游的差异都是平台边界剥离，不参与分章与正文逻辑：
 *  - 去掉 Room / Parcelize 注解、BaseBook 继承、ReadConfig 聚合、GSON 字段与全部 dao 调用。
 *  - config.splitLongChapter → 直接字段 splitLongChapter（保留同名方法 getSplitLongChapter()）。
 *  - isLocalModified()（上游比较文件 mtime 与 latestChapterTime）→ 由 localModified 字段注入。
 *  - fileCharset() 里的 charset(name) 在上游仓库内解析不到定义（见 README「上游疑点」），
 *    这里按唯一合理语义补为 Charset.forName(name)。
 */
class Book(
    var bookUrl: String = "",
    var originName: String = "",
    var name: String = "",
    var charset: String? = null,
    var tocUrl: String = "",
    var intro: String? = null,
    var wordCount: String? = null,
    var latestChapterTime: Long = 0L,
    var isLocal: Boolean = false,
    var kind: String? = null,
    private var splitLongChapterFlag: Boolean = false,
    var localModified: Boolean = false,
) {

    fun fileCharset(): Charset {
        return charset(charset ?: "UTF-8")
    }

    fun setSplitLongChapter(limitLongContent: Boolean) {
        splitLongChapterFlag = limitLongContent
    }

    fun getSplitLongChapter(): Boolean {
        return splitLongChapterFlag
    }

    fun isLocalModified(): Boolean {
        return localModified
    }
}

/** 上游 Book.fileCharset() 里未定义的 charset(name)，按语义补为 Charset.forName。 */
internal fun charset(name: String): Charset = Charset.forName(name)
