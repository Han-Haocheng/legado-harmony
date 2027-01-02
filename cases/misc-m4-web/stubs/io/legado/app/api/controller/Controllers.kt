package io.legado.app.api.controller

import io.legado.app.api.ReturnData

/**
 * 边界替身：四个 api controller 的上游调用面。
 * 每次调用记一行 call=<Object>.<method>|arg=<postData 或格式化后的 query 参数>，并返回可预期的 ReturnData：
 * data = "ok:<Object>.<method>:<arg>"（/addLocalBook 的 ReturnData 为 data=true，与上游内联路径一致）。
 * failNext=true 时下一次调用抛 RuntimeException("boom")（测 handlePost/handleGet 的异常兜底）。
 */
object StubControllers {
    val calls: MutableList<String> = mutableListOf()
    var failNext: Boolean = false

    fun reset() {
        calls.clear()
        failNext = false
    }

    fun fmtParameters(parameters: Map<String, List<String>>): String {
        val keys = parameters.keys.sorted()
        return keys.joinToString(";") { k -> k + "=" + (parameters[k] ?: emptyList()).joinToString(",") }
    }

    fun record(name: String, arg: String): ReturnData {
        calls.add("call=" + name + "|arg=" + arg)
        if (failNext) {
            failNext = false
            throw RuntimeException("boom")
        }
        if (name == "BookController.addLocalBook") return ReturnData().setData(true)
        return ReturnData().setData("ok:" + name + ":" + arg)
    }
}

object BookSourceController {
    val sources: ReturnData get() = StubControllers.record("BookSourceController.sources", "")
    fun saveSource(postData: String?): ReturnData = StubControllers.record("BookSourceController.saveSource", postData ?: "null")
    fun saveSources(postData: String?): ReturnData = StubControllers.record("BookSourceController.saveSources", postData ?: "null")
    fun getSource(parameters: Map<String, List<String>>): ReturnData =
        StubControllers.record("BookSourceController.getSource", StubControllers.fmtParameters(parameters))
    fun deleteSources(postData: String?): ReturnData = StubControllers.record("BookSourceController.deleteSources", postData ?: "null")
}

object RssSourceController {
    val sources: ReturnData get() = StubControllers.record("RssSourceController.sources", "")
    fun saveSource(postData: String?): ReturnData = StubControllers.record("RssSourceController.saveSource", postData ?: "null")
    fun saveSources(postData: String?): ReturnData = StubControllers.record("RssSourceController.saveSources", postData ?: "null")
    fun getSource(parameters: Map<String, List<String>>): ReturnData =
        StubControllers.record("RssSourceController.getSource", StubControllers.fmtParameters(parameters))
    fun deleteSources(postData: String?): ReturnData = StubControllers.record("RssSourceController.deleteSources", postData ?: "null")
}

object ReplaceRuleController {
    val allRules: ReturnData get() = StubControllers.record("ReplaceRuleController.allRules", "")
    fun saveRule(postData: String?): ReturnData = StubControllers.record("ReplaceRuleController.saveRule", postData ?: "null")
    fun delete(postData: String?): ReturnData = StubControllers.record("ReplaceRuleController.delete", postData ?: "null")
    fun testRule(postData: String?): ReturnData = StubControllers.record("ReplaceRuleController.testRule", postData ?: "null")
}

object BookController {
    fun getBookshelf(parameters: Map<String, List<String>>): ReturnData =
        StubControllers.record("BookController.getBookshelf", StubControllers.fmtParameters(parameters))
    fun getChapterList(parameters: Map<String, List<String>>): ReturnData =
        StubControllers.record("BookController.getChapterList", StubControllers.fmtParameters(parameters))
    fun refreshToc(parameters: Map<String, List<String>>): ReturnData =
        StubControllers.record("BookController.refreshToc", StubControllers.fmtParameters(parameters))
    fun getBookContent(parameters: Map<String, List<String>>): ReturnData =
        StubControllers.record("BookController.getBookContent", StubControllers.fmtParameters(parameters))
    fun getCover(parameters: Map<String, List<String>>): ReturnData =
        StubControllers.record("BookController.getCover", StubControllers.fmtParameters(parameters))
    fun getImg(parameters: Map<String, List<String>>): ReturnData =
        StubControllers.record("BookController.getImg", StubControllers.fmtParameters(parameters))
    fun getWebReadConfig(): ReturnData = StubControllers.record("BookController.getWebReadConfig", "")
    fun saveWebReadConfig(postData: String?): ReturnData =
        StubControllers.record("BookController.saveWebReadConfig", postData ?: "null")
    fun saveBook(postData: String?): ReturnData = StubControllers.record("BookController.saveBook", postData ?: "null")
    fun deleteBook(postData: String?): ReturnData = StubControllers.record("BookController.deleteBook", postData ?: "null")
    fun saveBookProgress(postData: String?): ReturnData =
        StubControllers.record("BookController.saveBookProgress", postData ?: "null")
    fun addLocalBook(parameters: Map<String, List<String>>, files: Map<String, String>): ReturnData =
        StubControllers.record("BookController.addLocalBook", StubControllers.fmtParameters(parameters))
}
