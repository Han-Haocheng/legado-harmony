package android.text

/** 边界替身：android.text.TextUtils.isEmpty（AssetsWeb.kt 的 init 只用到这一个）。 */
object TextUtils {
    @JvmStatic
    fun isEmpty(str: CharSequence?): Boolean = str == null || str.isEmpty()
}
