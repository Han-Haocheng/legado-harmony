package io.legado.app.model

import io.legado.app.domain.model.readaloud.ReadAloudSessionState
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

/** 边界替身：model/ReadAloudSessionStore（45 行，state: StateFlow<ReadAloudSessionState>）。 */
class ReadAloudSessionStore {
    private val _state = MutableStateFlow(ReadAloudSessionState())
    val state: StateFlow<ReadAloudSessionState>
        get() = _state.asStateFlow()

    fun setState(value: ReadAloudSessionState) {
        _state.value = value
    }
}
