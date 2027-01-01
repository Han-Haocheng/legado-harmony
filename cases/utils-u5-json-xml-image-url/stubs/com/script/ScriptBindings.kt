package com.script

/** 边界替身：上游 modules/rhino 的 ScriptBindings（NativeObject），本切片只用 put(key, value) 记录绑定。 */
class ScriptBindings {
    val map: MutableMap<String, Any?> = LinkedHashMap()

    fun put(key: String, value: Any?) {
        map[key] = value
    }
}
