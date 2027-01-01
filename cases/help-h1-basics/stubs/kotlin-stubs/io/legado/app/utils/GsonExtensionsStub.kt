package io.legado.app.utils

import com.google.gson.Gson
import com.google.gson.GsonBuilder
import com.google.gson.JsonSyntaxException
import com.google.gson.ToNumberPolicy
import com.google.gson.reflect.TypeToken
import java.lang.reflect.Type

/**
 * 边界替身：io.legado.app.utils.GSON + Gson.fromJsonObject（闭包不含上游 GsonExtensions.kt 全部 233 行；
 * 这里复用 cases/_shared-stubs/gson 共享替身，只暴露 ReplaceAnalyzer 用到的 GSON 与 fromJsonObject）。
 * 语义按上游 GsonExtensions.kt：INITIAL_GSON = GsonBuilder LONG_OR_DOUBLE + disableHtmlEscaping + prettyPrinting；
 * fromJsonObject 对 null/坏 JSON/类型不符 返回 Result.failure；POJO 由共享 Gson 反射按字段名绑定（无参构造器）。
 */
val GSON: Gson = GsonBuilder()
    .setObjectToNumberStrategy(ToNumberPolicy.LONG_OR_DOUBLE)
    .disableHtmlEscaping()
    .setPrettyPrinting()
    .create()

inline fun <reified T> genericType(): Type = object : TypeToken<T>() {}.type

inline fun <reified T> Gson.fromJsonObject(json: String?): Result<T> {
    return kotlin.runCatching {
        if (json == null) throw JsonSyntaxException("解析字符串为空")
        fromJson(json, genericType<T>()) as T
    }
}
