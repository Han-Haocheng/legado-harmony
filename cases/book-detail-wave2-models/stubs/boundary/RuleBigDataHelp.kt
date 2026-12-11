package io.legado.app.help

// 边界桩：上游 RuleBigDataHelp.putBookVariable/getBookVariable（BaseBook 大变量落文件层）。
// 桩内内存表：golden 只断言 BaseBook.putBigVariable 的转发调用发生，不断言文件内容。
object RuleBigDataHelp {
    private val memory = HashMap<String, String?>()

    @JvmStatic
    fun putBookVariable(bookUrl: String, key: String, value: String?) {
        memory["$bookUrl/$key"] = value
    }

    @JvmStatic
    fun getBookVariable(bookUrl: String, key: String): String? = memory["$bookUrl/$key"]
}
