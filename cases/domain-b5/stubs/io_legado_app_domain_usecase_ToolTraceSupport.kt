package io.legado.app.domain.usecase

import io.legado.app.domain.gateway.AiStreamEvent
import io.legado.app.domain.model.AiToolCall

/**
 * 边界替身：AiToolAwareGenerationUseCase.kt:60 只调 result.content.truncateToolOutput()，
 * 并引用 AiChatGenerationUseCase.kt:269 的 ToolTraceBuilder（beginResponse/append/pendingToolCalls）。
 * 本批 AI 流场景不产生 ToolCallDelta，空实现即可逐项对齐被测面。
 */
class ToolTraceBuilder {
    fun beginResponse() {}
    fun append(event: AiStreamEvent.ToolCallDelta) {}
    fun pendingToolCalls(): List<AiToolCall> = emptyList()
}

internal fun String.truncateToolOutput(): String = this
