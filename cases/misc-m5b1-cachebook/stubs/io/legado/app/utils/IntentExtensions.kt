package io.legado.app.utils

import android.app.PendingIntent
import android.content.Intent

/** 边界替身：activityPendingIntent / servicePendingIntent（只保留 kind:code 文本形状）。 */
fun activityPendingIntent(intent: Intent, code: String): PendingIntent {
    return PendingIntent("activity", code)
}

fun <T> servicePendingIntent(action: String): PendingIntent {
    return PendingIntent("service", action)
}
