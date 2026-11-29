package io.legado.app.data.entities.readRecord

/**
 * golden harness for read-record-repository-codec：
 *   01 ReadRecordIdentity 规范化与身份键；02 ReadRecordAliasDecision 编解码；
 *   03 ReadRecordTimeTotals；04 ReadRecordSession 指纹与归属；05 数据类默认值。
 * 9 个实体文件全部是上游真文件（闭包 = 整目录）。
 */
object Main {
    private val scenarios = LinkedHashMap<String, MutableList<String>>()
    private val Q: Char = 0x22.toChar()
    private val BQ: Char = 0x5C.toChar()
    private val SOH: Char = 0x01.toChar()
    private val NUL: Char = 0x00.toChar()

    private fun rec(scenario: String, s: String) {
        scenarios.getOrPut(scenario) { mutableListOf() }.add(s)
    }

    /** 控制字符（NUL / 0x01）转成可见转义，保证 golden 可读可 diff */
    private fun vis(s: String): String {
        val out = StringBuilder()
        for (c in s) {
            if (c.code < 0x20) {
                out.append(BQ).append('u').append("%04x".format(c.code))
            } else {
                out.append(c)
            }
        }
        return out.toString()
    }

    private fun esc(s: String): String {
        val out = StringBuilder()
        for (c in s) {
            val code = c.code
            if (code == 0x22) { out.append(BQ).append(Q) }
            else if (code == 0x5C) { out.append(BQ).append(BQ) }
            else if (code < 0x20) { out.append(BQ).append('u').append("%04x".format(code)) }
            else { out.append(c) }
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

    @JvmStatic
    fun main(args: Array<String>) {
        val s1 = "01 ReadRecordIdentity 规范化"
        rec(s1, "trim=" + ReadRecordIdentity.bookName("  三体  "))
        rec(s1, "innerSpace=" + ReadRecordIdentity.bookName("三 体"))
        rec(s1, "nbsp=" + ReadRecordIdentity.author("三" + 0xA0.toChar() + "体"))
        rec(s1, "ideographicSpace=" + ReadRecordIdentity.author("三" + 0x3000.toChar() + "体"))
        rec(s1, "multiRun=" + ReadRecordIdentity.bookName("三 " + 0xA0.toChar() + " 体"))
        rec(s1, "blankOnly=" + ReadRecordIdentity.author("   "))
        rec(s1, "key=" + vis(ReadRecordIdentity.key(" 三体 ", "刘慈欣")))
        rec(s1, "unknownAuthor=" + vis(ReadRecordIdentity.key("三体", "")))

        val s2 = "02 ReadRecordAliasDecision 编解码"
        val k = ReadRecordAliasDecision.key("三体", "刘慈欣")
        rec(s2, "encodeMerge=" + vis(ReadRecordAliasDecision.encode(k, ReadRecordAliasAction.MERGE)))
        rec(s2, "encodeKeep=" + vis(ReadRecordAliasDecision.encode(k, ReadRecordAliasAction.KEEP)))
        rec(s2, "decodeMerge=" + ReadRecordAliasDecision.decode(ReadRecordAliasDecision.encode(k, ReadRecordAliasAction.MERGE), k))
        rec(s2, "decodeKeep=" + ReadRecordAliasDecision.decode(ReadRecordAliasDecision.encode(k, ReadRecordAliasAction.KEEP), k))
        rec(s2, "decodeOtherKey=" + ReadRecordAliasDecision.decode(ReadRecordAliasDecision.encode(k, ReadRecordAliasAction.KEEP), "other"))
        rec(s2, "decodeBadAction=" + ReadRecordAliasDecision.decode(k + SOH + "skip", k))
        val multi = ReadRecordAliasDecision.encode(k, ReadRecordAliasAction.KEEP) + "\n" +
            ReadRecordAliasDecision.encode("other", ReadRecordAliasAction.MERGE) + "\n" +
            "   " + "\n" + ReadRecordAliasDecision.encode("third", ReadRecordAliasAction.MERGE)
        rec(s2, "removeForKey=" + vis(ReadRecordAliasDecision.removeForKey(multi, k)))
        rec(s2, "removeMissing=" + ReadRecordAliasDecision.removeForKey("", k).length)

        val s3 = "03 ReadRecordTimeTotals"
        rec(s3, "legacy(100,30)=" + ReadRecordTimeTotals.legacy(100L, 30L))
        rec(s3, "legacy(10,30)=" + ReadRecordTimeTotals.legacy(10L, 30L))
        rec(s3, "total(30,-5)=" + ReadRecordTimeTotals.total(30L, -5L))
        rec(s3, "total(30,70)=" + ReadRecordTimeTotals.total(30L, 70L))

        val s4 = "04 ReadRecordSession 指纹与归属"
        val session = ReadRecordSession(id = 7L, deviceId = "dev1", bookName = "三体", bookAuthor = "刘慈欣",
            bookUrl = "url1", startTime = 1000L, endTime = 2000L, words = 300L)
        rec(s4, "fingerprint=" + vis(session.stableFingerprint))
        rec(s4, "matchesHit=" + session.matchesBook("url1", "三体", "刘慈欣"))
        rec(s4, "matchesUrlMiss=" + session.matchesBook("url2", "三体", "刘慈欣"))
        rec(s4, "matchesNameMiss=" + session.matchesBook("url1", "三体2", "刘慈欣"))
        rec(s4, "gapMillis=" + CONTINUOUS_READ_SESSION_GAP_MILLIS)

        val s5 = "05 数据类默认值"
        val record = ReadRecord()
        rec(s5, "ReadRecord=" + record.deviceId + "|" + record.bookName + "|" + record.bookAuthor + "|" + record.readTime)
        val detail = ReadRecordDetail()
        rec(s5, "ReadRecordDetail=" + detail.date + "|" + detail.readTime + "|" + detail.readWords + "|" + detail.firstReadTime + "|" + detail.lastReadTime)
        val report = ReadRecordRepairReport()
        rec(s5, "RepairReport=" + report.mergedCount + "|" + report.exceptionCount + "|" + report.duplicateSessionCount + "|" + report.normalizedRecordCount)
        val timeline = ReadRecordTimelineDay("2026-11-28", listOf(session))
        rec(s5, "TimelineDay=" + timeline.date + "|" + timeline.sessions.size)
        val home = HomeRecentBookRow("三体", "刘慈欣", null, null, null, null, null, null, null)
        rec(s5, "HomeRecentBookRow=" + home.recordName + "|" + home.recordAuthor + "|" + (home.bookUrl == null) + "|" + (home.totalChapterNum == null))

        print(render())
    }
}
