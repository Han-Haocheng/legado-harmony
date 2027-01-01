package io.legado.app.lib.mobi

import android.util.SparseArray
import io.legado.app.lib.mobi.entities.Fragment
import io.legado.app.lib.mobi.entities.IndexData
import io.legado.app.lib.mobi.entities.IndexEntry
import io.legado.app.lib.mobi.entities.IndexTag
import io.legado.app.lib.mobi.entities.IndxHeader
import io.legado.app.lib.mobi.entities.KF8Pos
import io.legado.app.lib.mobi.entities.KF8Resource
import io.legado.app.lib.mobi.entities.NCX
import io.legado.app.lib.mobi.entities.Ptagx
import io.legado.app.lib.mobi.entities.Skeleton
import io.legado.app.lib.mobi.entities.TOC
import io.legado.app.lib.mobi.entities.TagxHeader
import io.legado.app.lib.mobi.entities.TagxTag

/**
 * lib/mobi 批 B3+B4 的 JVM golden harness —— 只产证据，不含被测逻辑。
 *
 * 输入全部在本文件钉死：字面量与列表常量，不读文件/时间/随机数，
 * 因此同一输入跑多少次都逐字节一致。每个 scenario 的每一行是一条 {text} 记录，
 * 形状与 verify-fidelity 默认契约一致：[{scenario, pages:[{text}]}]。
 *
 * 与 cases/mobi-b34/src/replay.ts 的场景/行一一对应（行文本两侧逐字相同）。
 * 唯一边界替身 = android.util.SparseArray（manual-extractions 内联 stub，s06/s07 契约行）。
 */
object Main {
    private val scenarios: LinkedHashMap<String, MutableList<String>> = LinkedHashMap()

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

    private fun nv(v: Int?): String = if (v == null) "<null>" else v.toString()

    private fun sv(v: String?): String = if (v == null) "<null>" else v

    private fun indxRow(h: IndxHeader): String =
        "magic=" + esc(h.magic) + "|length=" + h.length + "|type=" + h.type + "|idxt=" + h.idxt +
            "|numRecords=" + h.numRecords + "|encoding=" + h.encoding + "|language=" + h.language +
            "|total=" + h.total + "|ordt=" + h.ordt + "|ligt=" + h.ligt + "|numLigt=" + h.numLigt +
            "|numCncx=" + h.numCncx

    private fun s01() {
        val s = "s01_indx_header"
        rec(s, "a=" + indxRow(IndxHeader("INDX", 192, 0, 20, 4, 65001, 9, 13, 0, 16, 2, 1)))
        rec(s, "b=" + indxRow(IndxHeader("TAGX", -1, 2147483647, 0, -2147483648, 0, -1, 0, -1, 0, -1, 0)))
        rec(s, "c=" + indxRow(IndxHeader("", 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)))
    }

    private fun tagxHeaderRow(h: TagxHeader): String =
        "magic=" + esc(h.magic) + "|length=" + h.length + "|numControlBytes=" + h.numControlBytes

    private fun s02() {
        val s = "s02_tagx_header"
        rec(s, "a=" + tagxHeaderRow(TagxHeader("TAGX", 36, 4)))
        rec(s, "b=" + tagxHeaderRow(TagxHeader("", -1, 65535)))
    }

    private fun tagxTagRow(t: TagxTag): String =
        "tag=" + t.tag + "|numValues=" + t.numValues + "|bitmask=" + t.bitmask + "|controlByte=" + t.controlByte

    private fun s03() {
        val s = "s03_tagx_tag"
        rec(s, "a=" + tagxTagRow(TagxTag(1, 1, 0, 0)))
        rec(s, "b=" + tagxTagRow(TagxTag(255, -1, 65535, 4)))
        rec(s, "c=" + tagxTagRow(TagxTag(0, 2147483647, -2147483648, 255)))
    }

