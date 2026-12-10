import io.legado.app.help.config.BubbleDirectoryTransaction
import io.legado.app.help.config.FileExchange
import java.io.File
import java.io.IOException
import java.nio.file.Files

/**
 * 上游 help/config/BubbleDirectoryTransaction.kt 的行为 harness。
 * 用「按调用序号失败」的 FileExchange 注入故障，把结果目录树与错误信息打成一行；期望值不在这里。
 */
private class FailingMovesExchange(private val failures: Set<Int>) : FileExchange {
    private var moves = 0
    override fun move(source: File, target: File) {
        moves += 1
        if (moves in failures) throw IOException("injected move failure #${moves}")
        if (target.exists()) throw IOException("target already exists: ${target.absolutePath}")
        Files.move(source.toPath(), target.toPath())
    }
    override fun delete(file: File) {
        if (file.exists()) Files.delete(file.toPath())
    }
}

private fun dump(dir: File): String {
    val files = dir.listFiles()?.sortedBy { it.name } ?: emptyList()
    return files.joinToString("|") { file ->
        val content = if (file.isDirectory) file.listFiles()?.sortedBy { it.name }?.joinToString(",") { it.name } ?: "" else file.readText()
        file.name + "=" + content
    }
}

private fun scenario(name: String, body: (File) -> String): String {
    val root = Files.createTempDirectory("bdt-").toFile()
    try {
        return name + ":" + body(root)
    } finally {
        root.deleteRecursively()
    }
}

private fun norm(text: String, root: File): String = text.replace(root.absolutePath, "<root>")

fun main() {
    val rows = mutableListOf<String>()

    rows.add(scenario("s1-install-fresh") { root ->
        val target = File(root, "pkg")
        val staging = File(root, "pkg.staging").apply { mkdirs(); File(this, "a.txt").writeText("new") }
        val backup = File(root, "pkg.backup")
        val seen = StringBuilder()
        BubbleDirectoryTransaction().install(target, staging, backup) { dir ->
            seen.append("after=").append(dir.name).append(":").append(File(dir, "a.txt").readText())
            Unit
        }
        "seen=" + seen + "|stage=" + staging.exists() + "|dir=" + dump(root)
    })

    rows.add(scenario("s2-install-fail-no-backup") { root ->
        val target = File(root, "pkg")
        val staging = File(root, "pkg.staging").apply { mkdirs(); File(this, "a.txt").writeText("new") }
        val backup = File(root, "pkg.backup")
        val transaction = BubbleDirectoryTransaction(FailingMovesExchange(setOf(1)))
        val message = try {
            transaction.install(target, staging, backup) { Unit }
            "no-throw"
        } catch (error: Exception) {
            error.message ?: "no-message"
        }
        "error=" + norm(message, root) + "|target=" + target.exists() + "|stage=" + staging.exists() + "|dir=" + dump(root)
    })

    rows.add(scenario("s3-install-fail-with-backup") { root ->
        val target = File(root, "pkg").apply { mkdirs(); File(this, "old.txt").writeText("old") }
        val staging = File(root, "pkg.staging").apply { mkdirs(); File(this, "a.txt").writeText("new") }
        val backup = File(root, "pkg.backup")
        val transaction = BubbleDirectoryTransaction(FailingMovesExchange(setOf(2)))
        val message = try {
            transaction.install(target, staging, backup) { Unit }
            "no-throw"
        } catch (error: Exception) {
            error.message ?: "no-message"
        }
        "error=" + norm(message, root) + "|targetContent=" + (target.listFiles()?.map { it.name }?.sorted() ?: emptyList<String>()) + "|dir=" + dump(root)
    })

    rows.add(scenario("s4-commit-fail-with-backup") { root ->
        val target = File(root, "pkg").apply { mkdirs(); File(this, "old.txt").writeText("old") }
        val staging = File(root, "pkg.staging").apply { mkdirs(); File(this, "a.txt").writeText("new") }
        val backup = File(root, "pkg.backup")
        val message = try {
            BubbleDirectoryTransaction().install(target, staging, backup) { throw IOException("commit boom") }
            "no-throw"
        } catch (error: Exception) {
            error.message ?: "no-message"
        }
        "error=" + message + "|targetContent=" + (if (target.isDirectory) target.listFiles()?.map { it.name }?.sorted() ?: emptyList<String>() else listOf("<none>")) + "|dir=" + dump(root)
    })

    rows.add(scenario("s5-commit-fail-no-backup") { root ->
        val target = File(root, "pkg")
        val staging = File(root, "pkg.staging").apply { mkdirs(); File(this, "a.txt").writeText("new") }
        val backup = File(root, "pkg.backup")
        val message = try {
            BubbleDirectoryTransaction().install(target, staging, backup) { throw IOException("commit boom") }
            "no-throw"
        } catch (error: Exception) {
            error.message ?: "no-message"
        }
        "error=" + message + "|target=" + target.exists() + "|dir=" + dump(root)
    })

    rows.add(scenario("s6-install-success-removes-backup") { root ->
        val target = File(root, "pkg").apply { mkdirs(); File(this, "old.txt").writeText("old") }
        val staging = File(root, "pkg.staging").apply { mkdirs(); File(this, "a.txt").writeText("new") }
        val backup = File(root, "pkg.backup")
        BubbleDirectoryTransaction().install(target, staging, backup) { Unit }
        "dir=" + dump(root)
    })

    val out = StringBuilder("[{\"scenario\":\"bubbleDirectoryTransaction\",\"pages\":[")
    for ((index, text) in rows.withIndex()) {
        if (index > 0) out.append(",")
        out.append("{\"text\":\"").append(text.replace("\\", "\\\\").replace("\"", "\\\"")).append("\"}")
    }
    out.append("]}]")
    println(out.toString())
}
