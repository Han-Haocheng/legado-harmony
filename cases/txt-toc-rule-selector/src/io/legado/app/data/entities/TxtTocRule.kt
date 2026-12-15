package io.legado.app.data.entities

import com.google.gson.annotations.SerializedName

/**
 * 上游 data/entities/TxtTocRule.kt 的最小集（手工抽取，issue #329）：
 * 去掉 Room 平台注解（@Entity / @PrimaryKey）；Gson @SerializedName（含 alternate = ["rule"]）
 * 与字段 / 默认值 / equals / hashCode 逐行保留。上游 blob sha256 见 README「上游副本」。
 */
data class TxtTocRule(
    var id: Long = System.currentTimeMillis(),
    var name: String = "",
    @SerializedName(value = "chapterRule", alternate = ["rule"])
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