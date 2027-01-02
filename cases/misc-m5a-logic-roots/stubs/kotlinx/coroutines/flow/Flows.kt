package kotlinx.coroutines.flow

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.StubScope
import kotlinx.coroutines.channels.Channel
import kotlin.coroutines.Continuation
import kotlin.coroutines.CoroutineContext
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.startCoroutine

/** 边界替身：kotlinx.coroutines.flow 的最小同步实现（StateFlow/combine/runningFold/stateIn/callbackFlow）。 */
interface FlowCollector<in T> {
    fun emit(value: T)
}

interface Flow<out T> {
    fun collect(collector: FlowCollector<T>)
}

interface StateFlow<out T> : Flow<T> {
    val value: T
}

class MutableStateFlow<T>(initialValue: T) : StateFlow<T> {
    private var current: T = initialValue
    private val collectors: MutableList<FlowCollector<T>> = mutableListOf()

    override var value: T
        get() = current
        set(newValue) {
            if (newValue != current) {
                current = newValue
                for (collector in collectors.toList()) {
                    collector.emit(newValue)
                }
            }
        }

    override fun collect(collector: FlowCollector<T>) {
        collectors.add(collector)
        collector.emit(current)
    }

    fun compareAndSet(expect: T, update: T): Boolean {
        if (current != expect) {
            return false
        }
        value = update
        return true
    }
}

fun <T> MutableStateFlow<T>.update(function: (T) -> T) {
    value = function(value)
}

fun <T> MutableStateFlow<T>.asStateFlow(): StateFlow<T> = this

object SharingStarted {
    fun WhileSubscribed(stopTimeoutMillis: Long): Long = stopTimeoutMillis
}

fun <T> Flow<T>.stateIn(scope: CoroutineScope, started: Any, initialValue: T): StateFlow<T> {
    val state = MutableStateFlow(initialValue)
    val collector = object : FlowCollector<T> {
        override fun emit(value: T) {
            state.value = value
        }
    }
    collect(collector)
    return state
}

fun <T, R> Flow<T>.runningFold(initial: R, operation: (R, T) -> R): Flow<R> = object : Flow<R> {
    override fun collect(collector: FlowCollector<R>) {
        var acc = initial
        collector.emit(acc)
        this@runningFold.collect(object : FlowCollector<T> {
            override fun emit(value: T) {
                acc = operation(acc, value)
                collector.emit(acc)
            }
        })
    }
}

fun <T1, T2, T3, T4, R> combine(
    flow1: Flow<T1>,
    flow2: Flow<T2>,
    flow3: Flow<T3>,
    flow4: Flow<T4>,
    transform: (T1, T2, T3, T4) -> R,
): Flow<R> = object : Flow<R> {
    override fun collect(collector: FlowCollector<R>) {
        val values = arrayOfNulls<Any?>(4)
        val seen = BooleanArray(4)
        fun tryEmit() {
            if (seen.all { it }) {
                collector.emit(
                    transform(
                        values[0] as T1,
                        values[1] as T2,
                        values[2] as T3,
                        values[3] as T4,
                    )
                )
            }
        }
        flow1.collect(object : FlowCollector<T1> {
            override fun emit(value: T1) {
                values[0] = value
                seen[0] = true
                tryEmit()
            }
        })
        flow2.collect(object : FlowCollector<T2> {
            override fun emit(value: T2) {
                values[1] = value
                seen[1] = true
                tryEmit()
            }
        })
        flow3.collect(object : FlowCollector<T3> {
            override fun emit(value: T3) {
                values[2] = value
                seen[2] = true
                tryEmit()
            }
        })
        flow4.collect(object : FlowCollector<T4> {
            override fun emit(value: T4) {
                values[3] = value
                seen[3] = true
                tryEmit()
            }
        })
    }
}

fun <T1, T2, T3, T4, T5, R> combine(
    flow1: Flow<T1>,
    flow2: Flow<T2>,
    flow3: Flow<T3>,
    flow4: Flow<T4>,
    flow5: Flow<T5>,
    transform: (T1, T2, T3, T4, T5) -> R,
): Flow<R> = object : Flow<R> {
    override fun collect(collector: FlowCollector<R>) {
        val values = arrayOfNulls<Any?>(5)
        val seen = BooleanArray(5)
        fun tryEmit() {
            if (seen.all { it }) {
                collector.emit(
                    transform(
                        values[0] as T1,
                        values[1] as T2,
                        values[2] as T3,
                        values[3] as T4,
                        values[4] as T5,
                    )
                )
            }
        }
        flow1.collect(object : FlowCollector<T1> {
            override fun emit(value: T1) {
                values[0] = value
                seen[0] = true
                tryEmit()
            }
        })
        flow2.collect(object : FlowCollector<T2> {
            override fun emit(value: T2) {
                values[1] = value
                seen[1] = true
                tryEmit()
            }
        })
        flow3.collect(object : FlowCollector<T3> {
            override fun emit(value: T3) {
                values[2] = value
                seen[2] = true
                tryEmit()
            }
        })
        flow4.collect(object : FlowCollector<T4> {
            override fun emit(value: T4) {
                values[3] = value
                seen[3] = true
                tryEmit()
            }
        })
        flow5.collect(object : FlowCollector<T5> {
            override fun emit(value: T5) {
                values[4] = value
                seen[4] = true
                tryEmit()
            }
        })
    }
}

fun <T> Channel<T>.receiveAsFlow(): Flow<T> = this.receiveAsFlowFlow()

fun <T> Flow<T>.collectLatest(action: (T) -> Unit) {
    this.collect(object : FlowCollector<T> {
        override fun emit(value: T) {
            action(value)
        }
    })
}

class ProducerScope<T>(private val collector: FlowCollector<T>) {
    fun trySend(value: T): Boolean {
        collector.emit(value)
        return true
    }

    fun awaitClose(block: () -> Unit) {
        // 同步替身：不挂起等待关闭，注册的清理块不执行（等价 awaitClose 的清理语义在重放侧不参与断言）。
    }
}

fun <T> callbackFlow(block: suspend ProducerScope<T>.() -> Unit): Flow<T> = object : Flow<T> {
    override fun collect(collector: FlowCollector<T>) {
        val scope = ProducerScope(collector)
        var failure: Throwable? = null
        block.startCoroutine(scope, object : Continuation<Unit> {
            override val context: CoroutineContext = EmptyCoroutineContext
            override fun resumeWith(result: Result<Unit>) {
                result.exceptionOrNull()?.let { failure = it }
            }
        })
        if (failure != null) {
            throw failure!!
        }
    }
}
