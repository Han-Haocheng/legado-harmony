package androidx.datastore.preferences

import android.content.Context
import androidx.datastore.core.DataStore
import androidx.datastore.preferences.core.Preferences
import kotlin.properties.ReadOnlyProperty
import kotlin.reflect.KProperty

/** 边界替身：preferencesDataStore(name) 返回只读委托，getValue 产出带 name 的快照 DataStore。 */
class StubPreferencesDataStore(override val data: Preferences, val name: String) : DataStore<Preferences>

class PreferencesDataStoreDelegate(private val name: String) : ReadOnlyProperty<Context, DataStore<Preferences>> {
    override fun getValue(thisRef: Context, property: KProperty<*>): DataStore<Preferences> =
        StubPreferencesDataStore(Preferences(), name)
}

fun preferencesDataStore(name: String): ReadOnlyProperty<Context, DataStore<Preferences>> =
    PreferencesDataStoreDelegate(name)
