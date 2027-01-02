package io.legado.app.utils

import android.content.Context
import android.content.Intent

/** 边界替身：utils 的 PendingIntent 扩展（持有 marker 供通知快照读数）。 */
class StubPendingIntent(val marker: String) {
    override fun toString(): String = marker
}

fun activityPendingIntent(intent: Intent, requestCode: String?): StubPendingIntent =
    StubPendingIntent("activity:" + (requestCode ?: "") + ":" + intent.action)

fun <T> servicePendingIntent(action: String): StubPendingIntent =
    StubPendingIntent("service:" + action)

fun Context.startForegroundServiceCompat(intent: Intent) {
    this.startForegroundService(intent)
}
