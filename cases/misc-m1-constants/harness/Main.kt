package io.legado.app.constant

// cases/misc-m1-constants/harness/Main.kt —— 其余逻辑根批 M-1（#709）：A 档常量表 5 件。
// 直接引用 pin commit 的 5 个上游 Kotlin 真身（EventBus / IntentAction / NotificationId / Status / PageAnim），
// 按声明顺序逐项输出 `NAME=VALUE`；与产品 src/scenarios.ts 逐场景同构。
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

    @JvmStatic
    fun main(args: Array<String>) {
        run {
            val s = "s01_eventbus"
            rec(s, "MEDIA_BUTTON=" + EventBus.MEDIA_BUTTON)
            rec(s, "UP_BOOKSHELF=" + EventBus.UP_BOOKSHELF)
            rec(s, "BOOKSHELF_REFRESH=" + EventBus.BOOKSHELF_REFRESH)
            rec(s, "ALOUD_STATE=" + EventBus.ALOUD_STATE)
            rec(s, "TTS_PROGRESS=" + EventBus.TTS_PROGRESS)
            rec(s, "AUDIO_DS=" + EventBus.AUDIO_DS)
            rec(s, "READ_ALOUD_DS=" + EventBus.READ_ALOUD_DS)
            rec(s, "BATTERY_CHANGED=" + EventBus.BATTERY_CHANGED)
            rec(s, "TIME_CHANGED=" + EventBus.TIME_CHANGED)
            rec(s, "AUDIO_SUB_TITLE=" + EventBus.AUDIO_SUB_TITLE)
            rec(s, "AUDIO_STATE=" + EventBus.AUDIO_STATE)
            rec(s, "AUDIO_PROGRESS=" + EventBus.AUDIO_PROGRESS)
            rec(s, "AUDIO_BUFFER_PROGRESS=" + EventBus.AUDIO_BUFFER_PROGRESS)
            rec(s, "AUDIO_SIZE=" + EventBus.AUDIO_SIZE)
            rec(s, "AUDIO_SPEED=" + EventBus.AUDIO_SPEED)
            rec(s, "NOTIFY_MAIN=" + EventBus.NOTIFY_MAIN)
            rec(s, "WEB_SERVICE=" + EventBus.WEB_SERVICE)
            rec(s, "UP_DOWNLOAD=" + EventBus.UP_DOWNLOAD)
            rec(s, "UP_DOWNLOAD_STATE=" + EventBus.UP_DOWNLOAD_STATE)
            rec(s, "SAVE_CONTENT=" + EventBus.SAVE_CONTENT)
            rec(s, "CHECK_SOURCE=" + EventBus.CHECK_SOURCE)
            rec(s, "CHECK_SOURCE_DONE=" + EventBus.CHECK_SOURCE_DONE)
            rec(s, "TIP_COLOR=" + EventBus.TIP_COLOR)
            rec(s, "SOURCE_CHANGED=" + EventBus.SOURCE_CHANGED)
            rec(s, "SEARCH_RESULT=" + EventBus.SEARCH_RESULT)
            rec(s, "UPDATE_READ_ACTION_BAR=" + EventBus.UPDATE_READ_ACTION_BAR)
            rec(s, "UP_SEEK_BAR=" + EventBus.UP_SEEK_BAR)
            rec(s, "READ_ALOUD_PLAY=" + EventBus.READ_ALOUD_PLAY)
            rec(s, "EXPORT_BOOK=" + EventBus.EXPORT_BOOK)
            rec(s, "UP_MANGA_CONFIG=" + EventBus.UP_MANGA_CONFIG)
            rec(s, "PLAY_MODE_CHANGED=" + EventBus.PLAY_MODE_CHANGED)
            rec(s, "REFRESH_BOOK_INFO=" + EventBus.REFRESH_BOOK_INFO)
            rec(s, "REFRESH_BOOK_TOC=" + EventBus.REFRESH_BOOK_TOC)
            rec(s, "REFRESH_BOOK_CONTENT=" + EventBus.REFRESH_BOOK_CONTENT)
            rec(s, "UP_TOC=" + EventBus.UP_TOC)
            rec(s, "UP_ALL_BOOK_TOC=" + EventBus.UP_ALL_BOOK_TOC)
            rec(s, "LOCAL_NETWORK_PERMISSION_REQUIRED=" + EventBus.LOCAL_NETWORK_PERMISSION_REQUIRED)
        }
        run {
            val s = "s02_intent_action"
            rec(s, "start=" + IntentAction.start)
            rec(s, "play=" + IntentAction.play)
            rec(s, "playNew=" + IntentAction.playNew)
            rec(s, "stop=" + IntentAction.stop)
            rec(s, "resume=" + IntentAction.resume)
            rec(s, "continueDownload=" + IntentAction.continueDownload)
            rec(s, "pause=" + IntentAction.pause)
            rec(s, "addTimer=" + IntentAction.addTimer)
            rec(s, "setTimer=" + IntentAction.setTimer)
            rec(s, "setTimerChapters=" + IntentAction.setTimerChapters)
            rec(s, "prevParagraph=" + IntentAction.prevParagraph)
            rec(s, "nextParagraph=" + IntentAction.nextParagraph)
            rec(s, "upTtsSpeechRate=" + IntentAction.upTtsSpeechRate)
            rec(s, "syncReadAloudLayout=" + IntentAction.syncReadAloudLayout)
            rec(s, "refreshReadAloudCast=" + IntentAction.refreshReadAloudCast)
            rec(s, "upTtsProgress=" + IntentAction.upTtsProgress)
            rec(s, "adjustProgress=" + IntentAction.adjustProgress)
            rec(s, "adjustSpeed=" + IntentAction.adjustSpeed)
            rec(s, "adjustGain=" + IntentAction.adjustGain)
            rec(s, "prev=" + IntentAction.prev)
            rec(s, "next=" + IntentAction.next)
            rec(s, "moveTo=" + IntentAction.moveTo)
            rec(s, "init=" + IntentAction.init)
            rec(s, "remove=" + IntentAction.remove)
            rec(s, "stopPlay=" + IntentAction.stopPlay)
            rec(s, "downloadReadAloudAudio=" + IntentAction.downloadReadAloudAudio)
            rec(s, "cancelDownloadReadAloudAudio=" + IntentAction.cancelDownloadReadAloudAudio)
            rec(s, "toggleVideoFloating=" + IntentAction.toggleVideoFloating)
        }
        run {
            val s = "s03_notification_id"
            rec(s, "ReadAloudService=" + NotificationId.ReadAloudService)
            rec(s, "AudioPlayService=" + NotificationId.AudioPlayService)
            rec(s, "CacheBookService=" + NotificationId.CacheBookService)
            rec(s, "ExportBookService=" + NotificationId.ExportBookService)
            rec(s, "WebService=" + NotificationId.WebService)
            rec(s, "DownloadService=" + NotificationId.DownloadService)
            rec(s, "BookSourceCheckService=" + NotificationId.BookSourceCheckService)
            rec(s, "ReadAloudAudioDownload=" + NotificationId.ReadAloudAudioDownload)
            rec(s, "VideoPlayService=" + NotificationId.VideoPlayService)
            rec(s, "Download=" + NotificationId.Download)
            rec(s, "ExportBook=" + NotificationId.ExportBook)
        }
        run {
            val s = "s04_status"
            rec(s, "STOP=" + Status.STOP)
            rec(s, "PLAY=" + Status.PLAY)
            rec(s, "PAUSE=" + Status.PAUSE)
        }
        run {
            val s = "s05_page_anim"
            rec(s, "coverPageAnim=" + PageAnim.coverPageAnim)
            rec(s, "slidePageAnim=" + PageAnim.slidePageAnim)
            rec(s, "simulationPageAnim=" + PageAnim.simulationPageAnim)
            rec(s, "scrollPageAnim=" + PageAnim.scrollPageAnim)
            rec(s, "fadePageAnim=" + PageAnim.fadePageAnim)
            rec(s, "noAnim=" + PageAnim.noAnim)
            rec(s, "iosCurlPageAnim=" + PageAnim.iosCurlPageAnim)
            rec(s, "googleCurlPageAnim=" + PageAnim.googleCurlPageAnim)
            rec(s, "parallaxPageAnim=" + PageAnim.parallaxPageAnim)
        }
        println(render())
    }
}
