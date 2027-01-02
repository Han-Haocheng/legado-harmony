package android.app

import android.content.Context
import android.content.Intent
import probe.Probe

/** 边界替身：android.app.Service / Notification / PendingIntent / NotificationManager 的最小面。 */
open class Service : Context() {
    companion object {
        const val START_STICKY: Int = 1
        const val START_NOT_STICKY: Int = 2
        const val START_REDELIVER_INTENT: Int = 3
        const val STOP_FOREGROUND_REMOVE: Int = 1
        const val STOP_FOREGROUND_DETACH: Int = 2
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
    var contentTitle: String = ""
    var contentText: String = ""
    var progressMax: Int = 0
    var progress: Int = 0
    var indeterminate: Boolean = false
    var ongoing: Boolean = false
    var onlyAlertOnce: Boolean = false
    var visibility: Int = 0
    val actions: MutableList<String> = mutableListOf()
    var contentIntent: String = ""

    fun copyFrom(other: Notification): Notification {
        channelId = other.channelId
        smallIcon = other.smallIcon
        contentTitle = other.contentTitle
        contentText = other.contentText
        progressMax = other.progressMax
        progress = other.progress
        indeterminate = other.indeterminate
        ongoing = other.ongoing
        onlyAlertOnce = other.onlyAlertOnce
        visibility = other.visibility
        actions.clear()
        actions.addAll(other.actions)
        contentIntent = other.contentIntent
        return this
    }

    override fun toString(): String = "Notification(" + contentText + ")"
}

class PendingIntent(val kind: String, val code: String) {
    override fun toString(): String = kind + ":" + code
}
