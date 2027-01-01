package io.legado.app.utils

import com.google.gson.Gson
import com.google.gson.GsonBuilder
import com.google.gson.JsonSyntaxException
import com.google.gson.ToNumberPolicy
import com.google.gson.reflect.TypeToken
import java.lang.reflect.Type

// 边界替身（C 类）：上游 utils/GsonExtensions.kt 中被 CustomUrl 消费的两个入口。
// 真实 GSON = INITIAL_GSON + 规则实体 adapter；本切片只消费 Map<String, Any> 的 fromJsonObject 与 Map 的 toJson。
// 可证范围：GsonBuilder 选项（LONG_OR_DOUBLE / disableHtmlEscaping / setPrettyPrinting）与 Map 序列化文本形态；
// 失效范围：ExploreRule/SearchRule 等规则实体 adapter、真实 Gson 的 Unsafe 反射路径、并发与缓存。
val INITIAL_GSON: Gson = GsonBuilder()
    .setObjectToNumberStrategy(ToNumberPolicy.LONG_OR_DOUBLE)
    .disableHtmlEscaping()
    .setPrettyPrinting()
    .create()

val GSON: Gson = INITIAL_GSON

inline fun <reified T> genericType(): Type = object : TypeToken<T>() {}.type

inline fun <reified T> Gson.fromJsonObject(json: String?): Result<T> {
    return kotlin.runCatching {
        if (json == null) {
            throw JsonSyntaxException("解析字符串为空")
        }
        fromJson(json, genericType<T>()) as T
    }
}
