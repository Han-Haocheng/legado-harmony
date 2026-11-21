package io.legado.app.help

/**
 * 上游 help/RuleBigDataHelp.kt 的 RSS 分支替身。
 *
 * 上游把每个大变量（>=10000 字符）写成 externalFiles/ruleData/rss/<md5(origin)>/<md5(link)>/<md5(key)>.txt，
 * harness 不能依赖 Android 文件目录，这里换成进程内 Map；键仍是 md5 三段拼接，语义（覆盖/删除/取不到返回
 * null）与上游一致。golden 场景里大变量不会出现（值都 < 10000），这个替身只保证编译与调用路径存在。
 */
import java.security.MessageDigest

object RuleBigDataHelp {
    private val store = hashMapOf<String, String>()

    private fun md5(text: String?): String {
        val md = MessageDigest.getInstance("MD5")
        val bytes = md.digest((text ?: "null").toByteArray(Charsets.UTF_8))
        val sb = StringBuilder()
        for (b in bytes) sb.append(String.format("%02x", b))
        return sb.toString()
    }

    private fun keyOf(origin: String, link: String, key: String): String =
        md5(origin) + "/" + md5(link) + "/" + md5(key)

    fun putRssVariable(origin: String, link: String, key: String, value: String?) {
        val k = keyOf(origin, link, key)
        if (value == null) store.remove(k) else store[k] = value
    }

    fun getRssVariable(origin: String, link: String, key: String): String? = store[keyOf(origin, link, key)]
}
