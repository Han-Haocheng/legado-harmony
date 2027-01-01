package io.legado.app.utils

import android.net.Uri

object NetworkUtils {
    var available: Boolean = true
    fun isAvailable(): Boolean = available
}

fun Uri.isContentScheme(): Boolean = toString().startsWith("content://")
