package io.legado.app.data.entities

/** 边界替身：上游 data/entities/AiArtifact.kt（字段 + STATUS_* 常量逐项同上游）。 */
data class AiArtifact(
    val id: String,
    val taskType: String,
    val bookUrl: String,
    val chapterIndex: Int? = null,
    val contentHash: String,
    val promptHash: String,
    val modelProfileId: String,
    val status: Int = STATUS_PENDING,
    val output: String? = null,
    val errorMessage: String? = null,
    val schemaVersion: Int = 1,
    val createdAt: Long = 0L,
    val updatedAt: Long = 0L,
) {
    companion object {
        const val STATUS_PENDING = 0
        const val STATUS_RUNNING = 1
        const val STATUS_SUCCESS = 2
        const val STATUS_FAILED = 3
    }
}
