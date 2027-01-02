package com.script.rhino

object RhinoScriptEngine {
    fun eval(jsStr: String, bindings: Map<String, Any?>?): Any? {
        if (jsStr == "throw") throw RuntimeException("eval fail")
        val b = bindings ?: emptyMap<String, Any?>()
        return when (jsStr) {
            "name" -> b["name"]
            "author" -> b["author"]
            "epubIndex" -> b["epubIndex"]
            "name+author" -> (b["name"]?.toString() ?: "") + (b["author"]?.toString() ?: "")
            else -> "JS(" + jsStr + ")"
        }
    }
}
