package android.text

/** 边界替身：TextUtils.isEmpty(CharSequence)（null 或长度 0 为空）。 */
object TextUtils {
    fun isEmpty(str: CharSequence?): Boolean = str == null || str.length == 0
}
