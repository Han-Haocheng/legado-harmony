package io.legado.app.utils

import android.content.Context
import android.graphics.Bitmap
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.Drawable
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import io.legado.app.BuildConfig
import io.legado.app.constant.AppConst
import io.legado.app.constant.AppInfoStub
import io.legado.app.domain.gateway.SettingsGatewayStub
import kotlinx.coroutines.TestScope
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.nio.file.Files
import java.util.logging.Handler as JulHandler
import java.util.logging.Level
import java.util.logging.LogRecord

/**
 * utils 批 U6 的 JVM golden harness —— 只产证据，不含被测逻辑。
 * 被测 8 文件（上游 pin 2e2c63c3 真身）：NetworkUtils / ACache / LogUtils / DebugLog /
 * AsyncFileHandler / HandlerUtils / Debounce / Throttle。与 src/scenarios.ts 逐场景逐行同构。
 */
object Main {
    private val scenarios = LinkedHashMap<String, MutableList<String>>()

    private fun rec(scenario: String, row: String) {
        scenarios.getOrPut(scenario) { mutableListOf() }.add(row)
    }

    private fun hex4(code: Int): String {
        val h = Integer.toHexString(code)
        return "0".repeat(4 - h.length) + h
    }

    private fun esc(s: String): String {
        val out = StringBuilder()
        for (i in 0 until s.length) {
            val code = s[i].code
            when {
                code == 0x5c -> { out.append('\\'); out.append('\\') }
                code == 0x22 -> { out.append('\\'); out.append('"') }
                code < 0x20 || code >= 0x7f -> { out.append('\\'); out.append('u'); out.append(hex4(code)) }
                else -> out.append(s[i])
            }
        }
        return out.toString()
    }

    private fun show(s: String?): String = if (s == null) "<null>" else "[" + esc(s) + "]"

    private fun label(i: Int): String = "c" + (i + 1).toString().padStart(2, '0')

    private fun boolStr(b: Boolean): String = if (b) "true" else "false"

    private fun showBytes(bytes: ByteArray?): String {
        if (bytes == null) return "<null>"
        val sb = StringBuilder()
        for (b in bytes) {
            val h = (b.toInt() and 0xff).toString(16)
            sb.append("0".repeat(2 - h.length)).append(h)
        }
        return sb.toString()
    }

    private class CaptureJulHandler : JulHandler() {
        val records: MutableList<String> = mutableListOf()
        override fun publish(record: LogRecord) {
            records.add(record.level.name + "|" + record.message)
        }
        override fun flush() {}
        override fun close() {}
    }

    private fun resetClock(t: Long) {
        Handler.clearQueue()
        SystemClock.now = t
    }

    private fun advance(ms: Long) {
        SystemClock.now = SystemClock.now + ms
        Handler.drainDue()
    }

    private fun setNet(active: Boolean, caps: NetworkCapabilities?) {
        ConnectivityManager.activeNetworkObj = if (active) Network("n") else null
        ConnectivityManager.capsObj = caps
    }

    private fun caps(vararg ts: Int): NetworkCapabilities {
        val c = NetworkCapabilities()
        for (t in ts) c.transports[t] = true
        return c
    }

    private fun javaHash(key: String): Int = key.hashCode()

    private fun fileOf(dir: File, key: String): File = File(dir, javaHash(key).toString())

    private fun readIfExists(f: File): String = if (f.exists()) f.readText() else ""

