package io.legado.app.help.book

import java.io.File
import java.io.IOException
import java.nio.file.Files
import kotlin.coroutines.Continuation
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.startCoroutine

/**
 * 闭包内 harness：驱动 BookImageFileStore（internal class，同包可见）跑确定性场景。
 * 全部落在临时目录（路径从不打印）；validate / readAccessTime 由 harness 注入；
 * 协程用 startCoroutine 同步执行（不依赖 kotlinx-coroutines 运行时）。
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

    private fun tmpFiles(dir: File): Int =
        (dir.listFiles() ?: emptyArray()).count { it.name.endsWith(".tmp") }

    @JvmStatic
    fun main(args: Array<String>) {
        val root = Files.createTempDirectory("help-h5-bi-").toFile()
        try {
            val okStore = BookImageFileStore(validate = { it.length() > 0 })

            // s1 pin 租约：活动期间文件/目录不可清理，close 幂等，最后一位退出后回收
            run {
                val f = File(root, "pin/a.png")
                f.parentFile.mkdirs()
                f.writeText("x")
                val store = okStore
                val pin = store.pin(f)
                rec("s1_pin_release", "idleWhilePinned=" + store.deleteIfIdle(f) { true })
                rec("s1_pin_release", "dirIdleWhilePinned=" + store.deleteIfIdle(f.parentFile) { true })
                pin.close()
                rec("s1_pin_release", "idleAfterClose=" + store.deleteIfIdle(f) { true })
                pin.close()
                rec("s1_pin_release", "idleAfterDoubleClose=" + store.deleteIfIdle(f) { true })
                val pin2 = store.pin(f)
                pin2.close()
                rec("s1_pin_release", "afterReuse=" + store.deleteIfIdle(f) { true })
            }

            // s2 在线标记 setOnline/touch/isOnline
            run {
                val f = File(root, "online/img.png")
                f.parentFile.mkdirs()
                f.writeText("data")
                val store = okStore
                rec("s2_online", "initial=" + store.isOnline(f))
                store.setOnline(f, true)
                rec("s2_online", "afterSet=" + store.isOnline(f))
                rec("s2_online", "markerExists=" + File(File(f.parentFile, ".online"), f.name).isFile)
                store.touch(f)
                rec("s2_online", "afterTouch=" + store.isOnline(f))
                store.setOnline(f, false)
                rec("s2_online", "afterClear=" + store.isOnline(f))
                rec("s2_online", "markerAfterClear=" + File(File(f.parentFile, ".online"), f.name).isFile)
                store.setOnline(f, false)
                rec("s2_online", "clearAgain=" + store.isOnline(f))
            }

            // s3 显式下载索引 retainDownload/hasDownloadChapter/isExplicitDownload
            run {
                val f = File(root, "explicit/d.png")
                f.parentFile.mkdirs()
                f.writeText("img")
                val store = okStore
                rec("s3_explicit", "beforeExplicit=" + store.isExplicitDownload(f))
                store.retainDownload(f, "ch1")
                rec("s3_explicit", "explicit=" + store.isExplicitDownload(f))
                rec("s3_explicit", "hasCh1=" + store.hasDownloadChapter(f, "ch1"))
                rec("s3_explicit", "hasCh2=" + store.hasDownloadChapter(f, "ch2"))
                rec("s3_explicit", "online=" + store.isOnline(f))
                rec("s3_explicit", "indexExists=" + File(File(f.parentFile, ".downloads"), f.name).isFile)
                store.setOnline(f, true)
                rec("s3_explicit", "setOnlineIgnored=" + store.isOnline(f))
                store.retainDownload(f, "ch2")
                rec("s3_explicit", "hasCh1After=" + store.hasDownloadChapter(f, "ch1"))
                rec("s3_explicit", "hasCh2After=" + store.hasDownloadChapter(f, "ch2"))
            }

            // s4 在线文件升级为显式下载（setOnline(false) 清在线标记）
            run {
                val f = File(root, "upgrade/u.png")
                f.parentFile.mkdirs()
                f.writeText("img")
                val store = okStore
                store.setOnline(f, true)
                rec("s4_upgrade", "onlineBefore=" + store.isOnline(f))
                store.retainDownload(f, "c1")
                rec("s4_upgrade", "onlineAfter=" + store.isOnline(f))
                rec("s4_upgrade", "explicitAfter=" + store.isExplicitDownload(f))
                rec("s4_upgrade", "hasAfter=" + store.hasDownloadChapter(f, "c1"))
            }

            // s5 损坏 / 非 Properties 索引：读取为 false；retainDownload 可恢复
            run {
                val f = File(root, "corrupt/c.png")
                f.parentFile.mkdirs()
                f.writeText("img")
                val idx = File(File(f.parentFile, ".downloads"), f.name)
                idx.parentFile.mkdirs()
                idx.writeText("version=1\nchapter.bad=\\uZZZZ\n")
                val store = okStore
                rec("s5_corrupt", "badEscapeHas=" + store.hasDownloadChapter(f, "bad"))
                rec("s5_corrupt", "explicit=" + store.isExplicitDownload(f))
                store.retainDownload(f, "c1")
                rec("s5_corrupt", "recoveredHas=" + store.hasDownloadChapter(f, "c1"))
                rec("s5_corrupt", "recoveredExplicit=" + store.isExplicitDownload(f))
                idx.writeText("garbage\nversion=1\nchapter.c1=explicit\n")
                rec("s5_corrupt", "garbageHas=" + store.hasDownloadChapter(f, "c1"))
                idx.writeText("version=2\nchapter.c1=explicit\n")
                rec("s5_corrupt", "version2Has=" + store.hasDownloadChapter(f, "c1"))
            }

            // s6 在线缓存预算淘汰 trimOnlineCache（readAccessTime 注入固定时间）
            run {
                val trimRoot = File(root, "trim")
                trimRoot.mkdirs()
                val a = File(trimRoot, "a.png"); a.writeText("aaaaa") // 5
                val b = File(trimRoot, "b.png"); b.writeText("bbbbbbbbbb") // 10
                val c = File(trimRoot, "c.png"); c.writeText("ccccccccccccccc") // 15
                val d = File(trimRoot, "d.png"); d.writeText("dd") // 2 explicit
                val times = mapOf("a.png" to 3L, "b.png" to 1L, "c.png" to 2L, "d.png" to 0L)
                val store = BookImageFileStore(
                    readAccessTime = { file -> times[file.name] ?: 0L },
                    validate = { true }
                )
                for (f in listOf(a, b, c, d)) store.setOnline(f, true)
                store.retainDownload(d, "ch")
                rec("s6_trim", "explicitOnline=" + store.isOnline(d))
                store.trimOnlineCache(trimRoot, 10)
                rec("s6_trim", "aExists=" + a.isFile + "|aMarker=" + store.isOnline(a))
                rec("s6_trim", "bExists=" + b.isFile + "|bMarker=" + store.isOnline(b))
                rec("s6_trim", "cExists=" + c.isFile + "|cMarker=" + store.isOnline(c))
                rec("s6_trim", "dExists=" + d.isFile + "|dIndex=" + store.isExplicitDownload(d))
                store.trimOnlineCache(trimRoot, 100)
                rec("s6_trim", "withinBudgetKeeps=" + a.isFile)
                val e = File(trimRoot, "e.png")
                store.setOnline(e, true)
                store.trimOnlineCache(trimRoot, 100)
                rec("s6_trim", "missingFileMarkerRemoved=" + !store.isOnline(e))
                val f = File(trimRoot, "f.png"); f.writeText("FFFFFFFFFFFFFFFFFFFF") // 20
                store.setOnline(f, true)
                val pin = store.pin(f)
                store.trimOnlineCache(trimRoot, 0)
                rec("s6_trim", "pinnedKeeps=" + f.isFile + "|pinnedMarker=" + store.isOnline(f))
                pin.close()
                store.trimOnlineCache(trimRoot, 0)
                rec("s6_trim", "afterReleaseTrims=" + f.isFile)
                var negativeThrew = false
                try { store.trimOnlineCache(trimRoot, -1) } catch (e2: IllegalArgumentException) { negativeThrew = true }
                rec("s6_trim", "negativeThrows=" + negativeThrew)
            }

            // s7 write：合法数据落盘（16KB 分块 + ensureActive 次数 + 无临时残留）
            run {
                var calls = 0
                val store = BookImageFileStore(validate = { f -> f.length() > 0 && !f.readText().startsWith("BAD") })
                val target = File(root, "w/ok.png")
                val data = ByteArray(40000) { 'A'.code.toByte() }
                store.write(target, data.inputStream()) { calls++ }
                rec("s7_write_valid", "exists=" + target.isFile)
                rec("s7_write_valid", "size=" + target.length())
                rec("s7_write_valid", "contentFirst=" + target.readText().take(1))
                rec("s7_write_valid", "ensureCalls=" + calls)
                rec("s7_write_valid", "leftoverTmp=" + tmpFiles(target.parentFile))
            }

            // s8 write：校验失败保留旧文件、抛「图片数据无效」、无临时残留
            run {
                val store = BookImageFileStore(validate = { f -> f.length() > 0 && !f.readText().startsWith("BAD") })
                val target = File(root, "w/inv.png")
                target.parentFile.mkdirs()
                target.writeText("OLD")
                var msg = ""
                try {
                    store.write(target, "BADdata".toByteArray().inputStream())
                } catch (e: IOException) {
                    msg = e.message ?: ""
                }
                rec("s8_write_invalid", "kept=" + target.isFile + "|content=" + target.readText())
                rec("s8_write_invalid", "message=" + msg)
                rec("s8_write_invalid", "leftoverTmp=" + tmpFiles(target.parentFile))
            }

            // s9 write：ensureActive 抛错中止并保留旧文件
            run {
                val store = BookImageFileStore(validate = { true })
                val target = File(root, "w/cancel.png")
                target.parentFile.mkdirs()
                target.writeText("OLD")
                var n = 0
                var msg = ""
                try {
                    store.write(target, "newdata".toByteArray().inputStream()) {
                        n++
                        if (n == 2) throw IOException("cancel")
                    }
                } catch (e: IOException) {
                    msg = e.message ?: ""
                }
                rec("s9_write_cancel", "calls=" + n + "|message=" + msg)
                rec("s9_write_cancel", "kept=" + target.isFile + "|content=" + target.readText())
                rec("s9_write_cancel", "leftoverTmp=" + tmpFiles(target.parentFile))
            }

            // s10 isValid：缺失 / 空 / 非空 / validate 抛错
            run {
                val missing = File(root, "valid/missing.png")
                val empty = File(root, "valid/empty.png")
                empty.parentFile.mkdirs()
                empty.writeText("")
                val good = File(root, "valid/good.png")
                good.writeText("x")
                val throwing = File(root, "valid/throwing.png")
                throwing.writeText("x")
                val ok = BookImageFileStore(validate = { true })
                val boom = BookImageFileStore(validate = { throw IOException("unreadable") })
                rec("s10_is_valid", "missing=" + ok.isValid(missing))
                rec("s10_is_valid", "empty=" + ok.isValid(empty))
                rec("s10_is_valid", "good=" + ok.isValid(good))
                rec("s10_is_valid", "validateThrows=" + boom.isValid(throwing))
            }

            // s11 deleteIfIdle / moveIfIdle（默认 File::delete 与注入 delete/move）
            run {
                val dir = File(root, "idle")
                dir.mkdirs()
                val store = BookImageFileStore(validate = { true })
                val s = File(dir, "src.png")
                s.writeText("s")
                rec("s11_delete_move", "deleteIdle=" + store.deleteIfIdle(s))
                rec("s11_delete_move", "deleted=" + !s.isFile)
                rec("s11_delete_move", "deleteAgain=" + store.deleteIfIdle(s))
                s.writeText("s")
                val t = File(dir, "dst.png")
                rec("s11_delete_move", "moveIdle=" + store.moveIfIdle(s, t) { from, to -> from.renameTo(to) })
                rec("s11_delete_move", "moved=" + (!s.isFile && t.isFile))
                val s2 = File(dir, "src2.png"); s2.writeText("s")
                val t2 = File(dir, "dst2.png")
                val pin = store.pin(s2)
                rec("s11_delete_move", "movePinnedSource=" + store.moveIfIdle(s2, t2) { from, to -> from.renameTo(to) })
                rec("s11_delete_move", "pinnedSourceKept=" + (s2.isFile && !t2.isFile))
                pin.close()
                val s3 = File(dir, "src3.png"); s3.writeText("s")
                val t3 = File(dir, "dst3.png"); t3.writeText("t")
                val pin3 = store.pin(t3)
                rec("s11_delete_move", "movePinnedTarget=" + store.moveIfIdle(s3, t3) { from, to -> from.renameTo(to) })
                rec("s11_delete_move", "pinnedTargetKept=" + (s3.isFile && t3.isFile))
                pin3.close()
            }

            // s12 withFileLock：锁期登记 / 串行次序 / 异常释放
            run {
                val dir = File(root, "lock")
                dir.mkdirs()
                val file = File(dir, "lock.png")
                file.writeText("x")
                val store = BookImageFileStore(validate = { true })
                var innerIdle = true
                val ret = runBlockingStub {
                    store.withFileLock(file) {
                        innerIdle = store.deleteIfIdle(file) { true }
                        "ret"
                    }
                }
                rec("s12_file_lock", "innerIdle=" + innerIdle + "|ret=" + ret)
                rec("s12_file_lock", "afterIdle=" + store.deleteIfIdle(file) { true })
                val log = java.util.Collections.synchronizedList(mutableListOf<String>())
                val t1 = Thread { runBlockingStub { store.withFileLock(file) { log.add("start1"); Thread.sleep(60); log.add("end1") } } }
                val t2 = Thread { runBlockingStub { store.withFileLock(file) { log.add("start2"); Thread.sleep(10); log.add("end2") } } }
                t1.start()
                Thread.sleep(15)
                t2.start()
                t1.join()
                t2.join()
                rec("s12_file_lock", "order=" + log.joinToString(","))
                var msg = ""
                try {
                    runBlockingStub { store.withFileLock(file) { throw IllegalStateException("boom") } }
                } catch (e: IllegalStateException) {
                    msg = e.message ?: ""
                }
                rec("s12_file_lock", "exception=" + msg)
                rec("s12_file_lock", "afterExceptionIdle=" + store.deleteIfIdle(file) { true })
            }
        } finally {
            root.deleteRecursively()
        }
        println(render())
    }
}
