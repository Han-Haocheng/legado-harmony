package io.legado.app.help

import android.content.Context
import android.net.Uri
import io.legado.app.fontstub.FontStubState
import io.legado.app.utils.FileDoc
import java.io.File
import java.nio.file.Files
import kotlin.coroutines.Continuation
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.startCoroutine

/**
 * 闭包内 harness：驱动 FontLoader（上游 pin 2e2c63c3 的 FontLoader.kt 真身）跑确定性场景。
 * 临时目录只做输入/输出载体；日志里的临时根路径归一化为 <ROOT>；列表输出按名称排序。
 */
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

    private fun <T> runBlockingStub(block: suspend () -> T): T {
        var holder: Result<T>? = null
        block.startCoroutine(Continuation<T>(EmptyCoroutineContext) { holder = it })
        val got = holder ?: error("harness: suspend 块未同步完成")
        return got.getOrThrow()
    }
    private fun norm(s: String, root: File): String = s.replace(root.path, "<ROOT>")
    private fun names(fonts: List<FileDoc>): String = fonts.map { it.name + ":" + it.isDir }.sorted().joinToString(",")
    private fun logsText(root: File): String = FontStubState.logs.map { norm(it, root) }.joinToString("||")

    private fun resetStub() {
        FontStubState.logs.clear()
        FontStubState.treeQueriedDocIds.clear()
        FontStubState.treeQueriedTreeIds.clear()
        FontStubState.docFileQueriedUris.clear()
        FontStubState.openedStreams.clear()
        FontStubState.singleNames.clear()
        FontStubState.singleThrows.clear()
        FontStubState.streams.clear()
        FontStubState.documentIds.clear()
        FontStubState.treeIds.clear()
        FontStubState.treeChildrenByDocId.clear()
        FontStubState.documentFileChildren.clear()
    }

    private fun doc(name: String, isDir: Boolean = false): FileDoc =
        FileDoc(name, isDir, 1L, 2L, Uri.parse("content://doc/" + name))

    private fun dirNames(dir: File): String =
        (dir.listFiles() ?: emptyArray()).map { it.name }.sorted().joinToString(",")

    @JvmStatic
    fun main(args: Array<String>) {
        val root = Files.createTempDirectory("help-h6-fl-").toFile()
        val ctx = Context()
        try {
            // s01 isFontFileName 正则矩阵
            run {
                val probe = listOf(
                    ".ttf", ".otf", "a.ttf", "a.OTF", "a.Ttf", "a.woff", "a.ttf.txt", "ttf",
                    "a.otf1", "a.ttf/", "a\n.ttf", "  .ttf", "a.", "x.oTf"
                )
                rec("s01_is_font_name", "count=" + probe.size)
                probe.forEach { n -> rec("s01_is_font_name", "is(" + n + ")=" + isFontFileName(n)) }
            }

            // s02 listFontFilesInDir：目录/缺失/文件/空目录
            run {
                val dir = File(root, "fonts")
                dir.mkdirs()
                File(dir, "b.ttf").writeText("bb")
                File(dir, "a.otf").writeText("aa")
                File(dir, "c.woff").writeText("cc")
                File(dir, "d.TTF").writeText("dd")
                File(dir, "dir.ttf").mkdirs()
                File(dir, "e.txt").writeText("ee")
                val listed = listFontFilesInDir(dir)
                rec("s02_list_dir", "dir=" + (if (listed == null) "null" else listed.map { it.name }.sorted().joinToString(",")))
                rec("s02_list_dir", "missing=" + listFontFilesInDir(File(root, "missing")))
                rec("s02_list_dir", "file=" + listFontFilesInDir(File(dir, "c.woff")))
                val empty = File(root, "empty")
                empty.mkdirs()
                val listedEmpty = listFontFilesInDir(empty)
                rec("s02_list_dir", "empty=" + (if (listedEmpty == null) "null" else "size=" + listedEmpty.size))
            }

            // s03 scanFontFiles(folderUri=null)：私有字体目录 + 空配置 + fontDir 名
            run {
                resetStub()
                val ext = File(root, "ext")
                File(ext, "font").mkdirs()
                File(ext, "font/priv1.ttf").writeText("p1")
                File(ext, "font/priv2.otf").writeText("p22")
                File(ext, "font/note.txt").writeText("n")
                File(ext, "font/sub.ttf").mkdirs()
                FontStubState.externalFilesDir = ext
                rec("s03_scan_null_folder", "fontDir=" + fontDir(ctx)?.name)
                FontStubState.externalFilesDir = null
                rec("s03_scan_null_folder", "fontDir.null=" + fontDir(ctx))
                FontStubState.externalFilesDir = ext
                val result = scanFontFiles(ctx, null)
                rec("s03_scan_null_folder", "folder=" + result.folder.javaClass.simpleName)
                rec("s03_scan_null_folder", "fonts=" + names(result.fontFiles))
                rec("s03_scan_null_folder", "logs=" + logsText(root))
            }

            // s04 scanFontFiles(file:// 目录)：配置文件夹优先 + 同名合并
            run {
                resetStub()
                val ext = File(root, "ext2")
                File(ext, "font").mkdirs()
                File(ext, "font/priv1.ttf").writeText("12")
                File(ext, "font/priv2.otf").writeText("p2")
                File(ext, "font/note.txt").writeText("n")
                FontStubState.externalFilesDir = ext
                val folder = File(root, "folder")
                folder.mkdirs()
                File(folder, "priv1.ttf").writeText("12345")
                File(folder, "extra.otf").writeText("ex")
                File(folder, "readme.txt").writeText("r")
                File(folder, "X.TTF").writeText("x")
                File(folder, "sub.ttf").mkdirs()
                val result = scanFontFiles(ctx, Uri.fromFile(folder))
                rec("s04_scan_file_folder", "folder=" + result.folder.javaClass.simpleName)
                rec("s04_scan_file_folder", "fonts=" + names(result.fontFiles))
                rec("s04_scan_file_folder", "priv1Size=" + result.fontFiles.first { it.name == "priv1.ttf" }.size)
                rec("s04_scan_file_folder", "logs=" + logsText(root))
            }

            // s05 不可读目录：不存在路径 / 指向文件
            run {
                resetStub()
                val ext = File(root, "ext3")
                File(ext, "font").mkdirs()
                File(ext, "font/priv.ttf").writeText("p")
                FontStubState.externalFilesDir = ext
                val missing = scanFontFiles(ctx, Uri.parse("file:///no/such/dir"))
                rec("s05_unreadable", "missing.folder=" + missing.folder.javaClass.simpleName)
                rec("s05_unreadable", "missing.fonts=" + names(missing.fontFiles))
                rec("s05_unreadable", "missing.logs=" + logsText(root))
                resetStub()
                FontStubState.externalFilesDir = ext
                val fileDir = File(root, "not-a-dir.txt")
                fileDir.writeText("x")
                val notDir = scanFontFiles(ctx, Uri.fromFile(fileDir))
                rec("s05_unreadable", "notDir.folder=" + notDir.folder.javaClass.simpleName)
                rec("s05_unreadable", "notDir.fonts=" + names(notDir.fontFiles))
                rec("s05_unreadable", "notDir.logs=" + logsText(root))
            }

            // s06 空目录（file://）：folder=Loaded(空)，字体回落私有
            run {
                resetStub()
                val ext = File(root, "ext4")
                File(ext, "font").mkdirs()
                File(ext, "font/priv.otf").writeText("p")
                FontStubState.externalFilesDir = ext
                val emptyDir = File(root, "empty2")
                emptyDir.mkdirs()
                val result = scanFontFiles(ctx, Uri.fromFile(emptyDir))
                rec("s06_empty_folder", "folder=" + result.folder.javaClass.simpleName)
                rec("s06_empty_folder", "fonts=" + names(result.fontFiles))
                rec("s06_empty_folder", "logs=" + logsText(root))
            }

            // s07 content:// tree：documentId → treeDocumentId → DocumentFile 三取法
            run {
                val ext = File(root, "ext5")
                File(ext, "font").mkdirs()
                File(ext, "font/priv.ttf").writeText("p")
                FontStubState.externalFilesDir = ext
                val uri = "content://provider/tree/root"
                // A: documentId 命中（标量 + 非字体 + 目录 + 大小写）
                resetStub()
                FontStubState.externalFilesDir = ext
                FontStubState.documentIds[uri] = "doc-1"
                FontStubState.treeIds[uri] = "tree-1"
                FontStubState.treeChildrenByDocId["doc-1"] = listOf(doc("张.ttf"), doc("dir.ttf", true), doc("x.txt"), doc("b.OTF"))
                FontStubState.treeChildrenByDocId["tree-1"] = listOf(doc("tree.ttf"))
                val ra = scanFontFiles(ctx, Uri.parse(uri))
                rec("s07_content_tree", "A.folder=" + ra.folder.javaClass.simpleName)
                rec("s07_content_tree", "A.fonts=" + names(ra.fontFiles))
                rec("s07_content_tree", "A.docIds=" + FontStubState.treeQueriedDocIds.joinToString(","))
                rec("s07_content_tree", "A.docFileUris=" + FontStubState.docFileQueriedUris.joinToString(","))
                rec("s07_content_tree", "A.logs=" + logsText(root))
                // B: documentId 抛错 → treeDocumentId 命中
                resetStub()
                FontStubState.externalFilesDir = ext
                FontStubState.documentIds[uri] = "doc-1"
                FontStubState.treeIds[uri] = "tree-1"
                FontStubState.treeChildrenByDocId["tree-1"] = listOf(doc("doc.ttf"))
                val rb = scanFontFiles(ctx, Uri.parse(uri))
                rec("s07_content_tree", "B.folder=" + rb.folder.javaClass.simpleName)
                rec("s07_content_tree", "B.fonts=" + names(rb.fontFiles))
                rec("s07_content_tree", "B.docIds=" + FontStubState.treeQueriedDocIds.joinToString(","))
                rec("s07_content_tree", "B.logs=" + logsText(root))
                // C: 前两取法抛错 → DocumentFile.listFiles 返回空表 → Empty
                resetStub()
                FontStubState.externalFilesDir = ext
                FontStubState.documentIds[uri] = "doc-1"
                FontStubState.treeIds[uri] = "tree-1"
                FontStubState.documentFileChildren[uri] = emptyList()
                val rc = scanFontFiles(ctx, Uri.parse(uri))
                rec("s07_content_tree", "C.folder=" + rc.folder.javaClass.simpleName)
                rec("s07_content_tree", "C.fonts=" + names(rc.fontFiles))
                rec("s07_content_tree", "C.docFileUris=" + FontStubState.docFileQueriedUris.joinToString(","))
                rec("s07_content_tree", "C.logs=" + logsText(root))
                // D: 三取法全抛错 → Unreadable
                resetStub()
                FontStubState.externalFilesDir = ext
                FontStubState.documentIds[uri] = "doc-1"
                FontStubState.treeIds[uri] = "tree-1"
                val rd = scanFontFiles(ctx, Uri.parse(uri))
                rec("s07_content_tree", "D.folder=" + rd.folder.javaClass.simpleName)
                rec("s07_content_tree", "D.fonts=" + names(rd.fontFiles))
                rec("s07_content_tree", "D.docFileUris=" + FontStubState.docFileQueriedUris.joinToString(","))
                rec("s07_content_tree", "D.logs=" + logsText(root))
                // E: documentId 返回空表 → 继续试 treeDocumentId
                resetStub()
                FontStubState.externalFilesDir = ext
                FontStubState.documentIds[uri] = "doc-1"
                FontStubState.treeIds[uri] = "tree-1"
                FontStubState.treeChildrenByDocId["doc-1"] = emptyList()
                FontStubState.treeChildrenByDocId["tree-1"] = listOf(doc("e.otf"))
                val re = scanFontFiles(ctx, Uri.parse(uri))
                rec("s07_content_tree", "E.folder=" + re.folder.javaClass.simpleName)
                rec("s07_content_tree", "E.fonts=" + names(re.fontFiles))
                rec("s07_content_tree", "E.docIds=" + FontStubState.treeQueriedDocIds.joinToString(","))
                rec("s07_content_tree", "E.logs=" + logsText(root))
            }

            // s08 importFontFiles：名字判定 / 流失败 / displayName 规则 / 嵌套名取 basename
            run {
                resetStub()
                val ext = File(root, "ext6")
                ext.mkdirs()
                FontStubState.externalFilesDir = ext
                val u1 = "content://p/a.ttf"
                val u2 = "content://p/b.otf"
                val u3 = "content://p/c.txt"
                val u4 = "content://p/d.ttf"
                val u5 = "content://p/sub/e.ttf"
                val u6 = "content://p/f.TTF"
                val u7 = "content://p/z.ttf"
                FontStubState.singleNames[u1] = "a.ttf"
                FontStubState.streams[u1] = "AAAA".toByteArray()
                FontStubState.singleNames[u2] = "b.otf"
                FontStubState.streams[u2] = null
                FontStubState.singleNames[u3] = "c.txt"
                FontStubState.streams[u3] = "C".toByteArray()
                FontStubState.singleThrows.add(u4)
                FontStubState.singleNames[u5] = "nested/e.ttf"
                FontStubState.streams[u5] = "EEEE".toByteArray()
                FontStubState.singleNames[u6] = "f.TTF"
                FontStubState.streams[u6] = "FFFF".toByteArray()
                FontStubState.streams[u7] = "ZZZZ".toByteArray()
                val imported = importFontFiles(ctx, listOf(u1, u2, u3, u4, u5, u6, u7).map { Uri.parse(it) })
                val fontDir = File(ext, "font")
                rec("s08_import_fonts", "imported=" + imported)
                rec("s08_import_fonts", "dirExists=" + fontDir.isDirectory)
                rec("s08_import_fonts", "files=" + dirNames(fontDir))
                for (n in listOf("a.ttf", "e.ttf", "f.TTF", "z.ttf")) rec("s08_import_fonts", "content." + n + "=" + File(fontDir, n).readText())
                rec("s08_import_fonts", "logs=" + logsText(root))
                rec("s08_import_fonts", "opened=" + FontStubState.openedStreams.joinToString(","))
                // mkdir 失败（filesDir 指向一个文件）→ 0 + 日志
                resetStub()
                val notDir = File(root, "notadir")
                notDir.writeText("x")
                FontStubState.externalFilesDir = notDir
                val failed = importFontFiles(ctx, listOf(Uri.parse(u1)))
                rec("s08_import_fonts", "mkdirFail=" + failed)
                rec("s08_import_fonts", "mkdirFail.logs=" + logsText(root))
                // externalFilesDir=null → fontDir null → 0（无日志）
                resetStub()
                FontStubState.externalFilesDir = null
                val noDir = importFontFiles(ctx, listOf(Uri.parse(u1)))
                rec("s08_import_fonts", "noDir=" + noDir)
                rec("s08_import_fonts", "noDir.logs=" + logsText(root))
            }
        } finally {
            root.deleteRecursively()
        }
        println(render())
    }
}
