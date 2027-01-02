package io.legado.app.help.config

/** 边界替身：上游 help/config/ReadBookConfig.kt 的嵌套 data class Config（ReadStyleResolver 只用到背景三组字段 + copy） */
class ReadBookConfig {
    data class Config(
        val bgType: Int = 0,
        val bgStr: String = "",
        val bgTypeNight: Int = 0,
        val bgStrNight: String = "",
        val bgTypeEInk: Int = 0,
        val bgStrEInk: String = ""
    )
}