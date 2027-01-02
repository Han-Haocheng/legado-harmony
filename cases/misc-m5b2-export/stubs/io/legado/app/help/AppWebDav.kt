package io.legado.app.help

import android.net.Uri
import probe.Probe

object AppWebDav {
    suspend fun exportWebDav(uri: Uri, fileName: String) {
        Probe.record("webdav.export:" + uri.toString() + "|" + fileName)
    }
}
