package io.legado.app.utils

import com.google.gson.Gson
import com.google.gson.GsonBuilder

/**
 * 手工抽取的 boundary 替身（issue #329，登记口径见 cases/txt-toc-rule-selector/README.md「证据边界」）。
 *
 * 上游 utils/GsonExtensions.kt:28-40 的 INITIAL_GSON 是
 * GsonBuilder().registerTypeAdapter(Map, MapDeserializerDoubleAsIntFix())
 *   .registerTypeAdapter(Int, IntJsonDeserializer()).registerTypeAdapter(String, StringJsonDeserializer())
 *   .setObjectToNumberStrategy(ToNumberPolicy.LONG_OR_DOUBLE).disableHtmlEscaping().setPrettyPrinting().create()
 * —— 注意它**没有**注册 TocRule.jsonDeserializer（只有 GSON 注册）。
 *
 * 本 case 只用 INITIAL_GSON 跑 TocRule.kt:27 的 primitive 分支（json.asString 再按 TocRule 解析）。
 * 该分支落到本替身与落到上游的差异只有三个自定义适配器：MapFixed / Int / String。
 * TocRule 的 10 个字段全是 String?，三个适配器都不参与该类型的字段映射；
 * 因此对本 case 的三景（object / primitive / null）逐字段同值，替身成立。
 */
val INITIAL_GSON: Gson = GsonBuilder().create()
