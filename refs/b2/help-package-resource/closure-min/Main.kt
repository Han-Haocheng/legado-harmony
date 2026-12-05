import io.legado.app.help.config.PackageResource
import io.legado.app.help.config.PackageResourcePolicy
import java.io.File
import java.nio.file.Files

/**
 * 上游 help/config/PackageResource.kt（PackageResource + PackageResourcePolicy）的行为 harness。
 * 每个场景独立临时目录，结果打成 "name=OK[...]" 或 "name=ERR:消息"；期望值不在这里。
 */
private fun bytes(vararg values: Int): ByteArray = ByteArray(values.size) { values[it].toByte() }

private fun mk(root: File, relative: String, content: ByteArray) {
    val file = File(root, relative)
    file.parentFile?.mkdirs()
    file.writeBytes(content)
}

private fun mkText(root: File, relative: String, text: String) {
    val file = File(root, relative)
    file.parentFile?.mkdirs()
    file.writeText(text)
}

private fun show(resources: List<PackageResource>): String =
    resources.joinToString(";") { it.alias + "@" + it.path + ":" + it.type }

private fun run(name: String, body: () -> String): String {
    val root = Files.createTempDirectory("pkgres-").toFile()
    try {
        return name + "=" + body()
    } catch (error: Exception) {
        return name + "=ERR:" + (error.message ?: "no-message")
    } finally {
        root.deleteRecursively()
    }
}

