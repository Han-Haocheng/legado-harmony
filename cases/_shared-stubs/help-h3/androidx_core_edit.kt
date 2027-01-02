package androidx.core.content

import android.content.SharedPreferences

/** 边界替身：androidx.core.content.edit { ... }（创建 Editor、执行块、apply） */
inline fun SharedPreferences.edit(action: SharedPreferences.Editor.() -> Unit) {
    val editor = edit()
    editor.action()
    editor.apply()
}