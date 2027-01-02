package androidx.appcompat.app

/** 边界替身：AppCompatDelegate（ThemeConfigStore.initNightMode 只用到三个模式常量与 setDefaultNightMode） */
object AppCompatDelegate {
    const val MODE_NIGHT_NO: Int = 1
    const val MODE_NIGHT_YES: Int = 2
    const val MODE_NIGHT_FOLLOW_SYSTEM: Int = -1
    var lastMode: Int? = null
    fun setDefaultNightMode(mode: Int) {
        lastMode = mode
    }
}