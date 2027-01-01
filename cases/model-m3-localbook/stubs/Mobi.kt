package io.legado.app.lib.mobi

import io.legado.app.lib.mobi.entities.TOC
import java.io.InputStream

/** [case-glue] 边界替身：lib/mobi 的读方向模型（只覆盖 MobiFile 用到的成员）。 */
data class MobiMetadata(val title: String = "", val author: List<String> = emptyList(), val description: String = "")

open class MobiBook {
    var toc: List<TOC>? = null
    var coverBytes: ByteArray? = null
    var metadata: MobiMetadata = MobiMetadata()
    open fun getCover(): ByteArray? = coverBytes
}

class KF6Section(val index: Int, val href: String, var next: KF6Section? = null, val end: Int = 0)

class KF6Book : MobiBook() {
    var sections: List<KF6Section> = emptyList()
    var sectionIdMap: Map<Int, List<TOC>> = emptyMap()
    var sectionTexts: Map<String, String> = emptyMap()
    var resources: Map<String, ByteArray> = emptyMap()
    fun getSectionText(section: KF6Section): String = sectionTexts[section.href] ?: ""
    fun getSectionByHref(href: String): KF6Section? {
        val pos = href.substringAfter("filepos:", "").toIntOrNull() ?: return null
        for (i in sections.indices) {
            if (sections[i].end > pos) return sections[i]
        }
        return null
    }
    fun getResourceByHref(href: String): ByteArray? = resources[href]
}

class Fragment(val index: Int)
class KF8Pos(val fid: Int, val offset: Int)

class KF8Section(val index: Int, val href: String, var next: KF8Section? = null,
    val frags: List<Fragment> = emptyList(), val linear: Boolean = true)

class KF8Book : MobiBook() {
    var sections: List<KF8Section> = emptyList()
    var sectionIdMap: Map<Int, List<TOC>> = emptyMap()
    var sectionTexts: Map<String, String> = emptyMap()
    var textsByHref: Map<String, String> = emptyMap()
    var posByHref: Map<String, KF8Pos> = emptyMap()
    var flowTexts: Map<String, String> = emptyMap()
    var resources: Map<String, ByteArray> = emptyMap()
    fun getSectionText(section: KF8Section): String = sectionTexts[section.href] ?: ""
    fun getSectionByHref(href: String): KF8Section? {
        val pos = parsePosURI(href) ?: return null
        return sections.firstOrNull { s -> s.frags.any { it.index == pos.fid } }
    }
    fun getTextByHref(href: String, nextHref: String): String =
        textsByHref[href + "|" + nextHref] ?: (sectionTexts[href] ?: "")
    fun parsePosURI(href: String): KF8Pos? {
        val m = Regex("kindle:pos:fid:(\\w+):off:(\\w+)").find(href) ?: return null
        return KF8Pos(m.groupValues[1].toInt(32), m.groupValues[2].toInt(32))
    }
    fun getFlowText(href: String): String? = flowTexts[href]
    fun getResourceByHref(href: String): ByteArray? = resources[href]
}

class MobiReader {
    fun readMobi(pfd: android.os.ParcelFileDescriptor): MobiBook? = mobiByPath[pfd.path]
    companion object {
        val mobiByPath = HashMap<String, MobiBook?>()
    }
}
