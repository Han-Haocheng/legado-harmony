package io.legado.app.model

import kotlin.coroutines.CoroutineContext
import org.mozilla.javascript.Scriptable

/**
 * 边界替身：SharedJsScope.getScope(jsLib, coroutineContext)。
 * 只复现 BaseSourceExtensions 可观测的两条契约：jsLib null/空白 → null；否则非空 Scriptable。
 * 真实 SharedJsScope 的 Rhino eval、缓存、网络下载 jsLib 不在本替身语义内（调用记录 calls 供断言透传）。
 */
object SharedJsScope {
    val calls = mutableListOf<String?>()

    fun getScope(jsLib: String?, coroutineContext: CoroutineContext?): Scriptable? {
        calls.add(jsLib)
        if (jsLib.isNullOrBlank()) return null
        return MarkerScope
    }
}

object MarkerScope : Scriptable
