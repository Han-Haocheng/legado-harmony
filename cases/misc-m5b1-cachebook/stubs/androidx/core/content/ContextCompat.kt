package androidx.core.content

import android.content.Context
import android.content.Intent

/** 边界替身：ContextCompat.startForegroundService → context.startForegroundService（异常继续上抛）。 */
object ContextCompat {
    fun startForegroundService(context: Context, intent: Intent) {
        context.startForegroundService(intent)
    }
}
