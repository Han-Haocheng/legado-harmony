package android.content

import probe.Probe

/**
 * 边界替身：android.content.Context / Intent。
 *  - Context.getString(resId) 读 Probe 的资源串表；
 *  - startForegroundService / startService 记录到 Probe（harness 的 TestContext 覆盖为投递服务）；
 *  - Intent 只承载 CacheBook/CacheBookService 用到的 action + extras 面（String/Int/Long/IntArray），
 *    describe() 给 golden 一个稳定文本形状。
 */
open class Context {
    open fun getString(resId: Int): String = Probe.getString(resId)

    open fun startForegroundService(intent: Intent) {
        Probe.record("ctx.startForegroundService:" + intent.describe())
    }

    open fun startService(intent: Intent) {
        Probe.record("ctx.startService:" + intent.describe())
    }
}

class Intent {
    var action: String? = null
    private val extras: LinkedHashMap<String, Any?> = LinkedHashMap()

    constructor()

    constructor(context: Context?, cls: Class<*>?) : this()

    constructor(action: String?) : this() {
        this.action = action
    }

    fun setAction(action: String?): Intent {
        this.action = action
        return this
    }

    fun putExtra(name: String, value: String?): Intent {
        extras[name] = value
        return this
    }

    fun putExtra(name: String, value: Int): Intent {
        extras[name] = value
        return this
    }

    fun putExtra(name: String, value: Long): Intent {
        extras[name] = value
        return this
    }

    fun putExtra(name: String, value: IntArray?): Intent {
        extras[name] = value
        return this
    }

    fun getStringExtra(name: String): String? = extras[name] as? String

    fun getIntExtra(name: String, defaultValue: Int): Int = (extras[name] as? Int) ?: defaultValue

    fun getLongExtra(name: String, defaultValue: Long): Long = (extras[name] as? Long) ?: defaultValue

    fun getIntArrayExtra(name: String): IntArray? = extras[name] as? IntArray

    fun describe(): String {
        val keys = listOf("bookUrl", "source", "start", "end", "indices", "removeRequestId")
        var text = "action=" + (action ?: "null")
        for (key in keys) {
            if (!extras.containsKey(key)) continue
            val value = extras[key]
            val rendered = when (value) {
                is IntArray -> value.joinToString(",", "[", "]")
                null -> "null"
                else -> value.toString()
            }
            text += ";" + key + "=" + rendered
        }
        return text
    }
}
