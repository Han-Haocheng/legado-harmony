package io.legado.app.data.entities

// 最小替身：BookChapterExtensions 只用到 variableMap / putVariable / bookUrl / url
class BookChapter {
    val variableMap = HashMap<String, String>()
    var bookUrl: String = ""
    var url: String = ""

    fun putVariable(key: String, value: String?) {
        if (value == null) variableMap.remove(key) else variableMap[key] = value
    }
}
