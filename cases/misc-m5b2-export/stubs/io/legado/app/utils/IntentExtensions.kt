package io.legado.app.utils

import android.app.PendingIntent
import android.content.Context
import android.content.Intent

fun activityPendingIntent(intent: Intent, requestCode: String?): PendingIntent =
    PendingIntent("activity:" + (requestCode ?: ""))

fun <T> servicePendingIntent(action: String): PendingIntent =
    PendingIntent("service:" + action)

fun Context.toastOnUi(message: String?) {
    probe.Probe.record("toast:" + (message ?: "null"))
}
