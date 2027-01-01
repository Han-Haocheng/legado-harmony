package kotlinx.coroutines.sync

class Semaphore(val permits: Int) {
    fun acquire() {}
    fun release() {}
}
