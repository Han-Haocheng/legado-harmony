package io.legado.app.base

import android.content.Intent
import androidx.lifecycle.LifecycleService
import androidx.lifecycle.lifecycleScope
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.TestScheduler
import kotlin.coroutines.Continuation
import kotlin.coroutines.CoroutineContext
import kotlin.coroutines.resume
import kotlin.coroutines.startCoroutine
import kotlin.coroutines.suspendCoroutine

/**
 * 边界替身：io.legado.app.base.BaseService（D-2 平台基类，不移植）。
 * 只保留生命周期三行（如 M-5a 口径）与 CacheBookService 用到的 execute(...).onFinally {}：
 *  - execute 返回 StubCoroutine：在虚拟时间 +0 的调度步启动 block（这样调用方能在启动前挂 onFinally）；
 *  - block 完成（或失败）时同步执行 onFinally 块（等同上游 Coroutine 的 finally 回调）。
 */
abstract class BaseService : LifecycleService() {
    private var isForeground: Boolean = false

    override fun onCreate() {
        super.onCreate()
        startForegroundNotification()
        isForeground = true
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (!isForeground) {
            startForegroundNotification()
            isForeground = true
        }
        return super.onStartCommand(intent, flags, startId)
    }

    override fun onDestroy() {
        super.onDestroy()
        isForeground = false
    }

    open fun startForegroundNotification() {
    }

    fun <T> execute(
        scope: CoroutineScope = lifecycleScope,
        context: CoroutineContext = Dispatchers.IO,
        start: Any? = null,
        executeContext: CoroutineContext = Dispatchers.IO,
        semaphore: Any? = null,
        block: suspend CoroutineScope.() -> T
    ): StubCoroutine<T> = StubCoroutine(scope, block)
}

class StubCoroutine<T>(private val scope: CoroutineScope, private val block: suspend CoroutineScope.() -> T) {
    private var finallyBlock: (suspend CoroutineScope.() -> Unit)? = null

    init {
        TestScheduler.schedule(0) {
            var failure: Throwable? = null
            block.startCoroutine(scope, object : Continuation<T> {
                override val context: CoroutineContext
                    get() = scope.coroutineContext

                override fun resumeWith(result: Result<T>) {
                    failure = result.exceptionOrNull()
                    val fb = finallyBlock
                    if (fb != null) {
                        fb.startCoroutine(scope, object : Continuation<Unit> {
                            override val context: CoroutineContext
                                get() = scope.coroutineContext

                            override fun resumeWith(r: Result<Unit>) {
                                r.exceptionOrNull()?.let { throw it }
                            }
                        })
                    }
                }
            })
            if (failure != null) {
                throw failure as Throwable
            }
        }
    }

    fun onFinally(context: Any? = null, block: suspend CoroutineScope.() -> Unit): StubCoroutine<T> {
        finallyBlock = block
        return this
    }
}
