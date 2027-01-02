package android.app

import android.content.Context
import android.content.Intent
import probe.Probe

/** 边界替身：android.app.Service / Notification / NotificationManager 的最小面。 */
open class Service : Context() {
    companion object {
        const val START_STICKY: Int = 1
        const val START_NOT_STICKY: Int = 2
        const val START_REDELIVER_INTENT: Int = 3
    }

    open fun onCreate() {
    }

    open fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int = START_STICKY

    open fun onDestroy() {
    }

    fun stopSelf() {
        Probe.record("service.stopSelf")
    }

    fun startForeground(id: Int, notification: Notification) {
        Probe.record("service.startForeground:" + id + "|" + Probe.snapshot(notification))
    }
}

class Notification {
    var channelId: String = ""
    var smallIcon: String = ""
    var subText: String = ""
    var visibility: Int = 0
    var group: String = ""
    var groupSummary: Boolean = false
    var contentIntent: String = ""
    var contentText: String = ""
    var deleteIntent: String = ""
    var onlyAlertOnce: Boolean = false
    var ongoing: Boolean = false
    val actions: MutableList<String> = mutableListOf()

    fun copyFrom(other: Notification): Notification {
        channelId = other.channelId
        smallIcon = other.smallIcon
        subText = other.subText
        visibility = other.visibility
        group = other.group
        groupSummary = other.groupSummary
        contentIntent = other.contentIntent
        contentText = other.contentText
        deleteIntent = other.deleteIntent
        onlyAlertOnce = other.onlyAlertOnce
        ongoing = other.ongoing
        actions.clear()
        actions.addAll(other.actions)
        return this
    }
}

class PendingIntent(val marker: String) {
    override fun toString(): String = marker
}
