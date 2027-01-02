package androidx.datastore.preferences.core

/** 边界替身：androidx.datastore.preferences.core.Preferences.Key + string/intPreferencesKey。 */
class Preferences {
    class Key<T>(val name: String)
}

fun stringPreferencesKey(name: String): Preferences.Key<String> = Preferences.Key(name)
fun intPreferencesKey(name: String): Preferences.Key<Int> = Preferences.Key(name)
