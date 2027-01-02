package io.legado.app.utils

import probe.Probe

inline fun <reified EVENT> postEvent(tag: String, event: EVENT) {
    Probe.record("postEvent:" + tag + ":" + event.toString())
}