    private fun ptagxRow(p: Ptagx): String =
        "tag=" + p.tag + "|tagValueCount=" + p.tagValueCount + "|valueCount=" + nv(p.valueCount) +
            "|valueBytes=" + nv(p.valueBytes)

    private fun s04() {
        val s = "s04_ptagx"
        rec(s, "a=" + ptagxRow(Ptagx(1, 2, 3, 4)))
        rec(s, "b=" + ptagxRow(Ptagx(3, 1, null, 7)))
        rec(s, "c=" + ptagxRow(Ptagx(4, 5, 2, null)))
        rec(s, "d=" + ptagxRow(Ptagx(0, 0, null, null)))
        rec(s, "e=" + ptagxRow(Ptagx(-1, 2147483647, -5, null)))
    }

    private fun indexTagRow(t: IndexTag): String =
        "tagId=" + t.tagId + "|tagValues=" + t.tagValues.joinToString(",")

    private fun s05() {
        val s = "s05_index_tag"
        rec(s, "a=" + indexTagRow(IndexTag(1, listOf(10, 20, 30))))
        rec(s, "b=" + indexTagRow(IndexTag(6, emptyList())))
        rec(s, "c=" + indexTagRow(IndexTag(-1, listOf(0, -1, 2147483647, -2147483648))))
        rec(s, "d=" + indexTagRow(IndexTag(23, listOf(7))))
    }

    private fun valuesOf(t: IndexTag?): String =
        if (t == null) "<null>" else t.tagValues.joinToString("/")

    private fun s06() {
        val s = "s06_index_entry_sparse_contract"
        val tagMap = SparseArray<IndexTag>()
        tagMap.put(1, IndexTag(1, listOf(10)))
        tagMap.put(21, IndexTag(21, listOf(1, 2)))
        tagMap.put(3, IndexTag(3, listOf(7)))
        tagMap.put(-1, IndexTag(-1, listOf(9)))
        tagMap.put(65536, IndexTag(65536, listOf(4)))
        val tags = listOf(
            IndexTag(1, listOf(10)),
            IndexTag(21, listOf(1, 2)),
            IndexTag(3, listOf(7)),
            IndexTag(-1, listOf(9)),
            IndexTag(65536, listOf(4))
        )
        val entry = IndexEntry("entryA", tags, tagMap)
        rec(s, "label=" + entry.label)
        rec(s, "tags=" + entry.tags.joinToString(";") { it.tagId.toString() + ":" + it.tagValues.joinToString("/") })
        rec(s, "size=" + entry.tagMap.size())
        rec(s, "get1=" + valuesOf(entry.tagMap.get(1)))
        rec(s, "get3=" + valuesOf(entry.tagMap.get(3)))
        rec(s, "get21=" + valuesOf(entry.tagMap.get(21)))
        rec(s, "get-1=" + valuesOf(entry.tagMap.get(-1)))
        rec(s, "get65536=" + valuesOf(entry.tagMap.get(65536)))
        rec(s, "missing=" + valuesOf(entry.tagMap.get(2)))
        entry.tagMap.put(3, IndexTag(3, listOf(99)))
        rec(s, "overwrite3=" + valuesOf(entry.tagMap.get(3)) + " size=" + entry.tagMap.size())
        val keys = (0 until entry.tagMap.size()).map { entry.tagMap.keyAt(it) }
        rec(s, "asc=" + keys.joinToString(",") { k -> k.toString() + ":" + valuesOf(entry.tagMap.get(k)) })
        val empty = IndexEntry("empty", emptyList(), SparseArray<IndexTag>())
        rec(s, "empty size=" + empty.tagMap.size() + " get1=" + valuesOf(empty.tagMap.get(1)))
    }

