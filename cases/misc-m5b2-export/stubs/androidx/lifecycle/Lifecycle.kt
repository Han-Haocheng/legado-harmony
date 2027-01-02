package androidx.lifecycle

import android.app.Service
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob

/** 边界替身：LifecycleService + lifecycleScope（每实例一个 Scope，onDestroy 取消 Job）。 */
private val lifecycleScopes: java.util.WeakHashMap<LifecycleService, CoroutineScope> = java.util.WeakHashMap()

open class LifecycleService : Service() {
    override fun onDestroy() {
        super.onDestroy()
        lifecycleScopes[this]?.coroutineContext?.get(Job)?.cancel()
        lifecycleScopes.remove(this)
    }
}

val LifecycleService.lifecycleScope: CoroutineScope
    get() = lifecycleScopes.getOrPut(this) { CoroutineScope(SupervisorJob() + Dispatchers.IO) }
