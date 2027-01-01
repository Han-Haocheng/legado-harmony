package androidx.datastore.preferences.core

/** 边界替身：Preferences 及其 Key<T> + 5 个键工厂（类型名仅用于 harness 记账）。 */
class Preferences {
    class Key<T>(val name: String, val typeName: String = "")
}

fun booleanPreferencesKey(name: String): Preferences.Key<Boolean> = Preferences.Key(name, "boolean")
fun intPreferencesKey(name: String): Preferences.Key<Int> = Preferences.Key(name, "int")
fun longPreferencesKey(name: String): Preferences.Key<Long> = Preferences.Key(name, "long")
fun floatPreferencesKey(name: String): Preferences.Key<Float> = Preferences.Key(name, "float")
fun stringPreferencesKey(name: String): Preferences.Key<String> = Preferences.Key(name, "string")
