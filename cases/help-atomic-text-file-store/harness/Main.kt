import io.legado.app.help.config.AtomicTextFileStore
import java.io.File
import java.nio.file.Files

/**
 * 上游 help/config/AtomicTextFileStore.kt 的行为 harness。
 * 每个场景在独立临时目录里跑，把目录内的文件（名=内容）按名排序打成一行；期望值不在这里。
 */
private fun dump(dir: File): String {
    val files = dir.listFiles()?.sortedBy { it.name } ?: emptyList()
    return files.joinToString("|") { it.name + "=" + (if (it.isFile) it.readText() else "<dir>") }
}

private fun scenario(name: String, body: (File) -> String): String {
    val dir = Files.createTempDirectory("atfs-").toFile()
    try {
        return name + ":" + body(dir)
    } finally {
        dir.deleteRecursively()
    }
}

fun main() {
    val rows = mutableListOf<String>()

    rows.add(scenario("s1-fresh") { dir ->
        val store = AtomicTextFileStore(File(dir, "cfg.json"))
        store.writeVerified("{\"a\":1}") { it.contains("\"a\"") }
        "target=" + File(dir, "cfg.json").readText() + "|dir=" + dump(dir)
    })

    rows.add(scenario("s2-overwrite") { dir ->
        val target = File(dir, "cfg.json")
        target.writeText("old")
        val store = AtomicTextFileStore(target)
        store.writeVerified("new") { it == "new" }
        "target=" + target.readText() + "|dir=" + dump(dir)
    })

    rows.add(scenario("s3-verify-fail") { dir ->
        val target = File(dir, "cfg.json")
        target.writeText("old")
        val store = AtomicTextFileStore(target)
        val message = try {
            store.writeVerified("new") { false }
            "no-throw"
        } catch (error: Exception) {
            error.message ?: "no-message"
        }
        "error=" + message.replace(dir.absolutePath, "<dir>") + "|target=" + target.readText() + "|dir=" + dump(dir)
    })

    rows.add(scenario("s4-recover-restore") { dir ->
        val target = File(dir, "cfg.json")
        File(dir, ".cfg.json.backup").writeText("backup")
        val store = AtomicTextFileStore(target)
        store.recoverInterruptedCommit()
        "target=" + (if (target.exists()) target.readText() else "<none>") + "|dir=" + dump(dir)
    })

    rows.add(scenario("s5-recover-drop-backup") { dir ->
        val target = File(dir, "cfg.json")
        target.writeText("current")
        File(dir, ".cfg.json.backup").writeText("backup")
        File(dir, ".cfg.json.staging").writeText("staging")
        val store = AtomicTextFileStore(target)
        store.recoverInterruptedCommit()
        "target=" + target.readText() + "|dir=" + dump(dir)
    })

    rows.add(scenario("s6-delete") { dir ->
        val target = File(dir, "cfg.json")
        target.writeText("12345")
        File(dir, ".cfg.json.backup").writeText("x")
        val store = AtomicTextFileStore(target)
        val removed = store.delete()
        "removed=" + removed + "|dir=" + dump(dir)
    })

    rows.add(scenario("s7-delete-backup-only") { dir ->
        File(dir, ".cfg.json.backup").writeText("abc")
        val store = AtomicTextFileStore(File(dir, "cfg.json"))
        "removed=" + store.delete() + "|dir=" + dump(dir)
    })

    val out = StringBuilder("[{\"scenario\":\"atomicTextFileStore\",\"pages\":[")
    for ((index, text) in rows.withIndex()) {
        if (index > 0) out.append(",")
        out.append("{\"text\":\"").append(text.replace("\\", "\\\\").replace("\"", "\\\"")).append("\"}")
    }
    out.append("]}]")
    println(out.toString())
}
