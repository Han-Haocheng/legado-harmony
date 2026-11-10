package io.legado.app.data.entities

/** 上游 TxtTocRule 的最小集：去掉 Room / Gson 注解，字段与 equals/hashCode 原样保留。 */
data class TxtTocRule(
    var id: Long = System.currentTimeMillis(),
    var name: String = "",
    var chapterRule: String = "",
    var volumeRule: String = "",
    var example: String? = null,
    var serialNumber: Int = -1,
    var enable: Boolean = true
) {

    override fun hashCode(): Int {
        return id.hashCode()
    }

    override fun equals(other: Any?): Boolean {
        if (other is TxtTocRule) {
            return id == other.id
        }
        return false
    }

}
