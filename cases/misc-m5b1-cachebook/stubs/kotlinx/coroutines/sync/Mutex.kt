package kotlinx.coroutines.sync

/** 边界替身：kotlinx.coroutines.sync.Mutex / withLock（单线程顺序直通，无争用）。 */
class Mutex

suspend inline fun <T> Mutex.withLock(owner: Any? = null, action: () -> T): T = action()
