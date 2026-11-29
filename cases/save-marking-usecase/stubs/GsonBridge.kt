package io.legado.app.utils

import com.google.gson.Gson
import com.google.gson.GsonBuilder
import com.google.gson.JsonDeserializer
import com.google.gson.JsonSyntaxException
import com.google.gson.ToNumberPolicy
import com.google.gson.reflect.TypeToken
import io.legado.app.domain.model.TextProcessAnchor
import java.lang.reflect.Type

// 边界替身（C 类）：上游 utils/GsonExtensions.kt 中被本切片消费的两个入口。
//
// 为什么不让 GsonExtensions.kt 原样留在闭包里（prepare.mjs 会把它从闭包删除，见 README §边界 stub）：
// 上游 GSON 的反射绑定走真实 Gson 的 Unsafe 分配，本机 JVM 无法引入 gson jar（gen-golden 无 --classpath，
// 运行命令是 `kotlin -cp <classes>`），只能用 cases/_shared-stubs/gson 的 Java 替身；而该替身 fromJson
// 要求 POJO 有无参构造器，TextProcessAnchor 是「有必填构造参数」的 data class，反射绑定必然失败。
//
// 可证范围：GSON 的 builder 选项与上游一致（LONG_OR_DOUBLE / disableHtmlEscaping / setPrettyPrinting），
// 序列化由替身 Gson 的反射绑定完成（字段声明序、null 省略、Float 原样词法）；
// 反序列化只对 TextProcessAnchor 走顶层注册的树解析 adapter（同为该替身支持的通路）。
// 失效范围：真实 Gson 的 Unsafe 绑定、@SerializedName/字段命名策略、泛型 TypeVariable 解析、
// TextProcessAction 的反射反序列化（引擎 apply() 路径，本切片不在转写面内）。

val INITIAL_GSON: Gson = GsonBuilder()
    .setObjectToNumberStrategy(ToNumberPolicy.LONG_OR_DOUBLE)
    .disableHtmlEscaping()
    .setPrettyPrinting()
    .create()

/** TextProcessAnchor 的树解析：与上游「字段同名、缺省留空、未知字段忽略」的反射绑定同义。 */
private val anchorDeserializer: JsonDeserializer<TextProcessAnchor> =
    JsonDeserializer<TextProcessAnchor> { json, _, _ ->
        val obj = json.asJsonObject
        val position = if (obj.has("chapterPosition") && !obj.get("chapterPosition").isJsonNull) {
            obj.get("chapterPosition").asInt
        } else {
            null
        }
        TextProcessAnchor(
            chapterIndex = if (obj.has("chapterIndex")) obj.get("chapterIndex").asInt else 0,
            chapterPosition = position,
            selectedText = if (obj.has("selectedText")) obj.get("selectedText").asString else "",
            contextBefore = if (obj.has("contextBefore")) obj.get("contextBefore").asString else "",
            contextAfter = if (obj.has("contextAfter")) obj.get("contextAfter").asString else "",
            normalizedTextHash = if (obj.has("normalizedTextHash")) obj.get("normalizedTextHash").asString else "",
        )
    }

val GSON: Gson = INITIAL_GSON.newBuilder()
    .registerTypeAdapter(TextProcessAnchor::class.java, anchorDeserializer)
    .create()

inline fun <reified T> genericType(): Type = object : TypeToken<T>() {}.type

inline fun <reified T> Gson.fromJsonObject(json: String?): Result<T> {
    return kotlin.runCatching {
        if (json == null) {
            throw JsonSyntaxException("解析字符串为空")
        }
        fromJson(json, genericType<T>()) as T
    }
}
