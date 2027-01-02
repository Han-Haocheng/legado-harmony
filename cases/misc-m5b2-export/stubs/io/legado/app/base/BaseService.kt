package io.legado.app.base

import android.content.Intent
import androidx.lifecycle.LifecycleService

/** 边界替身：BaseService（D-2 不移植）的生命周期三行；onStartCommand 返回 Service 缺省值 1。 */
abstract class BaseService : LifecycleService() {
    private var isForeground: Boolean = false

    override fun onCreate() {
        super.onCreate()
        startForegroundNotification()
        isForeground = true
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (!isForeground) {
            startForegroundNotification()
            isForeground = true
        }
        return super.onStartCommand(intent, flags, startId)
    }

    override fun onDestroy() {
        super.onDestroy()
        isForeground = false
    }

    open fun startForegroundNotification() {
    }
}
