package io.legado.app

import io.legado.app.api.controller.StubControllers
import io.legado.app.data.appDb
import io.legado.app.data.entities.BookSource
import io.legado.app.data.entities.RssSource
import io.legado.app.data.entities.SearchBook
import io.legado.app.data.repository.SettingsRepository
import io.legado.app.data.repository.StubPrefs
import io.legado.app.domain.gateway.DownloadCacheSettings
import io.legado.app.domain.gateway.DownloadCacheSettingsGateway
import io.legado.app.domain.usecase.BookSearchControl
import io.legado.app.domain.usecase.SearchBooksUseCase
import io.legado.app.domain.usecase.SearchRunEvent
import io.legado.app.model.Debug
import io.legado.app.model.localBook.LocalBook
import io.legado.app.web.KtorServer
import io.legado.app.web.socket.BookSearchWebSocket
import io.legado.app.web.socket.BookSourceDebugWebSocket
import io.legado.app.web.socket.RssSourceDebugWebSocket
import io.legado.app.web.utils.AssetsWeb
import io.ktor.http.content.MultiPartData
import io.ktor.http.content.PartData
import io.ktor.server.application.Application
import io.ktor.server.application.ApplicationCall
import io.ktor.server.engine.KtorStub
import io.ktor.server.routing.RoutingContext
import io.ktor.server.websocket.DefaultWebSocketServerSession
import io.ktor.utils.io.ByteReadChannel
import io.ktor.websocket.Frame
import kotlinx.coroutines.runBlocking
import org.koin.core.context.GlobalContext
import splitties.init.appCtx
import java.security.MessageDigest
import java.util.Base64

