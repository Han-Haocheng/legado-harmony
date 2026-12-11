package io.legado.app.data.entities

import android.webkit.JavascriptInterface
import io.legado.app.help.CacheManager

interface BaseSourceLike {
    fun getKey(): String
}

interface BaseSourceBlockHost : BaseSourceLike

// 块内容挂到宿主类（块原文自带 setTemporaryVariable/getTemporaryVariable 默认实现）
abstract class BaseSourceVariableFamily : BaseSourceBlockHost {
    fun removeLoginInfo() {
        CacheManager.delete("userInfo_${getKey()}")
    }

    /**
     * 设置自定义变量
     * @param variable 变量内容
     */
    fun setVariable(variable: String?) {
        if (variable != null) {
            CacheManager.put("sourceVariable_${getKey()}", variable)
        } else {
            CacheManager.delete("sourceVariable_${getKey()}")
        }
    }

    /**
     * 设置自定义变量
     * 新,统一为put名称存变量
     */
    @JavascriptInterface
    fun putVariable(variable: String?) {
        if (variable != null) {
            CacheManager.put("sourceVariable_${getKey()}", variable)
        } else {
            CacheManager.delete("sourceVariable_${getKey()}")
        }
    }

    /**
     * 获取自定义变量
     */
    @JavascriptInterface
    fun getVariable(): String {
        getTemporaryVariable()?.let {
            return it
        }
        return CacheManager.get("sourceVariable_${getKey()}") ?: ""
    }

    fun setTemporaryVariable(variable: String?) {
    }

    fun getTemporaryVariable(): String? {
        return null
    }


}
