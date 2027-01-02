package androidx.lifecycle

import android.app.Service
import android.content.Intent
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.StubScope

/** 边界替身：androidx.lifecycle 的最小面（LifecycleService / lifecycleScope / ViewModel / viewModelScope / Observer）。 */
open class LifecycleService : Service()

val LifecycleService.lifecycleScope: CoroutineScope
    get() = StubScope

open class ViewModel

open class AndroidViewModel(val application: android.app.Application) : ViewModel()

val ViewModel.viewModelScope: CoroutineScope
    get() = StubScope

fun interface Observer<T> {
    fun onChanged(t: T)
}
