package androidx.datastore.preferences.core

/**
 * 边界替身：上游 `Preferences.Key<T>` 来自 androidx.datastore（平台面）。
 * save 路径只用到「键名 + 值类型」这一层（getPreference/LocalPreferencesKeys.X.name），
 * 因此替身只建模 name；不建模 datastore 的持久化、迁移与冲突合并。
 */
class Preferences private constructor() {
    class Key<T>(val name: String)
}

fun booleanPreferencesKey(name: String): Preferences.Key<Boolean> = Preferences.Key(name)

fun stringPreferencesKey(name: String): Preferences.Key<String> = Preferences.Key(name)