    private fun s07() {
        val s = "s07_index_data_sparse_contract"
        val e1 = IndexEntry("c1", listOf(IndexTag(3, listOf(0))), SparseArray<IndexTag>())
        val e2 = IndexEntry("c2", listOf(IndexTag(3, listOf(1))), SparseArray<IndexTag>())
        val cncx = SparseArray<String>()
        cncx.put(0, "alpha")
        cncx.put(1, "中文")
        cncx.put(65535, "max16")
        cncx.put(65536, "over16")
        cncx.put(131077, "offset5")
        cncx.put(-1, "neg")
        val data = IndexData(listOf(e1, e2), cncx)
        rec(s, "table=" + data.table.joinToString(";") { it.label + ":" + it.tagMap.size() + ":" + it.tags[0].tagValues.joinToString("/") })
        rec(s, "size=" + data.cncx.size())
        rec(s, "get0=" + sv(data.cncx.get(0)))
        rec(s, "get1=" + sv(data.cncx.get(1)))
        rec(s, "get65535=" + sv(data.cncx.get(65535)))
        rec(s, "get65536=" + sv(data.cncx.get(65536)))
        rec(s, "get131077=" + sv(data.cncx.get(131077)))
        rec(s, "get-1=" + sv(data.cncx.get(-1)))
        rec(s, "missing=" + sv(data.cncx.get(2)))
        data.cncx.put(0, "alpha2")
        rec(s, "overwrite0=" + sv(data.cncx.get(0)) + " size=" + data.cncx.size())
        val keys = (0 until data.cncx.size()).map { data.cncx.keyAt(it) }
        rec(s, "asc=" + keys.joinToString(",") { k -> k.toString() + ":" + sv(data.cncx.get(k)) })
        val empty = IndexData(emptyList(), SparseArray<String>())
        rec(s, "empty table=" + empty.table.size + " cncx=" + empty.cncx.size() + " get0=" + sv(empty.cncx.get(0)))
    }

    private fun skeletonRow(k: Skeleton): String =
        "index=" + k.index + "|name=" + esc(k.name) + "|numFrag=" + k.numFrag +
            "|offset=" + k.offset + "|length=" + k.length

    private fun s08() {
        val s = "s08_skeleton"
        rec(s, "a=" + skeletonRow(Skeleton(0, "skel0", 2, 100, 50)))
        rec(s, "b=" + skeletonRow(Skeleton(-1, "", -2, 2147483647, -2147483648)))
        rec(s, "c=" + skeletonRow(Skeleton(1, "带 空格\"引号", 0, 0, 0)))
    }

    private fun fragmentRow(f: Fragment): String =
        "insertOffset=" + f.insertOffset + "|selector=" + esc(f.selector) + "|index=" + f.index +
            "|offset=" + f.offset + "|length=" + f.length

    private fun s09() {
        val s = "s09_fragment"
        rec(s, "a=" + fragmentRow(Fragment(10, "#frag1", 0, 20, 5)))
        rec(s, "b=" + fragmentRow(Fragment(-1, "", -2, 65535, 0)))
    }

    private fun kf8PosRow(p: KF8Pos): String = "fid=" + p.fid + "|offset=" + p.offset

    private fun s10() {
        val s = "s10_kf8_pos"
        rec(s, "a=" + kf8PosRow(KF8Pos(1, 0)))
        rec(s, "b=" + kf8PosRow(KF8Pos(-1, 2147483647)))
    }

    private fun kf8ResourceRow(r: KF8Resource): String =
        "resourceType=" + esc(r.resourceType) + "|id=" + r.id + "|type=" + esc(r.type)

    private fun s11() {
        val s = "s11_kf8_resource"
        rec(s, "a=" + kf8ResourceRow(KF8Resource("image", 1, "image/jpeg")))
        rec(s, "b=" + kf8ResourceRow(KF8Resource("", -1, "")))
        rec(s, "c=" + kf8ResourceRow(KF8Resource("text", 2147483647, "application/xhtml+xml")))
    }

