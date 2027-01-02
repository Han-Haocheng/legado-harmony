package probe

import android.app.Notification
import io.legado.app.R

/** 观测记录器：平台替身把可观测副作用写进 events，harness 逐场景输出。 */
object Probe {
    val events: MutableList<String> = mutableListOf()
    private val strings: MutableMap<Int, String> = mutableMapOf()
    private val assets: MutableMap<String, ByteArray> = mutableMapOf()

    fun esc(text: String): String = text.replace("\n", "\\n")

    fun reset() {
        events.clear()
        strings.clear()
        assets.clear()
        strings[R.string.service_starting] = "Starting service"
        strings[R.string.export_wait] = "Waiting for export"
        strings[R.string.export_book] = "Export Book"
        strings[R.string.export_book_notification_content] = "Exporting (%s), with %d to be exported."
        strings[R.string.export_success] = "export success"
        strings[R.string.feature_manga_export_checking] = "Checking cached comic pages\u2026"
        strings[R.string.feature_manga_export_progress] = "Exporting comic pages: %d/%d"
        strings[R.string.author_show] = "%s"
        strings[R.string.intro_show] = "Description:%s"
        strings[R.string.img_cover] = "Cover"
        strings[R.string.book_intro] = "Book description"
        strings[R.string.cancel] = "Cancel"
        assets["epub/fonts.css"] = "/*fonts*/".toByteArray(Charsets.UTF_8)
        assets["epub/main.css"] = "/*main*/".toByteArray(Charsets.UTF_8)
        assets["epub/logo.png"] = "PNG".toByteArray(Charsets.UTF_8)
        assets["epub/cover.html"] = "<cover>".toByteArray(Charsets.UTF_8)
        assets["epub/intro.html"] = "<intro>".toByteArray(Charsets.UTF_8)
        assets["epub/chapter.html"] = "<chapter>".toByteArray(Charsets.UTF_8)
    }

    fun record(text: String) {
        events.add(text)
    }

    fun getString(id: Int): String = strings[id] ?: ("#" + id)

    fun getAsset(path: String): ByteArray = assets[path] ?: ByteArray(0)

    fun snapshot(notification: Notification): String {
        return "channel=" + notification.channelId +
            ";icon=" + notification.smallIcon +
            ";subText=" + notification.subText +
            ";visibility=" + notification.visibility +
            ";group=" + notification.group +
            ";groupSummary=" + notification.groupSummary +
            ";contentIntent=" + notification.contentIntent +
            ";contentText=" + notification.contentText +
            ";deleteIntent=" + notification.deleteIntent +
            ";onlyAlertOnce=" + notification.onlyAlertOnce +
            ";ongoing=" + notification.ongoing +
            ";actions=" + notification.actions.joinToString("|")
    }
}
