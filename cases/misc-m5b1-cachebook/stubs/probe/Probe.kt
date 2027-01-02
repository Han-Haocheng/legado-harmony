package probe

import android.app.Notification
import io.legado.app.R

/** 观测记录器：平台替身把可观测副作用写进 events，harness 逐场景输出。 */
object Probe {
    val events: MutableList<String> = mutableListOf()
    private val strings: MutableMap<Int, String> = mutableMapOf()

    fun reset() {
        events.clear()
        strings.clear()
        strings[R.string.cancel] = "Cancel"
        strings[R.string.service_starting] = "Starting service"
        strings[R.string.offline_cache] = "Offline cache"
        strings[R.string.error_no_source] = "No source"
        strings[R.string.error_get_book_info] = "Failed to obtain book information"
        strings[R.string.error_get_chapter_list] = "Failed to obtain chapters list"
    }

    fun record(text: String) {
        events.add(text)
    }

    fun getString(id: Int): String = strings[id] ?: ("#" + id)

    fun snapshot(notification: Notification): String {
        return "channel=" + notification.channelId +
            ",icon=" + notification.smallIcon +
            ",title=" + notification.contentTitle +
            ",text=" + notification.contentText +
            ",progress=" + notification.progress + "/" + notification.progressMax + "/" + notification.indeterminate +
            ",ongoing=" + notification.ongoing +
            ",onlyAlertOnce=" + notification.onlyAlertOnce +
            ",visibility=" + notification.visibility +
            ",actions=" + notification.actions.joinToString("|") +
            ",contentIntent=" + notification.contentIntent
    }
}
