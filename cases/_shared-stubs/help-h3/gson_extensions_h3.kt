package io.legado.app.utils

import com.google.gson.Gson
import com.google.gson.GsonBuilder
import com.google.gson.JsonDeserializationContext
import com.google.gson.JsonDeserializer
import com.google.gson.JsonElement
import com.google.gson.JsonObject
import com.google.gson.JsonSerializationContext
import com.google.gson.JsonSerializer
import com.google.gson.JsonSyntaxException
import com.google.gson.ToNumberPolicy
import com.google.gson.reflect.TypeToken
import io.legado.app.help.config.ThemeConfigStore
import java.lang.reflect.Type

/**
 * 边界替身：上游 utils/GsonExtensions.kt 的 GSON + fromJsonObject / fromJsonArray。
 * GSON = GsonBuilder LONG_OR_DOUBLE + disableHtmlEscaping + prettyPrinting（与上游 INITIAL_GSON 同口径）。
 * 共享 Gson stub 要求 POJO 有无参构造器，而上游 ThemeConfigStore.Config 是 8 参 data class，
 * 故为 Config 注册 JsonDeserializer（字段缺失取 ''/false/0/null，与 Gson 反射缺字段行为等价）。
 */
val GSON: Gson = GsonBuilder()
    .setObjectToNumberStrategy(ToNumberPolicy.LONG_OR_DOUBLE)
    .disableHtmlEscaping()
    .setPrettyPrinting()
    .registerTypeAdapter(ThemeConfigStore.Config::class.java,
        object : JsonSerializer<ThemeConfigStore.Config>, JsonDeserializer<ThemeConfigStore.Config> {
            // 真实 Gson 默认 serializeNulls=false：backgroundImgPath=null 不落 "backgroundImgPath": null；
            // 共享 Gson stub 默认写 null，这里用显式 serializer 保持与上游一致（字段声明序）。
            override fun serialize(src: ThemeConfigStore.Config, typeOfSrc: Type?, context: JsonSerializationContext?): JsonElement {
                val o = JsonObject()
                o.addProperty("themeName", src.themeName)
                o.addProperty("isNightTheme", src.isNightTheme)
                o.addProperty("primaryColor", src.primaryColor)
                o.addProperty("accentColor", src.accentColor)
                o.addProperty("backgroundColor", src.backgroundColor)
                o.addProperty("bottomBackground", src.bottomBackground)
                if (src.backgroundImgPath != null) {
                    o.addProperty("backgroundImgPath", src.backgroundImgPath)
                }
                o.addProperty("backgroundImgBlur", src.backgroundImgBlur)
                return o
            }

            override fun deserialize(json: JsonElement, typeOfT: Type?, context: JsonDeserializationContext?): ThemeConfigStore.Config {
                val o = json.asJsonObject
                fun str(key: String): String {
                    val v = o.get(key)
                    return if (v == null || v.isJsonNull) "" else v.asString
                }
                fun strOrNull(key: String): String? {
                    val v = o.get(key)
                    return if (v == null || v.isJsonNull) null else v.asString
                }
                fun boolOr(key: String, def: Boolean): Boolean {
                    val v = o.get(key)
                    return if (v == null || v.isJsonNull) def else v.asBoolean
                }
                fun intOr(key: String, def: Int): Int {
                    val v = o.get(key)
                    return if (v == null || v.isJsonNull) def else v.asInt
                }
                return ThemeConfigStore.Config(
                    themeName = str("themeName"),
                    isNightTheme = boolOr("isNightTheme", false),
                    primaryColor = str("primaryColor"),
                    accentColor = str("accentColor"),
                    backgroundColor = str("backgroundColor"),
                    bottomBackground = str("bottomBackground"),
                    backgroundImgPath = strOrNull("backgroundImgPath"),
                    backgroundImgBlur = intOr("backgroundImgBlur", 0)
                )
            }
        })
    .create()

inline fun <reified T> genericType(): Type = object : TypeToken<T>() {}.type

inline fun <reified T> Gson.fromJsonObject(json: String?): Result<T> {
    return kotlin.runCatching {
        if (json == null) throw JsonSyntaxException("解析字符串为空")
        fromJson(json, genericType<T>()) as T
    }
}

inline fun <reified T> Gson.fromJsonArray(json: String?): Result<List<T>> {
    return kotlin.runCatching {
        if (json == null) throw JsonSyntaxException("解析字符串为空")
        val type = TypeToken.getParameterized(List::class.java, T::class.java).type
        @Suppress("UNCHECKED_CAST")
        val list = fromJson(json, type) as List<T?>
        list.filterNotNull()
    }
}