/**
 * cases/misc-m4-web/harness/Main.kt —— 其余逻辑根批 M-4（#741）Kotlin golden harness。
 * 被测对象 = pin 2e2c63c3 的 5 个上游 Kotlin 真身（AssetsWeb / 3 个 WebSocket / KtorServer）+ RFC 6455 独立参考实现；
 * 外部依赖（Ktor、Gson、Koin、Debug、appDb、controller）全部经 stubs/ 边界面替身驱动，场景与 src/scenarios.ts 逐行同构。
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
                '\r' -> b.append("\\r")
                '\t' -> b.append("\\t")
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

    private fun hex(bytes: ByteArray): String = bytes.joinToString("") { "%02x".format(it) }
    private fun hex(text: String): String = hex(text.toByteArray(Charsets.UTF_8))

    private fun sessionClosed(s: DefaultWebSocketServerSession): String =
        s.closed.joinToString("¦") { it.code.number.toString() + ":" + it.message }

    private fun addBookAsset(name: String, content: String) {
        appCtx.assets.assets["web/" + name] = content.toByteArray(Charsets.UTF_8)
    }

    // ---------------- s01 AssetsWeb ----------------
    private fun runAssets() {
        val s = "s01_assets_web"
        val assets = appCtx.assets
        assets.assets.clear()
        assets.opened.clear()
        assets.assets["web/index.html"] = "<html>index</html>".toByteArray(Charsets.UTF_8)
        assets.assets["web/assets/app.js"] = "console.log(1);".toByteArray(Charsets.UTF_8)
        assets.assets["custom/index.html"] = "custom".toByteArray(Charsets.UTF_8)
        val w = AssetsWeb("web")
        val mimePaths = listOf("index.html", "a.HTM", "app.js", "style.css", "favicon.ico", "cover.jpg",
            "pic.PNG", "icon.svg", "data.json", "noext", "dir.with.dot/file", "file.txt")
        for (path in mimePaths) {
            rec(s, "mime:" + path + "=" + w.getMimeType(path))
        }
        rec(s, "in:index.html=" + w.getInputStream("index.html")!!.readBytes().decodeToString())
        rec(s, "opened=" + assets.opened.joinToString("|"))
        val in2 = w.getInputStream("//assets//app.js")
        rec(s, "in:assets/app.js=" + (if (in2 == null) "null" else in2.readBytes().decodeToString()))
        rec(s, "opened=" + assets.opened.joinToString("|"))
        val in3 = w.getInputStream("/x.css")
        rec(s, "in:x.css=" + (if (in3 == null) "null" else in3.readBytes().decodeToString()))
        rec(s, "opened=" + assets.opened.joinToString("|"))
        val in4 = w.getInputStream("../../etc/passwd")
        rec(s, "in:passwd=" + (if (in4 == null) "null" else in4.readBytes().decodeToString()))
        rec(s, "opened=" + assets.opened.joinToString("|"))
        val emptyRoot = AssetsWeb("")
        val in5 = emptyRoot.getInputStream("index.html")
        rec(s, "in:emptyroot=" + (if (in5 == null) "null" else in5.readBytes().decodeToString()))
        rec(s, "opened=" + assets.opened.joinToString("|"))
        val customRoot = AssetsWeb("custom/")
        val in6 = customRoot.getInputStream("//index.html")
        rec(s, "in:customroot=" + (if (in6 == null) "null" else in6.readBytes().decodeToString()))
        rec(s, "opened=" + assets.opened.joinToString("|"))
    }

    // ---------------- s02/s03 BookSourceDebugWebSocket ----------------
    private fun runBookSourceDebug() {
        val s2 = "s02_book_debug_invalid_json"
        Debug.reset()
        appDb.bookSourceDao.sources.clear()
        val sess2 = DefaultWebSocketServerSession(listOf(Frame.Text("not json"), Frame.Text("{\"tag\":\"t1\",\"key\":\"k1\"}")))
        runBlocking { BookSourceDebugWebSocket(sess2).handle() }
        rec(s2, "case=non_json|sent=" + sess2.sent.joinToString("¦") + "|closed=" + sessionClosed(sess2))
        Debug.reset()
        val sess2b = DefaultWebSocketServerSession(listOf(Frame.Text("[1,2]"), Frame.Text("{\"tag\":\"t1\",\"key\":\"k1\"}")))
        runBlocking { BookSourceDebugWebSocket(sess2b).handle() }
        rec(s2, "case=json_array|sent=" + sess2b.sent.joinToString("¦") + "|closed=" + sessionClosed(sess2b))
        rec(s2, "starts=" + Debug.starts.joinToString("|") + "|cancels=" + Debug.cancellations.joinToString("|"))

        val s3 = "s03_book_debug_empty_fields"
        val payloads = listOf("{\"tag\":\"\",\"key\":\"k1\"}" to "empty_tag",
            "{\"key\":\"k1\"}" to "missing_tag",
            "{\"tag\":\"   \",\"key\":\"k1\"}" to "blank_tag",
            "{\"tag\":\"t1\",\"key\":\"\"}" to "empty_key",
            "{\"tag\":\"t1\"}" to "missing_key")
        for ((payload, label) in payloads) {
            Debug.reset()
            val sess = DefaultWebSocketServerSession(listOf(Frame.Text(payload)))
            runBlocking { BookSourceDebugWebSocket(sess).handle() }
            rec(s3, "case=" + label + "|sent=" + sess.sent.joinToString("¦") + "|closed=" + sessionClosed(sess))
        }

        val s4 = "s04_book_debug_flow"
        Debug.reset()
        appDb.bookSourceDao.sources["bs1"] = BookSource("bs1", "书源一")
        Debug.bookScript["book:bs1|k1"] = listOf(
            Debug.Event(Debug.EventKind.Message, "m1"),
            Debug.Event(Debug.EventKind.InfoSource, "payload-skip"),
            Debug.Event(Debug.EventKind.TocSource, "toc"),
            Debug.Event(Debug.EventKind.Message, "m2"),
            Debug.Event(Debug.EventKind.Completed, "done")
        )
        val sess4 = DefaultWebSocketServerSession(listOf(Frame.Text("{\"tag\":\"bs1\",\"key\":\"k1\"}")))
        runBlocking { BookSourceDebugWebSocket(sess4).handle() }
        rec(s4, "case=terminal_flow|sent=" + sess4.sent.joinToString("¦") + "|closed=" + sessionClosed(sess4))
        rec(s4, "starts=" + Debug.starts.joinToString("|") + "|cancels=" + Debug.cancellations.joinToString("|"))

        Debug.reset()
        appDb.bookSourceDao.sources["bs1"] = BookSource("bs1", "书源一")
        Debug.bookScript["book:bs1|k1"] = listOf(Debug.Event(Debug.EventKind.Message, "a"))
        val sess4b = DefaultWebSocketServerSession(listOf(Frame.Text("{\"tag\":\"bs1\",\"key\":\"k1\"}"), Frame.Text("not-json")))
        runBlocking { BookSourceDebugWebSocket(sess4b).handle() }
        rec(s4, "case=second_frame_invalid|sent=" + sess4b.sent.joinToString("¦") + "|closed=" + sessionClosed(sess4b))
        rec(s4, "starts=" + Debug.starts.joinToString("|") + "|cancels=" + Debug.cancellations.joinToString("|"))

        Debug.reset()
        val sess4c = DefaultWebSocketServerSession(listOf(Frame.Text("{\"tag\":\"missing\",\"key\":\"k1\"}"),
            Frame.Text("{\"tag\":\"bs1\",\"key\":\"k2\"}")))
        runBlocking { BookSourceDebugWebSocket(sess4c).handle() }
        rec(s4, "case=missing_then_found|sent=" + sess4c.sent.joinToString("¦") + "|closed=" + sessionClosed(sess4c))
        rec(s4, "starts=" + Debug.starts.joinToString("|") + "|cancels=" + Debug.cancellations.joinToString("|"))

        Debug.reset()
        appDb.bookSourceDao.sources["123"] = BookSource("123", "数字源")
        Debug.bookScript["book:123|true"] = listOf(Debug.Event(Debug.EventKind.Message, "coerced"))
        val sess4d = DefaultWebSocketServerSession(listOf(Frame.Text("{\"tag\": 123, \"key\": true}")))
        runBlocking { BookSourceDebugWebSocket(sess4d).handle() }
        rec(s4, "case=gson_coerce|sent=" + sess4d.sent.joinToString("¦") + "|closed=" + sessionClosed(sess4d))
        rec(s4, "starts=" + Debug.starts.joinToString("|") + "|cancels=" + Debug.cancellations.joinToString("|"))
        appDb.bookSourceDao.sources.clear()
    }

    // ---------------- s05 RssSourceDebugWebSocket ----------------
    private fun runRssSourceDebug() {
        val s = "s05_rss_debug"
        Debug.reset()
        appDb.rssSourceDao.sources.clear()
        val sessA = DefaultWebSocketServerSession(listOf(Frame.Text("not json")))
        runBlocking { RssSourceDebugWebSocket(sessA).handle() }
        rec(s, "case=non_json|sent=" + sessA.sent.joinToString("¦") + "|closed=" + sessionClosed(sessA))
        val sessB = DefaultWebSocketServerSession(listOf(Frame.Text("{\"tag\":\"  \"}")))
        runBlocking { RssSourceDebugWebSocket(sessB).handle() }
        rec(s, "case=blank_tag|sent=" + sessB.sent.joinToString("¦") + "|closed=" + sessionClosed(sessB))
        Debug.reset()
        appDb.rssSourceDao.sources["rs1"] = RssSource("rs1", "订阅一")
        Debug.rssScript["rss:rs1"] = listOf(
            Debug.Event(Debug.EventKind.Message, "r1"),
            Debug.Event(Debug.EventKind.SearchSource, "skip"),
            Debug.Event(Debug.EventKind.ContentSource, "skip2"),
            Debug.Event(Debug.EventKind.Error, "r-err")
        )
        val sessC = DefaultWebSocketServerSession(listOf(Frame.Text("{\"tag\":\"rs1\"}")))
        runBlocking { RssSourceDebugWebSocket(sessC).handle() }
        rec(s, "case=terminal_flow|sent=" + sessC.sent.joinToString("¦") + "|closed=" + sessionClosed(sessC))
        rec(s, "starts=" + Debug.starts.joinToString("|") + "|cancels=" + Debug.cancellations.joinToString("|"))
        Debug.reset()
        Debug.rssScript["rss:rs1"] = listOf(Debug.Event(Debug.EventKind.Message, "r2"))
        val sessD = DefaultWebSocketServerSession(listOf(Frame.Text("[1,2]"), Frame.Text("{\"tag\":\"rs1\"}"),
            Frame.Text("{\"tag\":\"missing\"}")))
        runBlocking { RssSourceDebugWebSocket(sessD).handle() }
        rec(s, "case=array_ignored_then_found|sent=" + sessD.sent.joinToString("¦") + "|closed=" + sessionClosed(sessD))
        rec(s, "starts=" + Debug.starts.joinToString("|") + "|cancels=" + Debug.cancellations.joinToString("|"))
        appDb.rssSourceDao.sources.clear()
    }

    // ---------------- s06/s07 BookSearchWebSocket ----------------
    private fun configureKoin(): SearchBooksUseCase {
        GlobalContext.reset()
        val useCase = SearchBooksUseCase()
        val gateway = object : DownloadCacheSettingsGateway {
            override val currentSettings: DownloadCacheSettings = DownloadCacheSettings(7)
        }
        GlobalContext.services[SearchBooksUseCase::class.java.name] = useCase
        GlobalContext.services[DownloadCacheSettingsGateway::class.java.name] = gateway
        GlobalContext.services[SettingsRepository::class.java.name] = SettingsRepository()
        StubPrefs.reset()
        StubPrefs.values["search_scope"] = "group-g"
        StubPrefs.values["match_mode"] = 1
        return useCase
    }

    private fun runBookSearch() {
        val s = "s06_book_search"
        val useCase = configureKoin()
        BookSearchControl.totalResumes = 0
        val sessA = DefaultWebSocketServerSession(listOf(Frame.Text("not json")))
        runBlocking { BookSearchWebSocket(sessA).handle() }
        rec(s, "case=non_json|sent=" + sessA.sent.joinToString("¦") + "|closed=" + sessionClosed(sessA))
        val sessB = DefaultWebSocketServerSession(listOf(Frame.Text("{\"key\":\"   \"}")))
        runBlocking { BookSearchWebSocket(sessB).handle() }
        rec(s, "case=blank_key|sent=" + sessB.sent.joinToString("¦") + "|closed=" + sessionClosed(sessB))
        val sessC = DefaultWebSocketServerSession(listOf(Frame.Text("{\"other\":\"x\"}")))
        runBlocking { BookSearchWebSocket(sessC).handle() }
        rec(s, "case=missing_key|sent=" + sessC.sent.joinToString("¦") + "|closed=" + sessionClosed(sessC))

        useCase.requests.clear()
        StubPrefs.reads.clear()
        useCase.script = { _ ->
            listOf(
                SearchRunEvent.Started,
                SearchRunEvent.Progress(listOf(
                    SearchBook(bookUrl = "u1", name = "B1", author = "A", time = 100L),
                    SearchBook(bookUrl = "u2", name = "B2", time = 200L)
                ), emptyList(), 2, 1, 2),
                SearchRunEvent.Progress(listOf(
                    SearchBook(bookUrl = "u1", time = 100L),
                    SearchBook(bookUrl = "u3", time = 300L)
                ), emptyList(), 3, 2, 2),
                SearchRunEvent.Finished(false, false)
            )
        }
        val sessD = DefaultWebSocketServerSession(listOf(Frame.Text("{\"key\":\" sword \"}")))
        runBlocking { BookSearchWebSocket(sessD).handle() }
        rec(s, "case=happy|sends=" + sessD.sent.size + "|closed=" + sessionClosed(sessD))
        sessD.sent.forEachIndexed { i, text -> rec(s, "case=happy|send[" + i + "]=" + text) }
        rec(s, "case=happy|reads=" + StubPrefs.reads.joinToString("|") + "|resumes=" + BookSearchControl.totalResumes)
        rec(s, "case=happy|exec=" + useCase.requests.joinToString("|"))

        useCase.requests.clear()
        StubPrefs.reads.clear()
        BookSearchControl.totalResumes = 0
        useCase.script = { req ->
            if (req.keyword == "alpha") {
                listOf(SearchRunEvent.Progress(listOf(SearchBook(bookUrl = "u1", time = 1L)), emptyList(), 1, 1, 1),
                    SearchRunEvent.Finished(false, false))
            } else {
                listOf(SearchRunEvent.Progress(listOf(SearchBook(bookUrl = "u1", time = 1L)), emptyList(), 1, 1, 1),
                    SearchRunEvent.Finished(false, false))
            }
        }
        val sessE = DefaultWebSocketServerSession(listOf(Frame.Text("{\"key\":\"alpha\"}"), Frame.Text("{\"key\":\"beta\"}")))
        runBlocking { BookSearchWebSocket(sessE).handle() }
        rec(s, "case=two_searches|sends=" + sessE.sent.size + "|closed=" + sessionClosed(sessE))
        rec(s, "case=two_searches|reads=" + StubPrefs.reads.joinToString("|") + "|resumes=" + BookSearchControl.totalResumes)
        rec(s, "case=two_searches|exec=" + useCase.requests.joinToString("|"))

        useCase.requests.clear()
        StubPrefs.reads.clear()
        useCase.script = { _ -> listOf(SearchRunEvent.Started, SearchRunEvent.Finished(true, false)) }
        val sessF = DefaultWebSocketServerSession(listOf(Frame.Text("{\"key\":\"empty\"}")))
        runBlocking { BookSearchWebSocket(sessF).handle() }
        rec(s, "case=finished_no_progress|sent=" + sessF.sent.joinToString("¦") + "|closed=" + sessionClosed(sessF))

        useCase.script = null
        useCase.throwMessage = "boom"
        val sessG = DefaultWebSocketServerSession(listOf(Frame.Text("{\"key\":\"err\"}")))
        runBlocking { BookSearchWebSocket(sessG).handle() }
        rec(s, "case=throw|sent=" + sessG.sent.joinToString("¦") + "|closeCodes=" + sessG.closed.joinToString(",") { it.code.number.toString() })
        useCase.throwMessage = null

        val s7 = "s07_book_search_array"
        useCase.script = { _ -> listOf(SearchRunEvent.Finished(false, false)) }
        val sessH = DefaultWebSocketServerSession(listOf(Frame.Text("[1,2]"), Frame.Text("{\"key\":\"after\"}")))
        runBlocking { BookSearchWebSocket(sessH).handle() }
        rec(s7, "case=array_ignored_then_search|sent=" + sessH.sent.joinToString("¦") + "|closed=" + sessionClosed(sessH))
    }

    // ---------------- KtorServer ----------------
    private fun runPost(app: Application, path: String, body: String, multipart: MultiPartData? = null): Pair<String, String> {
        val handler = app.routingTable!!.posts[path] ?: return "404" to ""
        val call = ApplicationCall()
        call.scriptedBody = body
        call.scriptedPath = path
        call.scriptedMultipart = multipart
        runBlocking { handler(RoutingContext(call)) }
        return (call.status ?: 0).toString() to call.bodyText
    }

    private fun runGet(app: Application, path: String, query: Map<String, List<String>> = emptyMap()): Triple<String, String, String> {
        val routing = app.routingTable!!
        val handler = routing.gets[path] ?: routing.gets["{...}"] ?: return Triple("404", "", "")
        val call = ApplicationCall()
        call.scriptedPath = path
        call.scriptedQuery = query
        runBlocking { handler(RoutingContext(call)) }
        return Triple((call.status ?: 0).toString(), call.bodyText, call.contentType)
    }

    private fun runKtor() {
        KtorStub.reset()
        val ktor = KtorServer(1122)
        ktor.start()
        val app = KtorStub.apps.last()
        appCtx.assets.assets.clear()
        addBookAsset("index.html", "<html>index</html>")
        addBookAsset("assets/app.js", "console.log(1);")

        val s7 = "s08_ktor_routes"
        val postPaths = listOf("/saveBookSource", "/saveBookSources", "/deleteBookSources", "/saveBook",
            "/deleteBook", "/saveBookProgress", "/saveReadConfig", "/saveRssSource", "/saveRssSources",
            "/deleteRssSources", "/saveReplaceRule", "/deleteReplaceRule", "/testReplaceRule")
        for (path in postPaths) {
            StubControllers.reset()
            val body = "{\"p\":\"" + path + "\"}"
            val (status, text) = runPost(app, path, body)
            rec(s7, "POST " + path + " -> " + status + " | " + text + " | " + StubControllers.calls.joinToString("|"))
        }
        val getPaths = listOf("/getBookSource", "/getBookSources", "/getBookshelf", "/getChapterList", "/refreshToc",
            "/getBookContent", "/cover", "/image", "/getReadConfig", "/getRssSource", "/getRssSources", "/getReplaceRules")
        for (path in getPaths) {
            StubControllers.reset()
            val (status, text, _) = runGet(app, path, mapOf("url" to listOf("u1")))
            rec(s7, "GET " + path + " -> " + status + " | " + text + " | " + StubControllers.calls.joinToString("|"))
        }
        StubControllers.reset()
        val (ns, nb) = runPost(app, "/unknownPost", "{}")
        rec(s7, "POST /unknownPost -> " + ns + " | " + nb)
        val (gs, gb, _) = runGet(app, "/getBookSource", mapOf("url" to listOf("a", "b")))
        rec(s7, "GET multivalue -> " + gs + " | " + gb + " | " + StubControllers.calls.joinToString("|"))

        val s8 = "s09_ktor_static_errors"
        for (path in listOf("/", "/index.html", "/assets/app.js", "/missing.js")) {
            val (status, text, ctype) = runGet(app, path)
            rec(s8, "GET " + path + " -> " + status + " | " + ctype + " | " + text)
        }
        StubControllers.reset()
        val (cs, cb, _) = runGet(app, "/cover")
        rec(s8, "GET /cover(empty) -> " + cs + " | " + cb + " | " + StubControllers.calls.joinToString("|"))
        StubControllers.reset()
        StubControllers.failNext = true
        val (fs, fb) = runPost(app, "/saveBook", "{}")
        rec(s8, "POST fail -> " + fs + " | " + fb)
        StubControllers.reset()
        StubControllers.failNext = true
        val (fgs, fgb, _) = runGet(app, "/getBookshelf", mapOf("url" to listOf("u1")))
        rec(s8, "GET fail -> " + fgs + " | " + fgb)
        StubControllers.reset()
        val (ms, mb) = runPost(app, "/addLocalBook", "")
        rec(s8, "POST /addLocalBook(empty) -> " + ms + " | " + mb + " | " + StubControllers.calls.joinToString("|"))
        LocalBook.reset()
        val multipart = MultiPartData(listOf(
            PartData.FormItem("fileName", "book.txt"),
            PartData.FileItem("fileData", null, ByteReadChannel("hello-book".toByteArray(Charsets.UTF_8)))
        ))
        StubControllers.reset()
        val (ls, lb) = runPost(app, "/addLocalBook", "", multipart)
        rec(s8, "POST /addLocalBook -> " + ls + " | " + lb + " | " + StubControllers.calls.joinToString("|"))
        rec(s8, "savedFileName=" + LocalBook.savedNames.joinToString(","))

        KtorStub.reset()
        val sv = KtorServer(1122)
        sv.start()
        sv.startWebSocket(1123)
        val wsApp = KtorStub.apps.last()
        rec("s10_ktor_ws_routes", "wsRoutes=" + wsApp.routingTable!!.webSockets.keys.joinToString(","))
        sv.stop()
    }

    // ---------------- s11 RFC 6455 独立参考（验产品 WebSocketProtocol） ----------------
    private fun refAcceptKey(key: String): String {
        val sha = MessageDigest.getInstance("SHA-1").digest((key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").toByteArray(Charsets.UTF_8))
        return Base64.getEncoder().encodeToString(sha)
    }

    private fun refFrame(opcode: Int, payload: ByteArray, masked: Boolean, maskKey: IntArray = intArrayOf(0, 0, 0, 0)): ByteArray {
        val out = java.io.ByteArrayOutputStream()
        out.write(0x80 or (opcode and 0x0f))
        val maskBit = if (masked) 0x80 else 0
        if (payload.size <= 125) {
            out.write(maskBit or payload.size)
        } else if (payload.size <= 0xffff) {
            out.write(maskBit or 126)
            out.write((payload.size shr 8) and 0xff)
            out.write(payload.size and 0xff)
        } else {
            out.write(maskBit or 127)
            val l = payload.size.toLong()
            for (i in 7 downTo 0) out.write(((l shr (i * 8)) and 0xff).toInt())
        }
        if (masked) for (k in maskKey) out.write(k)
        for (i in payload.indices) {
            out.write(if (masked) (payload[i].toInt() xor maskKey[i % 4]) and 0xff else payload[i].toInt() and 0xff)
        }
        return out.toByteArray()
    }

    private class RefFrame(val fin: Boolean, val opcode: Int, val masked: Boolean, val payload: ByteArray)

    private fun refDecode(buf: ByteArray, expectMasked: Boolean): Pair<List<RefFrame>, Int> {
        val frames = mutableListOf<RefFrame>()
        var offset = 0
        while (true) {
            if (buf.size - offset < 2) break
            val b0 = buf[offset].toInt() and 0xff
            val b1 = buf[offset + 1].toInt() and 0xff
            val fin = (b0 and 0x80) != 0
            val opcode = b0 and 0x0f
            val masked = (b1 and 0x80) != 0
            var len = b1 and 0x7f
            var pos = offset + 2
            if (len == 126) {
                if (buf.size - pos < 2) break
                len = ((buf[pos].toInt() and 0xff) shl 8) or (buf[pos + 1].toInt() and 0xff)
                pos += 2
            } else if (len == 127) {
                if (buf.size - pos < 8) break
                var l = 0L
                for (i in 0 until 8) l = (l shl 8) or (buf[pos + i].toLong() and 0xff)
                len = l.toInt()
                pos += 8
            }
            if (expectMasked && !masked) break
            val mask = if (masked) {
                if (buf.size - pos < 4) break
                val m = buf.copyOfRange(pos, pos + 4)
                pos += 4
                m
            } else ByteArray(4)
            if (buf.size - pos < len) break
            val payload = ByteArray(len)
            for (i in 0 until len) {
                payload[i] = if (masked) ((buf[pos + i].toInt() and 0xff) xor (mask[i % 4].toInt() and 0xff)).toByte()
                else buf[pos + i]
            }
            pos += len
            frames.add(RefFrame(fin, opcode, masked, payload))
            offset = pos
        }
        return frames to offset
    }

    private fun runWsProtocolReference() {
        val s = "s11_ws_protocol_reference"
        // 协议层没有上游 Kotlin 对照物（平台替身）；golden 由本 harness 的独立 RFC 6455 参考（JDK MessageDigest/Base64）产出
        rec(s, "accept:rfc=" + refAcceptKey("dGhlIHNhbXBsZSBub25jZQ=="))
        rec(s, "accept:rfc2=" + refAcceptKey("x3JJHMbDL1EzLkh9GBhXDw=="))
        rec(s, "accept:short=" + refAcceptKey("abc"))
        val upgrade = "HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: " + refAcceptKey("dGhlIHNhbXBsZSBub25jZQ==") + "\r\n\r\n"
        rec(s, "upgrade:hex=" + hex(upgrade))
        rec(s, "frame:text_hello=" + hex(refFrame(0x1, "hello".toByteArray(Charsets.UTF_8), false)))
        rec(s, "frame:masked_hello=" + hex(refFrame(0x1, "Hello".toByteArray(Charsets.UTF_8), true, intArrayOf(0x37, 0xfa, 0x21, 0x3d))))
        val f130 = refFrame(0x1, "a".repeat(130).toByteArray(Charsets.UTF_8), false)
        rec(s, "frame:len130_header=" + hex(f130.copyOfRange(0, 4)) + "|total=" + f130.size)
        val f70000 = refFrame(0x1, "b".repeat(70000).toByteArray(Charsets.UTF_8), false)
        rec(s, "frame:len70000_header=" + hex(f70000.copyOfRange(0, 10)) + "|total=" + f70000.size)
        val closePayload = byteArrayOf(0x03, 0xe8.toByte()) + "bye".toByteArray(Charsets.UTF_8)
        rec(s, "frame:close_bye=" + hex(refFrame(0x8, closePayload, true, intArrayOf(5, 6, 7, 8))))

        val f1 = refFrame(0x1, "Hello".toByteArray(Charsets.UTF_8), true, intArrayOf(0x37, 0xfa, 0x21, 0x3d))
        val f2 = refFrame(0x1, "世界".toByteArray(Charsets.UTF_8), true, intArrayOf(1, 2, 3, 4))
        val f3 = refFrame(0x8, closePayload, true, intArrayOf(5, 6, 7, 8))
        val combined = f1 + f2 + f3
        val decodedPair = refDecode(combined, true)
        val decoded = decodedPair.first
        rec(s, "decode:count=" + decoded.size + "|consumed=" + decodedPair.second)
        decoded.forEachIndexed { i, f ->
            rec(s, "decode[" + i + "]=op=" + f.opcode + ",fin=" + f.fin + ",masked=" + f.masked + ",hex=" + hex(f.payload))
        }
        val unmaskedPair = refDecode(refFrame(0x1, "hello".toByteArray(), false), true)
        rec(s, "decode:unmasked_error=" + (unmaskedPair.first.isEmpty()))
        val partial = combined.copyOfRange(0, f1.size + 3)
        val partialPair = refDecode(partial, true)
        rec(s, "decode:partial_count=" + partialPair.first.size + "|partial_consumed=" + partialPair.second)
    }

    @JvmStatic
    fun main(args: Array<String>) {
        runAssets()
        runBookSourceDebug()
        runRssSourceDebug()
        runBookSearch()
        runKtor()
        runWsProtocolReference()
        println(render())
    }
}
