package io.legado.app.utils

import android.content.Context
import android.content.res.Configuration
import splitties.init.appCtx

/** 边界替身：sysConfiguration / Configuration.isNightMode / Context.getPrefInt / getCompatColor / externalFiles */
val sysConfiguration: Configuration get() = appCtx.configuration
val Configuration.isNightMode: Boolean get() = this.night
fun Context.getPrefInt(key: String, defValue: Int = 0): Int =
    (appCtx.settings[key] as? Int) ?: defValue
fun Context.getPrefString(key: String, defValue: String? = null): String? =
    (appCtx.settings[key] as? String) ?: defValue
fun Context.getCompatColor(id: Int): Int = id
val Context.externalFiles: java.io.File get() = this.getExternalFilesDir(null) ?: this.filesDir