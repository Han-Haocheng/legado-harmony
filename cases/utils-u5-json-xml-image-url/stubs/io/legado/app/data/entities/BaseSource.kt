package io.legado.app.data.entities

import com.script.ScriptBindings

/** 边界替身：上游 BaseSource.evalJS 的最小行为（记录 bindings + 由 harness 注入 handler）。 */
class ImageEvalCall(val source: BaseSource, val jsStr: String, val bindings: Map<String, Any?>)

object ImageEvalProbe {
    var handler: (BaseSource, String, Map<String, Any?>) -> Any? = { _, _, _ -> null }
    val calls: MutableList<ImageEvalCall> = mutableListOf()

    fun reset() {
        calls.clear()
        handler = { _, _, _ -> null }
    }
}

interface BaseSource {
    fun evalJS(jsStr: String, bindingsConfig: ScriptBindings.() -> Unit = {}): Any? {
        val bindings = ScriptBindings()
        bindings.bindingsConfig()
        val map = LinkedHashMap<String, Any?>(bindings.map)
        ImageEvalProbe.calls.add(ImageEvalCall(this, jsStr, map))
        return ImageEvalProbe.handler(this, jsStr, map)
    }
}
