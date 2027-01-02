package android.content

import probe.Probe

/**
 * 边界替身：android.content.Context / Intent（ExportBookService 用到的面）。
 * getString(resId, *args) 按 Probe 资源串表做 String.format；Intent 支持 String/Int extras。
 */
open class Context {
    open fun getString(resId: Int): String = Probe.getString(resId)

    open fun getString(resId: Int, vararg args: Any?): String {
        val raw = Probe.getString(resId)
        if (args.isEmpty()) return raw
        return try { String.format(raw, *args) } catch (e: Exception) { raw }
    }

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

    fun getStringExtra(name: String): String? = extras[name] as? String

    fun getIntExtra(name: String, defaultValue: Int): Int = (extras[name] as? Int) ?: defaultValue

    fun describe(): String {
        val keys = listOf("bookUrl", "exportPath", "exportType", "epubSize", "epubScope")
        var text = "action=" + (action ?: "null")
        for (key in keys) {
            if (!extras.containsKey(key)) continue
            text += ";" + key + "=" + extras[key].toString()
        }
        return text
    }
}
