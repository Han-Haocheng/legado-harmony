package kotlinx.coroutines.flow

import kotlinx.coroutines.TestScheduler
import kotlin.coroutines.Continuation
import kotlin.coroutines.CoroutineContext
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.resume
import kotlin.coroutines.startCoroutine
import kotlin.coroutines.suspendCoroutine

/**
 * 边界替身：kotlinx.coroutines.flow 的最小同步实现。
 *  - MutableStateFlow：当前值 + 订阅者 + 变更等待者（first 用）；值相等不重发；
 *  - MutableSharedFlow(extraBufferCapacity)：tryEmit 同步派发给已注册收集者；不缓存历史；
 *  - flow{} / onStart / onCompletion / onEachParallel 为同步顺序收集（无真实并发交错）。
 */
interface FlowCollector<in T> {
    suspend fun emit(value: T)
}

interface Flow<out T> {
    suspend fun collect(collector: FlowCollector<T>)
}

interface StateFlow<out T> : Flow<T> {
    val value: T
}

interface SharedFlow<out T> : Flow<T>

private fun runSuspend(block: suspend () -> Unit) {
    var failure: Throwable? = null
    block.startCoroutine(object : Continuation<Unit> {
        override val context: CoroutineContext
            get() = EmptyCoroutineContext

        override fun resumeWith(result: Result<Unit>) {
            failure = result.exceptionOrNull()
        }
    })
    failure?.let { throw it }
}

class MutableStateFlow<T>(initialValue: T) : StateFlow<T> {
    private var current: T = initialValue
    private val collectors = mutableListOf<FlowCollector<T>>()
    private val changeWaiters = mutableListOf<Continuation<Unit>>()

    override var value: T
        get() = current
        set(newValue) {
            if (newValue != current) {
                current = newValue
                val snapshot = collectors.toList()
                for (collector in snapshot) {
                    runSuspend { collector.emit(newValue) }
                }
                val waiters = changeWaiters.toList()
                changeWaiters.clear()
                for (cont in waiters) {
                    TestScheduler.schedule(0) { cont.resume(Unit) }
                }
            }
        }

    override suspend fun collect(collector: FlowCollector<T>) {
        collector.emit(current)
        collectors.add(collector)
    }

    fun tryEmit(value: T): Boolean {
        this.value = value
        return true
    }

    suspend fun awaitChange() {
        suspendCoroutine<Unit> { cont -> changeWaiters.add(cont) }
    }

    fun subscriberCount(): Int = collectors.size
}

class MutableSharedFlow<T>(extraBufferCapacity: Int = 0) : SharedFlow<T> {
    private val collectors = mutableListOf<FlowCollector<T>>()

    fun tryEmit(value: T): Boolean {
        val snapshot = collectors.toList()
        for (collector in snapshot) {
            runSuspend { collector.emit(value) }
        }
        return true
    }

    override suspend fun collect(collector: FlowCollector<T>) {
        collectors.add(collector)
    }

    fun subscriberCount(): Int = collectors.size
}

fun <T> MutableStateFlow<T>.asStateFlow(): StateFlow<T> = this

fun <T> MutableSharedFlow<T>.asSharedFlow(): SharedFlow<T> = this

fun <T> MutableStateFlow<T>.update(function: (T) -> T) {
    value = function(value)
}

fun <T> flow(block: suspend FlowCollector<T>.() -> Unit): Flow<T> = object : Flow<T> {
    override suspend fun collect(collector: FlowCollector<T>) {
        collector.block()
    }
}

fun <T> Flow<T>.onStart(action: suspend () -> Unit): Flow<T> = object : Flow<T> {
    override suspend fun collect(collector: FlowCollector<T>) {
        action()
        this@onStart.collect(collector)
    }
}

fun <T> Flow<T>.onCompletion(action: suspend () -> Unit): Flow<T> = object : Flow<T> {
    override suspend fun collect(collector: FlowCollector<T>) {
        try {
            this@onCompletion.collect(collector)
        } finally {
            action()
        }
    }
}

suspend fun Flow<*>.collect() {
    this.collect(object : FlowCollector<Any?> {
        override suspend fun emit(value: Any?) {
        }
    })
}

suspend fun <T> StateFlow<T>.first(predicate: suspend (T) -> Boolean): T {
    while (true) {
        val v = value
        if (predicate(v)) return v
        val mutable = this as? MutableStateFlow<T>
            ?: throw IllegalStateException("Flow.first: no matching value")
        mutable.awaitChange()
    }
}