    @JvmStatic
    fun main(args: Array<String>) {
        // ---------------- NetworkUtils ----------------
        val qInputs = listOf(
            "", "abc", "ABC09", "a b", "a+b", "a%20b", "%zz", "%2", "%", "abc%",
            "a#b", "中文", "!$&'()*+,;=:@/?", "a~b_c-d.e", "a[b]c"
        )
        for ((i, s) in qInputs.withIndex()) {
            rec("s01_encoded_query", label(i) + " in=" + show(s) + " out=" + boolStr(NetworkUtils.encodedQuery(s)))
        }
        val fInputs = listOf(
            "", "abc", "ABC09", "a b", "a+b", "a%20b", "%zz", "%2f", "abc%2F",
            "*", "-._", "~", "é", "a=b", "a&b", "a/b", "a_b-c.d"
        )
        for ((i, s) in fInputs.withIndex()) {
            rec("s02_encoded_form", label(i) + " in=" + show(s) + " out=" + boolStr(NetworkUtils.encodedForm(s)))
        }
        val ips = listOf<String?>(
            null, "", "1.2.3.4", "0.0.0.0", "255.255.255.255", "256.1.1.1", "1.2.3",
            "1.2.3.4.5", "01.2.3.4", "192.168.1.1", "1.2.3.a", "::1", "2001:db8::1",
            "fe80::1%eth0", "1:2:3:4:5:6:7:8", "::ffff:192.168.1.1", "abc", "1::2"
        )
        for ((i, s) in ips.withIndex()) {
            rec("s03_ip_predicates", label(i) + " in=" + show(s) + " v4=" + boolStr(NetworkUtils.isIPv4Address(s)) +
                " v6=" + boolStr(NetworkUtils.isIPv6Address(s)) + " ip=" + boolStr(NetworkUtils.isIPAddress(s)))
        }
        rec("s04_url_parts", "c01 baseUrl(null)=" + show(NetworkUtils.getBaseUrl(null)))
        val urls = listOf(
            "", "http://a.com/x", "HTTPS://a.com", "http://a.com:8080/x?y=1", "ftp://a.com/x",
            "http://a.com", " http://a.com", "https://www.example.com/x", "http://www.biquge.com.cn",
            "http://1.2.3.4/a", "http://www.content.example.com", "http://a.b.co.uk/x",
            "https://a.b.org.cn/y", "http://127.0.0.1:8080/x", "not a url", "file:///a/b",
            "http://example.com"
        )
        for ((i, u) in urls.withIndex()) {
            rec("s04_url_parts", label(i + 1) + " in=" + show(u) + " base=" + show(NetworkUtils.getBaseUrl(u)) +
                " sub=" + show(NetworkUtils.getSubDomain(u)) + " subOrNull=" + show(NetworkUtils.getSubDomainOrNull(u)) +
                " domain=" + show(NetworkUtils.getDomain(u)))
        }
        val absCases = listOf<Pair<String?, String>>(
            null to "x", null to "  x  ", "" to "y",
            "https://example.com/dir/file.html" to "x.html",
            "https://example.com/dir/file.html" to "../x",
            "https://example.com/dir/file.html" to "/abs",
            "https://example.com/dir/file.html" to "#f",
            "https://example.com/dir/file.html" to "//cdn.com/x",
            "https://example.com/dir/file.html" to "",
            "https://example.com/dir/file.html" to " https://z.com/q ",
            "https://example.com/dir/file.html" to "data:image/png;base64,AAAA",
            "https://example.com/dir/file.html" to "data:text/plain,abc",
            "https://example.com/dir/file.html" to "javascript:void(0)",
            "https://example.com/dir/file.html" to "javascript:alert(1)",
            "https://example.com/dir/file.html" to "x y",
            "https://example.com/dir/file.html" to "a?b=1#c",
            "https://example.com" to "x",
            "https://example.com/a/b/" to "../x",
            "https://example.com/a/b/../c" to "x",
            "http://u:p@example.com:8080/a?q=1" to "b",
            "https://example.com/a,b/c" to "x",
            "not a url" to "x",
            "http://" to "x",
            "https://example.com/a/./b" to "c"
        )
        for ((i, pair) in absCases.withIndex()) {
            rec("s05_absolute_url", label(i) + " base=" + show(pair.first) + " rel=" + show(pair.second) +
                " => " + show(NetworkUtils.getAbsoluteURL(pair.first, pair.second)))
        }
        Build.VERSION.SDK_INT = 30
        setNet(false, null)
        rec("s06_available", "c01 none=" + boolStr(NetworkUtils.isAvailable()))
        setNet(true, caps(NetworkCapabilities.TRANSPORT_WIFI))
        rec("s06_available", "c02 wifi=" + boolStr(NetworkUtils.isAvailable()))
        setNet(true, caps(NetworkCapabilities.TRANSPORT_CELLULAR))
        rec("s06_available", "c03 cellular=" + boolStr(NetworkUtils.isAvailable()))
        setNet(true, caps(NetworkCapabilities.TRANSPORT_ETHERNET))
        rec("s06_available", "c04 ethernet=" + boolStr(NetworkUtils.isAvailable()))
        setNet(true, caps(NetworkCapabilities.TRANSPORT_VPN))
        rec("s06_available", "c05 vpn=" + boolStr(NetworkUtils.isAvailable()))
        setNet(true, caps(5))
        rec("s06_available", "c06 bluetoothOnly=" + boolStr(NetworkUtils.isAvailable()))
        setNet(true, caps())
        rec("s06_available", "c07 emptyCaps=" + boolStr(NetworkUtils.isAvailable()))
        setNet(true, null)
        rec("s06_available", "c08 capsNull=" + boolStr(NetworkUtils.isAvailable()))
        setNet(true, caps(NetworkCapabilities.TRANSPORT_WIFI, 5))
        rec("s06_available", "c09 wifiBluetooth=" + boolStr(NetworkUtils.isAvailable()))

        // ---------------- ACache ----------------
        val tmpRoot: File = Files.createTempDirectory("u6-golden").toFile()
        val ac7 = ACache.get(File(tmpRoot, "s07"))
        ac7.put("k", "value-1")
        rec("s07_cache_string", "c01 get=" + show(ac7.getAsString("k")))
        ac7.put("k", "value-2")
        rec("s07_cache_string", "c02 overwrite=" + show(ac7.getAsString("k")))
        rec("s07_cache_string", "c03 missing=" + show(ac7.getAsString("nope")))
        ac7.put("num", "42")
        rec("s07_cache_string", "c04 num=" + show(ac7.getAsString("num")))
        rec("s07_cache_string", "c05 filePresent=" + boolStr(ac7.file("k") != null))
        rec("s07_cache_string", "c06 fileMissing=" + boolStr(ac7.file("nope") == null))
        rec("s07_cache_string", "c07 remove=" + boolStr(ac7.remove("k")))
        rec("s07_cache_string", "c08 afterRemove=" + show(ac7.getAsString("k")))
        rec("s07_cache_string", "c09 removeMissing=" + boolStr(ac7.remove("k")))
        ac7.put("a", "1")
        ac7.put("b", "2")
        ac7.clear()
        rec("s07_cache_string", "c10 clear=" + show(ac7.getAsString("a")) + "," + show(ac7.getAsString("b")))

        val dir8 = File(tmpRoot, "s08")
        val ac8 = ACache.get(dir8)
        val staleFile = fileOf(dir8, "expired")
        staleFile.writeText("0000000000001-1 stale")
        rec("s08_cache_expiry", "c01 stale=" + show(ac8.getAsString("expired")))
        rec("s08_cache_expiry", "c02 staleDeleted=" + boolStr(!staleFile.exists()))
        fileOf(dir8, "freshkey").writeText("9999999999999-1 fresh")
        rec("s08_cache_expiry", "c03 fresh=" + show(ac8.getAsString("freshkey")))
        ac8.put("ttl", "abc", 60)
        val rawTtl = fileOf(dir8, "ttl").readText()
        rec("s08_cache_expiry", "c04 ttlHeaderShape=" + boolStr(Regex("^\\d{13}-60 abc$").matches(rawTtl)))
        ac8.put("ttl0", "raw", 0)
        rec("s08_cache_expiry", "c05 raw=" + show(fileOf(dir8, "ttl0").readText()))
        val staleByteFile = fileOf(dir8, "bexpired")
        staleByteFile.writeBytes("0000000000001-1 bytes".toByteArray(Charsets.UTF_8))
        rec("s08_cache_expiry", "c06 staleBytes=" + showBytes(ac8.getAsBinary("bexpired")))
        rec("s08_cache_expiry", "c07 staleBytesDeleted=" + boolStr(!staleByteFile.exists()))
        fileOf(dir8, "bfresh").writeBytes("8888888888888-1 hello".toByteArray(Charsets.UTF_8))
        rec("s08_cache_expiry", "c08 freshBytes=" + showBytes(ac8.getAsBinary("bfresh")))

        val ac9 = ACache.get(File(tmpRoot, "s09"))
        val obj = JSONObject().put("a", 1).put("b", "x")
        ac9.put("jsonObj", obj)
        val back = ac9.getAsJSONObject("jsonObj")
        rec("s09_cache_json", "c01 objBack=" + show(back?.toString()))
        rec("s09_cache_json", "c02 objGet=" + (back?.getInt("a")?.toString() ?: "<null>") + "," + show(back?.getString("b")))
        val arr = JSONArray().put(1).put("two")
        ac9.put("jsonArr", arr)
        val arrBack = ac9.getAsJSONArray("jsonArr")
        rec("s09_cache_json", "c03 arrBack=" + show(arrBack?.toString()) + ",len=" + (arrBack?.length()?.toString() ?: "<null>"))
        rec("s09_cache_json", "c04 raw=" + show(ac9.getAsString("jsonObj")))
        ac9.put("bad", "not json")
        rec("s09_cache_json", "c05 badObj=" + show(ac9.getAsJSONObject("bad")?.toString()))
        rec("s09_cache_json", "c06 badArr=" + show(ac9.getAsJSONArray("bad")?.toString()))
        ac9.put("emptyArr", "[]")
        rec("s09_cache_json", "c07 emptyArrAsObj=" + boolStr(ac9.getAsJSONObject("emptyArr") != null))
        ac9.put("emptyObj", "{}")
        rec("s09_cache_json", "c08 emptyObjAsArr=" + boolStr(ac9.getAsJSONArray("emptyObj") != null))

        val dir10 = File(tmpRoot, "s10")
        val ac10 = ACache.get(dir10)
        val bin = byteArrayOf(0, 1, 2, 65, 66, 67, 0x7f, -1, -128)
        ac10.put("bin", bin)
        rec("s10_cache_binary", "c01 binary=" + showBytes(ac10.getAsBinary("bin")))
        val bmp = Bitmap()
        bmp.data = "PNGDATA"
        ac10.put("bmp", bmp)
        rec("s10_cache_binary", "c02 bmpAsString=" + show(ac10.getAsString("bmp")))
        rec("s10_cache_binary", "c03 bmpBack=" + show(ac10.getAsBitmap("bmp")?.data))
        val dr = Drawable()
        dr.content = "DRAWDATA"
        ac10.put("dr", dr)
        rec("s10_cache_binary", "c04 drAsString=" + show(ac10.getAsString("dr")))
        val drBack = ac10.getAsDrawable("dr")
        rec("s10_cache_binary", "c05 drBack=" + show((drBack as? BitmapDrawable)?.bitmap?.data))
        ac10.put("rawbmp", "PROTO".toByteArray(Charsets.UTF_8))
        rec("s10_cache_binary", "c06 rawAsBitmap=" + show(ac10.getAsBitmap("rawbmp")?.data))
        ac10.put("emptyb", ByteArray(0))
        rec("s10_cache_binary", "c07 emptyAsBitmap=" + show(ac10.getAsBitmap("emptyb")?.data))
        rec("s10_cache_binary", "c08 missingBmp=" + show(ac10.getAsBitmap("missing")?.data))
        ac10.put("bttl", "XYZ".toByteArray(Charsets.UTF_8), 60)
        val braw = fileOf(dir10, "bttl").readBytes()
        rec("s10_cache_binary", "c09 bytesTtlShape=" + boolStr(Regex("^\\d{13}-60 XYZ$").matches(String(braw, Charsets.UTF_8))))
        ac10.put("bimg", "IMGBIN".toByteArray(Charsets.UTF_8))
        rec("s10_cache_binary", "c10 bytesAsBmp=" + show(ac10.getAsBitmap("bimg")?.data))

        val dir11 = File(tmpRoot, "s11")
        val ac11 = ACache.get(dir11, 1000L * 1000L, 1)
        Thread.sleep(200) // 上游 ACacheManager 构造里异步线程扫描目录；等它结束再 put，避免与 countLimit 淘汰竞争
        ac11.put("e1", "first")
        rec("s11_cache_evict", "c01 e1=" + show(ac11.getAsString("e1")))
        ac11.put("e2", "second")
        rec("s11_cache_evict", "c02 e1After=" + show(ac11.getAsString("e1")))
        rec("s11_cache_evict", "c03 e2=" + show(ac11.getAsString("e2")))
        rec("s11_cache_evict", "c04 dirFileCount=" + (dir11.listFiles()?.size ?: -1))
        ac11.clear()
        rec("s11_cache_evict", "c05 afterClearE2=" + show(ac11.getAsString("e2")))

        // ---------------- DebugLog ----------------
        BuildConfig.DEBUG = false
        Log.clear()
        DebugLog.e("T", "m-e")
        DebugLog.d("T", "m-d")
        DebugLog.i("T", "m-i")
        DebugLog.w("T", "m-w")
        rec("s12_debug_log", "c01 gateFalseEvents=" + Log.events.size)
        BuildConfig.DEBUG = true
        Log.clear()
        DebugLog.e("T", "m-e")
        DebugLog.d("T", "m-d")
        DebugLog.i("T", "m-i")
        DebugLog.w("T", "m-w")
        rec("s12_debug_log", "c02 gateTrue=" + Log.events.joinToString(";"))
        Log.clear()
        val boom = RuntimeException("boom")
        DebugLog.e("T", "msg", boom)
        val ev3 = Log.events.joinToString(";")
        rec("s12_debug_log", "c03 eWithThrowableOk=" + boolStr(ev3 == "e|T|msg|t=true"))
        Log.clear()
        DebugLog.e("T", boom)
        val ev4 = Log.events.joinToString(";")
        rec("s12_debug_log", "c04 eThrowableOnlyOk=" + boolStr(ev4.startsWith("e|T|") && ev4.contains("boom") && ev4.contains("\n")))

        // ---------------- AsyncFileHandler ----------------
        val dir13 = File(tmpRoot, "s13")
        dir13.mkdirs()
        val path13 = File(dir13, "async.log").path
        val h13 = AsyncFileHandler(path13)
        h13.level = Level.INFO
        h13.formatter = object : java.util.logging.Formatter() {
            override fun format(record: LogRecord): String = "L:" + record.message + "\n"
        }
        h13.publish(LogRecord(Level.INFO, "hello"))
        h13.publish(LogRecord(Level.WARNING, "warn"))
        h13.publish(null)
        rec("s13_async_file_handler", "c03 isLoggableNull=" + boolStr(h13.isLoggable(null)))
        rec("s13_async_file_handler", "c04 isLoggableInfo=" + boolStr(h13.isLoggable(LogRecord(Level.INFO, "x"))))
        h13.close()
        rec("s13_async_file_handler", "c01 content=" + show(readIfExists(File(path13))))
        val path13b = File(dir13, "off.log").path
        val h13b = AsyncFileHandler(path13b)
        h13b.level = Level.OFF
        h13b.formatter = object : java.util.logging.Formatter() {
            override fun format(record: LogRecord): String = "L:" + record.message + "\n"
        }
        h13b.publish(LogRecord(Level.INFO, "off"))
        h13b.close()
        rec("s13_async_file_handler", "c02 lenAfterOff=" + readIfExists(File(path13b)).length)

        // ---------------- LogUtils ----------------
        val cap14 = CaptureJulHandler()
        LogUtils.logger.addHandler(cap14)
        rec("s14_log_utils_capture", "c01 loggerName=" + show(LogUtils.logger.name))
        rec("s14_log_utils_capture", "c02 info=" + boolStr(LogUtils.logger.isLoggable(Level.INFO)) +
            " fine=" + boolStr(LogUtils.logger.isLoggable(Level.FINE)))
        LogUtils.d("Tag", "hello")
        LogUtils.d("Tag") { "lazy-msg" }
        LogUtils.e("Tag", "warn")
        rec("s14_log_utils_capture", "c03 captured=" + cap14.records.joinToString(";"))
        LogUtils.logger.removeHandler(cap14)

        val datePatterns = listOf(
            LogUtils.TIME_PATTERN to "^\\d{2}-\\d{2}-\\d{2} \\d{2}:\\d{2}:\\d{2}\\.\\d{3}$",
            "yyyy" to "^\\d{4}$",
            "M/d H:m:s" to "^(\\d{1,2})/(\\d{1,2}) (\\d{1,2}):(\\d{1,2}):(\\d{1,2})$",
            "yyyy-MM-dd" to "^\\d{4}-\\d{2}-\\d{2}$",
            "SSS" to "^\\d{3}$"
        )
        for ((i, pair) in datePatterns.withIndex()) {
            val value = LogUtils.getCurrentDateStr(pair.first)
            rec("s15_log_date", label(i) + " pattern=" + show(pair.first) + " matches=" + boolStr(Regex(pair.second).matches(value)))
        }

        Build.MANUFACTURER = "Xiaomi"
        Build.BRAND = "Redmi"
        Build.MODEL = "M2012K11AC"
        Build.VERSION.SDK_INT = 30
        Build.VERSION.RELEASE = "13"
        splitties.init.appCtx.packageName = "io.legado.app"
        android.webkit.WebSettings.defaultUserAgent = "UA-1"
        AppConst.appInfo = AppInfoStub("3.23", 323)
        val cap16 = CaptureJulHandler()
        LogUtils.logger.addHandler(cap16)
        LogUtils.logDeviceInfo()
        LogUtils.logger.removeHandler(cap16)
        val msg16 = cap16.records.firstOrNull() ?: ""
        val lines16 = msg16.split("\n")
        fun line16(idx: Int): String = if (idx < lines16.size) lines16[idx] else "<missing>"
        rec("s16_log_device_info", "c01 line0=" + show(line16(0)))
        rec("s16_log_device_info", "c02 line1=" + show(line16(1)))
        rec("s16_log_device_info", "c03 line2=" + show(line16(2)))
        rec("s16_log_device_info", "c04 line3=" + show(line16(3)))
        rec("s16_log_device_info", "c05 line4=" + show(line16(4)))
        rec("s16_log_device_info", "c06 line5=" + show(line16(5)))
        rec("s16_log_device_info", "c07 line6=" + show(line16(6)))
        rec("s16_log_device_info", "c08 heapRegex=" + boolStr(Regex("^heapSize=\\d+$").matches(line16(7))))
        rec("s16_log_device_info", "c09 line8=" + show(line16(8)))
        rec("s16_log_device_info", "c10 line9=" + show(line16(9)))
        rec("s16_log_device_info", "c11 lineCount=" + lines16.size)

        val dir17 = File(tmpRoot, "s17")
        val logs17 = File(dir17, "logs")
        logs17.mkdirs()
        val oldLog = File(logs17, "old.log")
        oldLog.writeText("old")
        oldLog.setLastModified(System.currentTimeMillis() - 8L * 24 * 3600 * 1000)
        val okLog = File(logs17, "ok.log")
        okLog.writeText("ok")
        val lckLog = File(logs17, "x.lck")
        lckLog.writeText("lck")
        val ctx17 = Context()
        ctx17.externalCacheDir = dir17
        SettingsGatewayStub.currentSettings.recordLog = false
        LogUtils.init(ctx17)
        val extra17 = logs17.listFiles()!!.map { it.name }.filter { !it.startsWith("appLog-") }.sorted()
        rec("s17_log_init_files", "c01 extra=" + extra17.joinToString(","))
        rec("s17_log_init_files", "c02 oldGone=" + boolStr(!oldLog.exists()) + " lckGone=" + boolStr(!lckLog.exists()) +
            " okKept=" + boolStr(okLog.exists()))
        fun appLog17(): File? = logs17.listFiles()?.filter { it.name.startsWith("appLog-") }?.sortedBy { it.name }?.firstOrNull()
        fun content17(): String = appLog17()?.let { readIfExists(it) } ?: ""
        LogUtils.d("T", "m1")
        run {
            val hs = LogUtils.logger.handlers
            for (h in hs) h.flush()
        }
        rec("s17_log_init_files", "c03 lenAfterOff=" + content17().length)
        SettingsGatewayStub.currentSettings.recordLog = true
        LogUtils.upLevel()
        LogUtils.d("T", "m2")
        LogUtils.e("T", "err")
        run {
            val hs = LogUtils.logger.handlers
            for (h in hs) h.flush()
        }
        val content17 = content17()
        val lines17 = content17.split("\n").filter { it.length > 0 }
        rec("s17_log_init_files", "c04 lineCount=" + lines17.size)
        val lineOk = lines17.size == 2 && lines17.all {
            Regex("^\\d{2}-\\d{2}-\\d{2} \\d{2}:\\d{2}:\\d{2}\\.\\d{3}: T (m2|err)$").matches(it)
        }
        rec("s17_log_init_files", "c05 linesOk=" + boolStr(lineOk))
        rec("s17_log_init_files", "c06 appLogCount=" + (logs17.listFiles()?.count { it.name.startsWith("appLog-") && it.name.endsWith(".txt") } ?: -1))
        run {
            val hs = LogUtils.logger.handlers.toList()
            for (h in hs) {
                h.flush()
                h.close()
                LogUtils.logger.removeHandler(h)
            }
        }
        val ctx17b = Context()
        ctx17b.externalCacheDir = null
        LogUtils.init(ctx17b)
        rec("s17_log_init_files", "c07 nullCtxHandlers=" + LogUtils.logger.handlers.size)

        // ---------------- HandlerUtils ----------------
        Handler.clearQueue()
        SystemClock.now = 1000L
        Looper.mainThread = Thread.currentThread()
        Build.VERSION.SDK_INT = 30
        rec("s18_handler_run", "c01 isMain=" + boolStr(isMainThread))
        var exec18 = 0
        runOnUI { exec18++ }
        rec("s18_handler_run", "c02 runOnUI-main=exec:" + exec18 + " queued:" + Handler.pendingCount())
        val w18 = IntArray(2)
        val t18 = Thread {
            Handler.clearQueue()
            runOnUI { exec18++ }
            w18[0] = exec18
            w18[1] = Handler.pendingCount()
        }
        t18.start()
        t18.join()
        rec("s18_handler_run", "c03 runOnUI-worker-before=exec:" + w18[0] + " queued:" + w18[1])
        Handler.drainDue()
        rec("s18_handler_run", "c04 runOnUI-worker-after=exec:" + exec18 + " queued:" + Handler.pendingCount())
        var io18 = 0
        TestScope.runOnIO { io18++ }
        rec("s18_handler_run", "c05 runOnIO-main=exec:" + io18)
        val wI18 = IntArray(1)
        val t18b = Thread {
            var n = 0
            TestScope.runOnIO { n++ }
            wI18[0] = n
        }
        t18b.start()
        t18b.join()
        rec("s18_handler_run", "c06 runOnIO-worker=exec:" + wI18[0])

        // ---------------- Debounce / Throttle ----------------
        resetClock(1000L)
        var n19 = 0
        val d19 = Debounce<String>(wait = 100L, maxWait = -1L, leading = false, trailing = true) {
            n19++
            "r$n19"
        }
        rec("s19_debounce_basic", "c01 invoke=" + show(d19.invoke()) + " pending=" + d19.pending() + " n=" + n19)
        SystemClock.now = 1050L
        rec("s19_debounce_basic", "c02 invoke=" + show(d19.invoke()) + " pending=" + d19.pending() + " n=" + n19)
        SystemClock.now = 1100L
        Handler.drainDue()
        rec("s19_debounce_basic", "c03 at1100 n=" + n19 + " pending=" + d19.pending())
        SystemClock.now = 1150L
        Handler.drainDue()
        rec("s19_debounce_basic", "c04 at1150 n=" + n19 + " pending=" + d19.pending())
        rec("s19_debounce_basic", "c05 flush=" + show(d19.flush()) + " n=" + n19 + " pending=" + d19.pending())
        resetClock(1000L)
        var n20 = 0
        val d20 = Debounce<String>(wait = 100L, maxWait = -1L, leading = true, trailing = true) {
            n20++
            "r$n20"
        }
        rec("s20_debounce_leading", "c01 invoke=" + show(d20.invoke()) + " pending=" + d20.pending() + " n=" + n20)
        SystemClock.now = 1030L
        rec("s20_debounce_leading", "c02 invoke=" + show(d20.invoke()) + " pending=" + d20.pending() + " n=" + n20)
        SystemClock.now = 1100L
        Handler.drainDue()
        rec("s20_debounce_leading", "c03 at1100 n=" + n20 + " pending=" + d20.pending())
        SystemClock.now = 1130L
        Handler.drainDue()
        rec("s20_debounce_leading", "c04 at1130 n=" + n20 + " pending=" + d20.pending())
        rec("s20_debounce_leading", "c05 flush=" + show(d20.flush()) + " n=" + n20)

        resetClock(1000L)
        var n21 = 0
        val d21 = Debounce<String>(wait = 100L, maxWait = 150L, leading = false, trailing = true) {
            n21++
            "r$n21"
        }
        rec("s21_debounce_maxwait", "c01 maxWait=" + d21.maxWait + " wait=" + d21.wait)
        rec("s21_debounce_maxwait", "c02 invoke=" + show(d21.invoke()) + " pending=" + d21.pending() + " n=" + n21)
        SystemClock.now = 1050L
        rec("s21_debounce_maxwait", "c03 invoke=" + show(d21.invoke()) + " pending=" + d21.pending() + " n=" + n21)
        SystemClock.now = 1070L
        rec("s21_debounce_maxwait", "c04 invoke=" + show(d21.invoke()) + " pending=" + d21.pending() + " n=" + n21)
        SystemClock.now = 1150L
        Handler.drainDue()
        rec("s21_debounce_maxwait", "c05 at1150 n=" + n21 + " pending=" + d21.pending())
        rec("s21_debounce_maxwait", "c06 flush=" + show(d21.flush()) + " n=" + n21)
        resetClock(1000L)
        var n21b = 0
        val d21b = Debounce<String>(wait = 100L, maxWait = 150L, leading = false, trailing = true) {
            n21b++
            "r$n21b"
        }
        rec("s21_debounce_maxwait", "c07 invoke@1000=" + show(d21b.invoke()))
        SystemClock.now = 1150L
        rec("s21_debounce_maxwait", "c08 invoke@1150=" + show(d21b.invoke()) + " pending=" + d21b.pending())
        Handler.drainDue()
        rec("s21_debounce_maxwait", "c09 drain@1150 n=" + n21b + " pending=" + d21b.pending())
        SystemClock.now = 1250L
        Handler.drainDue()
        rec("s21_debounce_maxwait", "c10 drain@1250 n=" + n21b + " pending=" + d21b.pending())

        resetClock(1000L)
        var n22 = 0
        val d22 = Debounce<String>(wait = 100L, maxWait = -1L, leading = false, trailing = true) {
            n22++
            "r$n22"
        }
        rec("s22_debounce_cancel_flush", "c01 invoke=" + show(d22.invoke()) + " pending=" + d22.pending())
        SystemClock.now = 1050L
        d22.cancel()
        rec("s22_debounce_cancel_flush", "c02 afterCancel pending=" + d22.pending() + " queued=" + Handler.pendingCount())
        rec("s22_debounce_cancel_flush", "c03 flushAfterCancel=" + show(d22.flush()))
        SystemClock.now = 1200L
        Handler.drainDue()
        rec("s22_debounce_cancel_flush", "c04 afterAdvance n=" + n22 + " pending=" + d22.pending())
        SystemClock.now = 1300L
        rec("s22_debounce_cancel_flush", "c05 invoke=" + show(d22.invoke()) + " pending=" + d22.pending())
        SystemClock.now = 1350L
        rec("s22_debounce_cancel_flush", "c06 flush=" + show(d22.flush()) + " n=" + n22 + " pending=" + d22.pending())
        SystemClock.now = 1500L
        Handler.drainDue()
        rec("s22_debounce_cancel_flush", "c07 afterAdvance2 n=" + n22 + " pending=" + d22.pending())

        resetClock(1000L)
        var n23 = 0
        val d23 = Debounce<String>(wait = 100L, maxWait = -1L, leading = true, trailing = false) {
            n23++
            "r$n23"
        }
        rec("s23_debounce_trailing_false", "c01 invoke=" + show(d23.invoke()) + " pending=" + d23.pending() + " n=" + n23)
        SystemClock.now = 1050L
        rec("s23_debounce_trailing_false", "c02 invoke=" + show(d23.invoke()) + " pending=" + d23.pending() + " n=" + n23)
        SystemClock.now = 1100L
        Handler.drainDue()
        rec("s23_debounce_trailing_false", "c03 at1100 n=" + n23 + " pending=" + d23.pending())
        SystemClock.now = 1150L
        Handler.drainDue()
        rec("s23_debounce_trailing_false", "c04 at1150 n=" + n23 + " pending=" + d23.pending())
        SystemClock.now = 2000L
        var n23b = 0
        val d23b = Debounce<String>(wait = 100L, maxWait = -1L, leading = false, trailing = false) {
            n23b++
            "r$n23b"
        }
        rec("s23_debounce_trailing_false", "c05 none=" + show(d23b.invoke()) + " pending=" + d23b.pending())
        SystemClock.now = 2100L
        Handler.drainDue()
        rec("s23_debounce_trailing_false", "c06 noneAt2100 n=" + n23b + " pending=" + d23b.pending())

        resetClock(1000L)
        var n24 = 0
        val d24 = Debounce<String>(wait = 100L, maxWait = -1L, leading = false, trailing = true) {
            n24++
            "r$n24"
        }
        rec("s24_debounce_clock_back", "c01 invoke@1000=" + show(d24.invoke()) + " pending=" + d24.pending())
        SystemClock.now = 500L
        rec("s24_debounce_clock_back", "c02 invoke@500=" + show(d24.invoke()) + " pending=" + d24.pending())
        SystemClock.now = 1100L
        Handler.drainDue()
        rec("s24_debounce_clock_back", "c03 at1100 n=" + n24 + " pending=" + d24.pending())

        resetClock(1000L)
        var n25 = 0
        val th25 = Throttle<String>(wait = 100L) {
            n25++
            "r$n25"
        }
        rec("s25_throttle", "c00 wait=" + th25.wait + " maxWait=" + th25.maxWait + " leading=" + th25.leading +
            " trailing=" + th25.trailing)
        rec("s25_throttle", "c01 invoke=" + show(th25.invoke()) + " pending=" + th25.pending() + " n=" + n25)
        SystemClock.now = 1050L
        rec("s25_throttle", "c02 invoke=" + show(th25.invoke()) + " pending=" + th25.pending() + " n=" + n25)
        SystemClock.now = 1100L
        Handler.drainDue()
        rec("s25_throttle", "c03 at1100 n=" + n25 + " pending=" + th25.pending())
        SystemClock.now = 1200L
        rec("s25_throttle", "c04 invoke=" + show(th25.invoke()) + " pending=" + th25.pending() + " n=" + n25)
        SystemClock.now = 1250L
        rec("s25_throttle", "c05 invoke=" + show(th25.invoke()) + " pending=" + th25.pending() + " n=" + n25)
        SystemClock.now = 1300L
        Handler.drainDue()
        rec("s25_throttle", "c06 at1300 n=" + n25 + " pending=" + th25.pending())
        SystemClock.now = 2000L
        var n25b = 0
        val th25b = throttle<String>(wait = 50L) {
            n25b++
            "t$n25b"
        }
        rec("s25_throttle", "c07 factoryType=" + (th25b is Throttle) + " maxWait=" + th25b.maxWait + " wait=" + th25b.wait)
        rec("s25_throttle", "c08 factoryInvoke=" + show(th25b.invoke()) + " n=" + n25b)
        SystemClock.now = 2050L
        Handler.drainDue()
        rec("s25_throttle", "c09 factoryAt2050 n=" + n25b + " pending=" + th25b.pending())

        resetClock(1000L)
        var n26 = 0
        val d26 = debounce<String>(wait = 100L) {
            n26++
            "x$n26"
        }
        rec("s26_debounce_factory", "c00 wait=" + d26.wait + " maxWait=" + d26.maxWait + " leading=" + d26.leading +
            " trailing=" + d26.trailing)
        rec("s26_debounce_factory", "c01 invoke=" + show(d26.invoke()) + " pending=" + d26.pending() + " n=" + n26)
        SystemClock.now = 1100L
        Handler.drainDue()
        rec("s26_debounce_factory", "c02 at1100 n=" + n26 + " pending=" + d26.pending())
        var n26b = 0
        val d26b = debounce<String>(wait = 100L, maxWait = 120L, leading = true, trailing = false) {
            n26b++
            "y$n26b"
        }
        rec("s26_debounce_factory", "c03 maxWait=" + d26b.maxWait + " leading=" + d26b.leading +
            " trailing=" + d26b.trailing + " invoke=" + show(d26b.invoke()) + " n=" + n26b)

        print(render())
    }

    private fun render(): String {
        val sb = StringBuilder()
        sb.append("[")
        var gi = 0
        for ((k, v) in scenarios) {
            if (gi > 0) sb.append(",")
            sb.append("{\"scenario\":\"").append(k).append("\",\"pages\":[")
            for ((pi, t) in v.withIndex()) {
                if (pi > 0) sb.append(",")
                sb.append("{\"text\":\"").append(esc(t)).append("\"}")
            }
            sb.append("]}")
            gi++
        }
        sb.append("]")
        return sb.toString()
    }
}
