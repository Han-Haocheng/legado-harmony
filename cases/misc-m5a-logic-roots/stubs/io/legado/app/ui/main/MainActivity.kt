package io.legado.app.ui.main

import android.content.Context
import android.content.Intent

/** 边界替身：MainActivity.createBookSourceManageIntent（只保留 PendingIntent 的 marker 语义）。 */
object MainActivity {
    fun createBookSourceManageIntent(context: Context): Intent = Intent("bookSourceManage")
}
