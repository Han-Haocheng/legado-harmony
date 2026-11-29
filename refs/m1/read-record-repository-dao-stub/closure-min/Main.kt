package io.legado.app.stub.readrecord

import io.legado.app.data.entities.readRecord.ReadRecordDetail
import io.legado.app.data.entities.readRecord.ReadRecordSession
import io.legado.app.stub.room.StubRoomDatabase

/**
 * readRecord DAO 替身的自测 golden（期望值全部**手算**，见 README「手算推导链」）。
 * check(...) 一旦与手算不符，gen-golden 直接失败，不会产出「替身自己说了算」的 golden。
 */
object Main {
    private val scenarios = LinkedHashMap<String, MutableList<String>>()
    private val Q: Char = 0x22.toChar()
    private val BQ: Char = 0x5C.toChar()

    private fun rec(scenario: String, s: String) {
        scenarios.getOrPut(scenario) { mutableListOf() }.add(s)
    }

    private fun vis(s: String): String {
        val out = StringBuilder()
        for (c in s) {
            if (c.code < 0x20) out.append(BQ).append('u').append("%04x".format(c.code)) else out.append(c)
        }
        return out.toString()
    }

    private fun esc(s: String): String {
        val out = StringBuilder()
        for (c in s) {
            val code = c.code
            if (code == 0x22) out.append(BQ).append(Q)
            else if (code == 0x5C) out.append(BQ).append(BQ)
            else if (code < 0x20) out.append(BQ).append('u').append("%04x".format(code))
            else out.append(c)
        }
        return out.toString()
    }

    private fun quote(s: String): String = Q + s + Q

    private fun render(): String {
        val sb = StringBuilder("[")
        var first = true
        for ((name, rows) in scenarios) {
            if (!first) sb.append(',')
            first = false
            sb.append('{').append(quote("scenario")).append(':').append(quote(esc(name)))
            sb.append(',').append(quote("pages")).append(':').append('[')
            rows.forEachIndexed { i, row ->
                if (i > 0) sb.append(',')
                sb.append('{').append(quote("text")).append(':').append(quote(esc(row))).append('}')
            }
            sb.append(']').append('}')
        }
        sb.append(']')
        return sb.toString()
    }

    private fun session(id: Long, device: String, book: String, author: String, url: String,
                        start: Long, end: Long, words: Long): ReadRecordSession =
        ReadRecordSession(id = id, deviceId = device, bookName = book, bookAuthor = author, bookUrl = url,
            startTime = start, endTime = end, words = words)

    private fun detail(device: String, book: String, author: String, date: String,
                       readTime: Long, readWords: Long): ReadRecordDetail =
        ReadRecordDetail(deviceId = device, bookName = book, bookAuthor = author, date = date,
            readTime = readTime, readWords = readWords)