    private fun ncxChildren(cs: List<NCX>?): String =
        if (cs == null) "<null>"
        else "[" + cs.joinToString(";") { c -> c.index.toString() + ":" + esc(c.label) + ":" + (c.children?.size?.toString() ?: "<null>") } + "]"

    private fun ncxRow(n: NCX): String =
        "index=" + n.index + "|offset=" + nv(n.offset) + "|size=" + nv(n.size) + "|label=" + esc(n.label) +
            "|headingLevel=" + nv(n.headingLevel) + "|pos=" + (n.pos?.joinToString("/") ?: "<null>") +
            "|parent=" + nv(n.parent) + "|firstChild=" + nv(n.firstChild) + "|lastChild=" + nv(n.lastChild) +
            "|children=" + ncxChildren(n.children)

    private fun s12() {
        val s = "s12_ncx"
        val default = NCX(0, 0, 0, "Chapter 1", 1, listOf(0), null, null, null)
        rec(s, "default=" + ncxRow(default))
        val grand = NCX(3, 5, 6, "子2.1", 3, listOf(9), 2, null, null, emptyList())
        val child1 = NCX(2, null, null, "子1", null, null, 1, null, null)
        val child2 = NCX(2, 100, 50, "子2", 2, listOf(1, 2), 1, 3, 3, listOf(grand))
        val full = NCX(1, 100, 50, "书名\"一\"", 2, listOf(1, 2, 3), 0, 2, 3, listOf(child1, child2))
        rec(s, "full=" + ncxRow(full))
        val nulls = NCX(-1, null, null, "", null, null, null, null, null)
        rec(s, "nulls=" + ncxRow(nulls))
        val boundaries = NCX(2147483647, -1, 65535, "x", 0, emptyList(), -1, 65535, 0)
        rec(s, "boundaries=" + ncxRow(boundaries))
        val mutable = NCX(4, 1, 2, "m", 1, null, null, null, null)
        rec(s, "mutate-before=" + ncxChildren(mutable.children))
        mutable.children = listOf(child1, child2)
        rec(s, "mutate-after=" + ncxChildren(mutable.children))
        mutable.children = null
        rec(s, "mutate-null=" + ncxChildren(mutable.children))
    }

    private fun tocRow(t: TOC): String =
        "label=" + esc(t.label) + "|href=" + esc(t.href) + "|subitems=" +
            (t.subitems?.let { subs -> "[" + subs.joinToString(";") { tocRow(it) } + "]" } ?: "<null>")

    private fun s13() {
        val s = "s13_toc"
        rec(s, "a=" + tocRow(TOC("Ch1", "ch1.xhtml")))
        rec(s, "b=" + tocRow(TOC("Ch2", "ch2.xhtml", listOf(
            TOC("2.1", "ch2.xhtml#s1"),
            TOC("2.1.1", "ch2.xhtml#s1", emptyList())
        ))))
        rec(s, "c=" + tocRow(TOC("", "")))
        rec(s, "d=" + tocRow(TOC("Ch3", "ch3.xhtml", null)))
        rec(s, "e=" + tocRow(TOC("书名\"一\"", "ch1.xhtml#a&b")))
    }

    private fun render(): String {
        val sb = StringBuilder("[")
        var first = true
        for ((name, rows) in scenarios) {
            if (!first) {
                sb.append(',')
            }
            first = false
            sb.append("{\"scenario\":\"").append(esc(name)).append("\",\"pages\":[")
            for (i in rows.indices) {
                if (i > 0) {
                    sb.append(',')
                }
                sb.append("{\"text\":\"").append(esc(rows[i])).append("\"}")
            }
            sb.append("]}")
        }
        sb.append(']')
        return sb.toString()
    }

    @JvmStatic
    fun main(args: Array<String>) {
        s01()
        s02()
        s03()
        s04()
        s05()
        s06()
        s07()
        s08()
        s09()
        s10()
        s11()
        s12()
        s13()
        println(render())
    }
}
