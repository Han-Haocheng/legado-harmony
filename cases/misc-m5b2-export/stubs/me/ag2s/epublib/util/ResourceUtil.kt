package me.ag2s.epublib.util

import me.ag2s.epublib.domain.Resource
import probe.Probe

object ResourceUtil {
    fun createPublicResource(
        name: String,
        author: String,
        intro: String?,
        kind: String?,
        wordCount: String?,
        text: String,
        href: String,
    ): Resource {
        Probe.record("epub.publicResource:" + href + "|name=" + name + "|author=" + author +
            "|intro=" + (intro ?: "null") + "|kind=" + (kind ?: "null") +
            "|wordCount=" + (wordCount ?: "null") + "|text=" + Probe.esc(text))
        return Resource(text.toByteArray(Charsets.UTF_8), href)
    }

    fun createChapterResource(
        title: String,
        content: String,
        contentModel: String,
        href: String,
    ): Resource {
        Probe.record("epub.chapterResource:" + href + "|title=" + title +
            "|content=" + Probe.esc(content) + "|contentModel=" + Probe.esc(contentModel))
        return Resource(content.toByteArray(Charsets.UTF_8), href)
    }
}
