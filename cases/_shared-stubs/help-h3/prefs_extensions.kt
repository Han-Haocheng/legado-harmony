package io.legado.app.utils

import android.content.SharedPreferences
import androidx.core.content.edit

/** 边界替身：上游 utils/PreferencesExtensions.kt 的一参扩展（LocalConfig 用到） */
fun SharedPreferences.getString(key: String): String? = getString(key, null)
fun SharedPreferences.putString(key: String, value: String) { edit { putString(key, value) } }
fun SharedPreferences.getBoolean(key: String): Boolean = getBoolean(key, false)
fun SharedPreferences.putBoolean(key: String, value: Boolean) { edit { putBoolean(key, value) } }
fun SharedPreferences.getInt(key: String): Int = getInt(key, 0)
fun SharedPreferences.putInt(key: String, value: Int) { edit { putInt(key, value) } }
fun SharedPreferences.getLong(key: String): Long = getLong(key, 0)
fun SharedPreferences.putLong(key: String, value: Long) { edit { putLong(key, value) } }
fun SharedPreferences.remove(key: String) { edit { remove(key) } }