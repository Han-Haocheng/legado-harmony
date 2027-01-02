package androidx.lifecycle

import android.app.Service
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob

/**
 * 边界替身：androidx.lifecycle.LifecycleService + lifecycleScope。
 * 每个实例一个 CoroutineScope（SupervisorJob + IO），onDestroy 时取消其 Job。
 */
private val lifecycleScopes: java.util.WeakHashMap<LifecycleService, CoroutineScope> =
    java.util.WeakHashMap()

open class LifecycleService : Service() {
    override fun onDestroy() {
        super.onDestroy()
        lifecycleScopes[this]?.coroutineContext?.get(Job)?.cancel()
        lifecycleScopes.remove(this)
    }
}

val LifecycleService.lifecycleScope: CoroutineScope
    get() = lifecycleScopes.getOrPut(this) { CoroutineScope(SupervisorJob() + Dispatchers.IO) }
