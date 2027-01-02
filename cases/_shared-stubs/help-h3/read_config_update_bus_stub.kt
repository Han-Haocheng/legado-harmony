package io.legado.app.ui.book.read

/** 边界替身：ConfigUpdateAction + ReadConfigUpdateBus（ThemeConfigStore.applyDayNight* 的 post 接收方） */
enum class ConfigUpdateAction { UpdateStyle, UpdateBackground, ReloadContent, UpdateSystemUi }

object ReadConfigUpdateBus {
    val posted = mutableListOf<Set<ConfigUpdateAction>>()
    fun post(actions: Set<ConfigUpdateAction>) {
        if (actions.isNotEmpty()) posted.add(actions)
    }
}