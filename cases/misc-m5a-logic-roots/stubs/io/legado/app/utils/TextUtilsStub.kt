package io.legado.app.utils

import android.content.Context
import android.net.Uri
import probe.Probe

/** 边界替身：utils/StringExtensions 的 isUri/isAbsUrl 与 utils 的 Uri.readText（与产品 StringExtensions.ets 同判据）。 */
fun Uri.readText(context: Context): String {
    Probe.record("readText:" + this.toString())
    return Probe.uriText
}

fun String?.isUri(): Boolean {
    if (this == null) {
        return false
    }
    return startsWith("file://", ignoreCase = true) || startsWith("content://", ignoreCase = true)
}

fun String?.isAbsUrl(): Boolean {
    if (this == null) {
        return false
    }
    return startsWith("http://", ignoreCase = true) || startsWith("https://", ignoreCase = true)
}