fun main() {
    val rows = mutableListOf<String>()

    rows.add(run("n1-happy") {
        show(PackageResourcePolicy.normalize(listOf(
            PackageResource(" Cover ", " images/a.png ", " IMAGE "),
            PackageResource("font.1", "assets/f.ttf", "font")
        )))
    })
    rows.add(run("n2-dup-alias") {
        show(PackageResourcePolicy.normalize(listOf(
            PackageResource("a", "assets/a.png", "image"),
            PackageResource("A", "assets/b.png", "image")
        )))
    })
    rows.add(run("n3-bad-alias") {
        show(PackageResourcePolicy.normalize(listOf(PackageResource("1bad", "assets/a.png", "image"))))
    })
    rows.add(run("n4-dup-path") {
        show(PackageResourcePolicy.normalize(listOf(
            PackageResource("a", "assets/a.png", "image"),
            PackageResource("b", "Assets/A.PNG", "image")
        )))
    })
    rows.add(run("n5-bad-type") {
        show(PackageResourcePolicy.normalize(listOf(PackageResource("a", "assets/a.png", "audio"))))
    })
    rows.add(run("n6-bad-ext") {
        show(PackageResourcePolicy.normalize(listOf(PackageResource("a", "assets/a.ttf", "image"))))
    })
    rows.add(run("n7-escape") {
        show(PackageResourcePolicy.normalize(listOf(PackageResource("a", "../a.png", "image"))))
    })
    rows.add(run("n8-query") {
        show(PackageResourcePolicy.normalize(listOf(PackageResource("a", "assets/a.png?x=1", "image"))))
    })
    rows.add(run("n9-bad-root") {
        show(PackageResourcePolicy.normalize(listOf(PackageResource("a", "other/a.png", "image"))))
    })
    rows.add(run("p1-normalize-path") { PackageResourcePolicy.normalizePath(" assets//x.png ") })
    rows.add(run("p2-normalize-path-abs") { PackageResourcePolicy.normalizePath("/assets/x.png") })
    rows.add(run("p3-drive") { PackageResourcePolicy.normalizePath("C:/x.png") })

    rows.add(run("s1-safe-alias") { PackageResourcePolicy.isSafeReference("asset://Cover").toString() })
    rows.add(run("s2-safe-bad-alias") { PackageResourcePolicy.isSafeReference("asset://1bad").toString() })
    rows.add(run("s3-safe-path") { PackageResourcePolicy.isSafeReference("assets/a.png").toString() })
    rows.add(run("s4-safe-escape") { PackageResourcePolicy.isSafeReference("../a.png").toString() })

    rows.add(run("v1-validate-ok") {
        val root = Files.createTempDirectory("pkgres-v1-").toFile()
        try {
            mk(root, "assets/a.png", bytes(0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a))
            mk(root, "assets/f.ttf", bytes(0x00, 0x01, 0x00, 0x00, 0x10))
            mkText(root, "assets/i.svg", "<svg xmlns=\"http://www.w3.org/2000/svg\"></svg>")
            mk(root, "assets/w.webp", bytes(0x52, 0x49, 0x46, 0x46, 0x00, 0x00, 0x00, 0x00, 0x57, 0x45, 0x42, 0x50))
            show(PackageResourcePolicy.validateFiles(root, listOf(
                PackageResource("a", "assets/a.png", "image"),
                PackageResource("f", "assets/f.ttf", "font"),
                PackageResource("i", "assets/i.svg", "image"),
                PackageResource("w", "assets/w.webp", "image")
            )))
        } finally {
            root.deleteRecursively()
        }
    })
    rows.add(run("v2-missing") {
        val root = Files.createTempDirectory("pkgres-v2-").toFile()
        try {
            PackageResourcePolicy.validateFiles(root, listOf(PackageResource("a", "assets/none.png", "image")))
            "no-throw"
        } finally {
            root.deleteRecursively()
        }
    })
    rows.add(run("v3-content-mismatch") {
        val root = Files.createTempDirectory("pkgres-v3-").toFile()
        try {
            mk(root, "assets/a.jpg", bytes(0x89, 0x50, 0x4e, 0x47, 0x0d))
            PackageResourcePolicy.validateFiles(root, listOf(PackageResource("a", "assets/a.jpg", "image")))
            "no-throw"
        } finally {
            root.deleteRecursively()
        }
    })
    rows.add(run("v4-empty") {
        val root = Files.createTempDirectory("pkgres-v4-").toFile()
        try {
            mk(root, "assets/a.png", ByteArray(0))
            PackageResourcePolicy.validateFiles(root, listOf(PackageResource("a", "assets/a.png", "image")))
            "no-throw"
        } finally {
            root.deleteRecursively()
        }
    })
    rows.add(run("r1-resolve-alias") {
        val root = Files.createTempDirectory("pkgres-r1-").toFile()
        try {
            mk(root, "assets/a.png", bytes(0x89, 0x50, 0x4e, 0x47))
            val list = listOf(PackageResource("Cover", "assets/a.png", "image"))
            val file = PackageResourcePolicy.resolve(root, list, "asset://cover", "image")
            root.toURI().relativize(file!!.toURI()).path
        } finally {
            root.deleteRecursively()
        }
    })
    rows.add(run("r2-resolve-wrong-type") {
        val root = Files.createTempDirectory("pkgres-r2-").toFile()
        try {
            mk(root, "assets/a.png", bytes(0x89, 0x50, 0x4e, 0x47))
            val list = listOf(PackageResource("Cover", "assets/a.png", "image"))
            PackageResourcePolicy.resolve(root, list, "asset://Cover", "font")?.name ?: "null"
        } finally {
            root.deleteRecursively()
        }
    })
    rows.add(run("r3-resolve-blank") {
        val root = Files.createTempDirectory("pkgres-r3-").toFile()
        try {
            PackageResourcePolicy.resolve(root, emptyList(), "   ", "image")?.name ?: "null"
        } finally {
            root.deleteRecursively()
        }
    })
    rows.add(run("r4-resolve-bad-ref") {
        val root = Files.createTempDirectory("pkgres-r4-").toFile()
        try {
            PackageResourcePolicy.resolve(root, emptyList(), "../x.png", "image")?.name ?: "null"
        } finally {
            root.deleteRecursively()
        }
    })

    val out = StringBuilder("[{\"scenario\":\"packageResource\",\"pages\":[")
    for ((index, text) in rows.withIndex()) {
        if (index > 0) out.append(",")
        out.append("{\"text\":\"").append(text.replace("\\", "\\\\").replace("\"", "\\\"")).append("\"}")
    }
    out.append("]}]")
    println(out.toString())
}