    @JvmStatic
    fun main(args: Array<String>) {
        // ---------- 01 getSessionsByBook：三元组过滤 + 插入序 ----------
        run {
            val db = StubRoomDatabase("s01")
            val dao = ReadRecordDaoStub(db)
            dao.sessionTable.insertAll(listOf(
                session(1, "dev1", "书1", "a1", "url1", 100, 200, 10),
                session(2, "dev1", "书1", "a1", "url1", 300, 400, 20),
                session(3, "dev2", "书1", "a1", "url1", 500, 600, 30),
                session(4, "dev1", "书2", "a1", "url1", 700, 800, 40),
            ))
            val scope = dao.getSessionsByBook("dev1", "书1", "a1")
            val ids = scope.joinToString(",") { it.id.toString() }
            // 手算：dev1+书1+a1 命中 id1、id2（id3 是 dev2，id4 是书2）→ "1,2"
            check(scope.size == 2) { "01 count 期望 2，实际 " + scope.size }
            check(ids == "1,2") { "01 ids 期望 1,2，实际 " + ids }
            rec("01 getSessionsByBook 三元组过滤", "count=2")
            rec("01 getSessionsByBook 三元组过滤", "ids=" + ids)
            rec("01 getSessionsByBook 三元组过滤", "otherDeviceCount=" + dao.getSessionsByBook("dev2", "书1", "a1").size)
            rec("01 getSessionsByBook 三元组过滤", "otherBookCount=" + dao.getSessionsByBook("dev1", "书2", "a1").size)
        }

        // ---------- 02 insertDetail：REPLACE 主键 upsert ----------
        run {
            val db = StubRoomDatabase("s02")
            val dao = ReadRecordDaoStub(db)
            dao.insertDetail(detail("dev1", "书1", "a1", "2026-11-28", 10, 100))
            dao.insertDetail(detail("dev1", "书1", "a1", "2026-11-28", 25, 250))
            // 手算：主键 (dev1,书1,a1,2026-11-28) 相同 → REPLACE 覆盖 → 1 行、readTime=25
            check(dao.detailTable.size() == 1) { "02 同主键后行数期望 1，实际 " + dao.detailTable.size() }
            val row = dao.detailTable.all().first()
            check(row.readTime == 25L) { "02 readTime 期望 25，实际 " + row.readTime }
            check(row.readWords == 250L) { "02 readWords 期望 250，实际 " + row.readWords }
            dao.insertDetail(detail("dev1", "书1", "a1", "2026-11-29", 5, 50))
            check(dao.detailTable.size() == 2) { "02 不同 date 后行数期望 2，实际 " + dao.detailTable.size() }
            rec("02 insertDetail REPLACE upsert", "sameKeyRows=1")
            rec("02 insertDetail REPLACE upsert", "readTime=25")
            rec("02 insertDetail REPLACE upsert", "readWords=250")
            rec("02 insertDetail REPLACE upsert", "differentDateRows=2")
        }

        // ---------- 03 deleteDuplicateSessionsByBook：六元组保留 MIN(id) ----------
        run {
            val db = StubRoomDatabase("s03")
            val dao = ReadRecordDaoStub(db)
            dao.sessionTable.insertAll(listOf(
                session(1, "dev1", "书1", "a1", "url1", 100, 200, 10),
                session(2, "dev1", "书1", "a1", "url1", 100, 200, 10),
                session(3, "dev1", "书1", "a1", "url1", 300, 400, 20),
                session(4, "dev2", "书1", "a1", "url1", 100, 200, 10),
            ))
            dao.deleteDuplicateSessionsByBook("dev1", "书1", "a1")
            // 手算：作用域 dev1+书1+a1 = {1,2,3}；分组后 (100,200,10) 的 MIN=1 → 删 2；(300,400,20) 保留 3；
            //       id4 属 dev2，作用域外 → 不动。剩余 1,3,4。
            val remaining = dao.sessionTable.all().joinToString(",") { it.id.toString() }
            check(remaining == "1,3,4") { "03 剩余期望 1,3,4，实际 " + remaining }
            check(dao.getSessionsByBook("dev1", "书1", "a1").size == 2) { "03 作用域内期望 2 行" }
            check(dao.getSessionsByBook("dev2", "书1", "a1").size == 1) { "03 dev2 期望仍 1 行" }
            rec("03 deleteDuplicateSessionsByBook", "remaining=" + remaining)
            rec("03 deleteDuplicateSessionsByBook", "scopedRows=2")
            rec("03 deleteDuplicateSessionsByBook", "dev2Rows=1")
        }

        // ---------- 04 withTransaction：异常回滚 = 逐表逐行回到快照 ----------
        run {
            val db = StubRoomDatabase("s04")
            val dao = ReadRecordDaoStub(db)
            dao.sessionTable.insertAll(listOf(
                session(1, "dev1", "书1", "a1", "url1", 100, 200, 10),
                session(2, "dev1", "书1", "a1", "url1", 300, 400, 20),
            ))
            dao.insertDetail(detail("dev1", "书1", "a1", "2026-11-28", 30, 300))
            val beforeSessions = dao.sessionDump()
            val beforeDetails = dao.detailDump()
            var thrown = false
            try {
                dao.withTransaction {
                    dao.sessionTable.insert(session(99, "dev1", "书1", "a1", "url1", 900, 1000, 90))
                    dao.insertDetail(detail("dev1", "书1", "a1", "2026-11-30", 99, 990))
                    dao.sessionTable.deleteById("1")
                    throw IllegalStateException("boom")
                }
            } catch (e: IllegalStateException) {
                thrown = true
            }
            // 手算：异常 → 两张表逐行回到事务前快照（dump 字符串全等），transactions=1、rollbacks=1
            check(thrown) { "04 期望抛出异常" }
            check(db.transactions == 1) { "04 transactions 期望 1，实际 " + db.transactions }
            check(db.rollbacks == 1) { "04 rollbacks 期望 1，实际 " + db.rollbacks }
            check(dao.sessionDump() == beforeSessions) { "04 session 表未回到快照" }
            check(dao.detailDump() == beforeDetails) { "04 detail 表未回到快照" }
            rec("04 withTransaction 异常回滚", "beforeSessions=" + vis(beforeSessions))
            rec("04 withTransaction 异常回滚", "afterSessions=" + vis(dao.sessionDump()))
            rec("04 withTransaction 异常回滚", "beforeDetails=" + vis(beforeDetails))
            rec("04 withTransaction 异常回滚", "afterDetails=" + vis(dao.detailDump()))
            rec("04 withTransaction 异常回滚", "transactions=1")
            rec("04 withTransaction 异常回滚", "rollbacks=1")
        }

        print(render())
    }
}
