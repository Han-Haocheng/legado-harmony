package me.ag2s.umdlib.umd

import me.ag2s.umdlib.domain.UmdBook
import me.ag2s.umdlib.domain.UmdCover
import java.io.InputStream

/**
 * [case-glue] 边界替身：UmdReader().read(input) 解析本案自定夹具文本（不是真 UMD 二进制）：
 *   UMD1
 *   TITLE|<title>
 *   AUTHOR|<author>
 *   KIND|<kind>
 *   COVER|<hex|-|absent>
 *   CH|<title>|<content>
 * 头不是 UMD1 -> 返回 null（等价上游解析失败路径）。
 */
class UmdReader {
    fun read(input: InputStream): UmdBook? {
        val lines = input.readBytes().toString(Charsets.UTF_8).split("\n")
        if (lines.isEmpty() || lines[0] != "UMD1") return null
        val book = UmdBook()
        for (i in 1 until lines.size) {
            val line = lines[i]
            if (line.isEmpty()) continue
            val parts = line.split("|")
            when (parts[0]) {
                "TITLE" -> book.header.title = parts.getOrElse(1) { "" }
                "AUTHOR" -> book.header.author = parts.getOrElse(1) { "" }
                "KIND" -> book.header.bookType = parts.getOrElse(1) { "" }
                "COVER" -> {
                    val hex = parts.getOrElse(1) { "-" }
                    if (hex != "-" && hex != "absent") {
                        val data = ByteArray(hex.length / 2) { idx ->
                            hex.substring(idx * 2, idx * 2 + 2).toInt(16).toByte()
                        }
                        book.cover = UmdCover(data)
                    }
                }
                "CH" -> {
                    book.chapters.titles.add(parts.getOrElse(1) { "" })
                    book.chapters.contents.add(parts.getOrElse(2) { "" })
                }
            }
        }
        return book
    }
}
