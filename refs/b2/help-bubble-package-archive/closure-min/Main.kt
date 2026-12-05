import io.legado.app.help.config.BubblePackageArchive
import java.io.File
import java.nio.file.Files
import java.util.zip.ZipException

/**
 * 上游 help/config/BubblePackageArchive.kt 的行为 harness。
 * 输入是入库的 zip fixtures（两侧读同一批字节），输出 "name=OK:..." 或 "name=ERR:消息"。
 */
private fun treeOf(dir: File): String {
    if (!dir.exists()) return "<absent>"
    return dir.walkTopDown().filter { it.isFile }.map { it.relativeTo(dir).path }.sorted().joinToString(",")
}

private fun run(name: String, body: () -> String): String {
    return try {
        name + "=" + body()
    } catch (error: ZipException) {
        name + "=ERR:not-a-zip"
    } catch (error: Exception) {
        name + "=ERR:" + (error.message ?: "no-message")
    }
}

private fun extractCase(fixtures: File, name: String, zipName: String, preCreate: Boolean = false): String = run(name) {
    val destination = Files.createTempDirectory("bubble-extract-").toFile()
    destination.delete()
    if (preCreate) destination.mkdirs()
    try {
        val result = BubblePackageArchive.extract(File(fixtures, zipName), destination)
        "OK:" + treeOf(destination) + "|manifest=" + result.manifestFile.name +
            "|count=" + result.entryCount + "|bytes=" + result.extractedBytes
    } finally {
        destination.deleteRecursively()
    }
}

fun main(args: Array<String>) {
    val fixtures = if (args.isNotEmpty()) File(args[0]) else File("cases/help-bubble-package-archive/fixtures")
    val rows = mutableListOf<String>()
    rows.add(extractCase(fixtures, "a1-ok", "ok.zip"))
    rows.add(extractCase(fixtures, "a2-nested", "nested.zip"))
    rows.add(extractCase(fixtures, "a3-missing-manifest", "no-manifest.zip"))
    rows.add(extractCase(fixtures, "a4-traversal", "traversal.zip"))
    rows.add(extractCase(fixtures, "a5-absolute", "absolute.zip"))
    rows.add(extractCase(fixtures, "a6-duplicate", "dup.zip"))
    rows.add(extractCase(fixtures, "a7-too-many", "many.zip"))
    rows.add(extractCase(fixtures, "a8-multi-manifest", "multi-manifest.zip"))
    rows.add(extractCase(fixtures, "a9-ratio", "ratio.zip"))
    rows.add(extractCase(fixtures, "a10-dest-exists", "ok.zip", preCreate = true))
    rows.add(run("c1-contains-ok") {
        File(fixtures, "ok.zip").inputStream().use { BubblePackageArchive.containsManifest(it).toString() }
    })
    rows.add(run("c2-contains-none") {
        File(fixtures, "no-manifest.zip").inputStream().use { BubblePackageArchive.containsManifest(it).toString() }
    })
    rows.add(run("c3-contains-nested") {
        File(fixtures, "traversal.zip").inputStream().use { BubblePackageArchive.containsManifest(it).toString() }
    })

    val out = StringBuilder("[{\"scenario\":\"bubblePackageArchive\",\"pages\":[")
    for ((index, text) in rows.withIndex()) {
        if (index > 0) out.append(",")
        out.append("{\"text\":\"").append(text.replace("\\", "\\\\").replace("\"", "\\\"")).append("\"}")
    }
    out.append("]}]")
    println(out.toString())
}
