package com.jeremyliao.liveeventbus

import androidx.lifecycle.Observer

/** 边界替身：com.jeremyliao.liveeventbus.LiveEventBus（同步观察者表；harness 用 post 触发）。 */
object LiveEventBus {
    private val observers: MutableMap<String, MutableList<Observer<Any>>> = mutableMapOf()

    fun <T> get(key: String): Bus<T> = Bus(key)

    fun post(key: String, value: Any) {
        for (observer in observers[key]?.toList() ?: emptyList()) {
            observer.onChanged(value)
        }
    }

    fun clear() {
        observers.clear()
    }

    class Bus<T>(private val key: String) {
        @Suppress("UNCHECKED_CAST")
        fun observeForever(observer: Observer<Any>) {
            observers.getOrPut(key) { mutableListOf() }.add(observer)
        }

        fun removeObserver(observer: Observer<Any>) {
            observers[key]?.remove(observer)
        }
    }
}
