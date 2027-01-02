package io.legado.app.base

import android.content.Intent
import androidx.lifecycle.LifecycleService

/**
 * 边界替身：io.legado.app.base.BaseService（D-2 平台基类，不移植）。
 * 只保留上游 BaseService.kt:29-54 与子类状态机相关的生命周期行为：
 *  - onCreate: super.onCreate(); startForegroundNotification(); isForeground = true
 *  - onStartCommand: !isForeground 时 startForegroundNotification() 并置 isForeground=true
 *  - onDestroy: super.onDestroy(); isForeground = false
 * 不承载上游的 Koin/权限检查（checkPermission）/LifecycleHelp 日志。
 */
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
