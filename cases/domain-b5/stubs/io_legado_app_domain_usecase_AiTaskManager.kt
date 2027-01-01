package io.legado.app.domain.usecase

import io.legado.app.data.entities.AiArtifact
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.runBlockingStub

/**
 * 边界替身：AiTaskManager（真实类已由 cases/ai-task-manager 取证，它不是本批 5 个 usecase 的被测面）。
 * 语义：submit 同步跑 work（挂起体经 runBlockingStub 直接执行，不依赖调度器），记录提交与 reporter 回调；
 * observeTask / observeBookTask 记录调用参数并返回一个空快照流。与 TS 侧 stub 逐项同形。
 */
data class AiTaskSnapshot(
    val id: String,
    val taskType: String,
    val bookUrl: String,
    val chapterIndex: Int? = null,
    val status: Int = 0,
    val output: String? = null,
    val reasoning: String = "",
)

object AiTaskManagerLog {
    val submitted: MutableList<String> = mutableListOf()
    val content: MutableList<String> = mutableListOf()
    val reasoning: MutableList<String> = mutableListOf()
    val observed: MutableList<String> = mutableListOf()
    var lastResult: String = ""

    fun reset() {
        submitted.clear()
        content.clear()
        reasoning.clear()
        observed.clear()
        lastResult = ""
    }

    fun describe(): String =
        "submitted=" + submitted.joinToString(";") +
            "|content=" + content.joinToString("§") +
            "|reasoning=" + reasoning.joinToString("§") +
            "|last=" + lastResult +
            "|observed=" + observed.joinToString(";")
}

interface AiTaskReporter {
    fun appendContent(text: String)
    fun appendReasoning(text: String)
    fun reportToolCall(name: String)
}

class AiTaskManager {
    private inner class RecordingReporter : AiTaskReporter {
        override fun appendContent(text: String) {
            AiTaskManagerLog.content.add(text)
        }

        override fun appendReasoning(text: String) {
            AiTaskManagerLog.reasoning.add(text)
        }

        override fun reportToolCall(name: String) {
            AiTaskManagerLog.observed.add("tool:" + name)
        }
    }

    fun observeTask(taskId: String): Flow<AiTaskSnapshot?> {
        AiTaskManagerLog.observed.add("task:" + taskId)
        return flow { emit(null) }
    }

    fun observeBookTask(
        bookUrl: String,
        taskType: String,
        chapterIndex: Int? = null,
    ): Flow<AiTaskSnapshot?> {
        AiTaskManagerLog.observed.add("book:" + bookUrl + "|" + taskType + "|" + chapterIndex)
        return flow { emit(null) }
    }

    fun submit(
        artifact: AiArtifact,
        work: suspend AiTaskReporter.() -> String,
    ): String {
        AiTaskManagerLog.submitted.add(
            "id=" + artifact.id + "|task=" + artifact.taskType + "|book=" + artifact.bookUrl +
                "|chapter=" + artifact.chapterIndex + "|content=" + artifact.contentHash +
                "|prompt=" + artifact.promptHash + "|model=" + artifact.modelProfileId
        )
        val result = runBlockingStub { RecordingReporter().work() }
        AiTaskManagerLog.lastResult = result
        return artifact.id
    }
}
