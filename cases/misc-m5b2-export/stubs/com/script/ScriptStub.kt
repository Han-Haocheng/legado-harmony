package com.script

fun buildScriptBindings(init: (MutableMap<String, Any?>) -> Unit): MutableMap<String, Any?> {
    val map = LinkedHashMap<String, Any?>()
    init(map)
    return map
}
