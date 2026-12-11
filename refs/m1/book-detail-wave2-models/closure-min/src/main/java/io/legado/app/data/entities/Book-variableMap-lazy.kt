package io.legado.app.data.entities

import io.legado.app.model.analyzeRule.RuleDataInterface
import io.legado.app.utils.GSON

class BookVariableMapHost(private var variableFieldValue: String? = null) : RuleDataInterface {
    var variable: String?
        get() = variableFieldValue
        set(value) {
            variableFieldValue = value
            variableMapOverride = null
        }
    // 桩语义：块内的 lazy variableMap 在 variable 每次变更后重算（上游 Book 由 GSON 反序列化逐次生效）
    var variableMapOverride: HashMap<String, String>? = null
    override fun putBigVariable(key: String, value: String?) {
    }
    override fun getBigVariable(key: String): String? = null
    override val variableMap: HashMap<String, String> by lazy {
        GSON.fromJsonObject<HashMap<String, String>>(variable).getOrNull() ?: hashMapOf()
    }

}
