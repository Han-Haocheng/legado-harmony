package me.ag2s.epublib.domain

import probe.Probe

class Author(val name: String? = null) {
    override fun toString(): String = name ?: ""
}

/** 上游 epublib.domain.Date：当前时间；替身固定串（TS 侧 newDate() 同值）。 */
class Date {
    override fun toString(): String = "E_DATE"
}

class TOCReference(val title: String?, val href: String)

open class Resource(val bytes: ByteArray?, val href: String)

class ResourceList {
    val items: MutableList<Resource> = mutableListOf()

    fun add(resource: Resource) {
        items.add(resource)
        Probe.record("epub.resource:" + resource.href)
    }

    fun addAll(resources: Collection<Resource>) {
        for (resource in resources) {
            items.add(resource)
            Probe.record("epub.resource:" + resource.href)
        }
    }
}

class Metadata {
    val titles: MutableList<String> = mutableListOf()
    val authors: MutableList<Author> = mutableListOf()
    var language: String? = null
    val dates: MutableList<Date> = mutableListOf()
    val publishers: MutableList<String> = mutableListOf()
    val descriptions: MutableList<String> = mutableListOf()
}

fun interface LazyResourceProvider {
    fun open(any: Any?): java.io.InputStream?
}

class FileResourceProvider(val dir: Any?) {
    override fun toString(): String = (dir ?: "null").toString()
}

open class LazyResource : Resource {
    constructor(provider: LazyResourceProvider, href: String) : super(null, href)
    constructor(fp: FileResourceProvider, href: String, originalHref: String) : super(null, href) {
        Probe.record("epub.image:parent=" + fp + "|href=" + href + "|original=" + originalHref)
    }
}

class EpubBook {
    var version: String = ""
        set(value) {
            field = value
            Probe.record("epub.version=" + value)
        }

    var metadata: Metadata? = null
        set(value) {
            field = value
            val m = value
            if (m == null) {
                Probe.record("epub.metadata|null")
            } else {
                Probe.record("epub.metadata|titles=" + join(m.titles) +
                    "|authors=" + m.authors.joinToString(",", "[", "]") +
                    "|language=" + (m.language ?: "null") +
                    "|dates=" + m.dates.joinToString(",", "[", "]") +
                    "|publishers=" + join(m.publishers) +
                    "|descriptions=" + m.descriptions.joinToString(",", "[", "]"))
            }
        }

    val resources: ResourceList = ResourceList()

    var coverImage: Resource? = null
        set(value) {
            field = value
            Probe.record("epub.cover:" + (value?.href ?: "null"))
        }

    init {
        Probe.record("epub.new")
    }

    fun addSection(title: String, resource: Resource): TOCReference {
        Probe.record("epub.section:" + title + "|" + resource.href)
        return TOCReference(title, resource.href)
    }

    fun addSection(parent: TOCReference, title: String, resource: Resource): TOCReference {
        Probe.record("epub.sectionUnder:" + parent.href + ":" + title + "|" + resource.href)
        return TOCReference(title, resource.href)
    }

    private fun join(list: List<String>): String = list.joinToString(",", "[", "]")
}
