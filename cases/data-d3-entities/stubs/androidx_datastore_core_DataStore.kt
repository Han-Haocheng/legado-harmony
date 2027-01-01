package androidx.datastore.core

/** 边界替身：DataStore 接口（只保留 LocalPreferences.kt 委托属性声明所需的类型面）。 */
interface DataStore<T> {
    val data: T
}
