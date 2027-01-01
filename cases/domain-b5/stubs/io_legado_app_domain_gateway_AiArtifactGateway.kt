package io.legado.app.domain.gateway

import io.legado.app.data.entities.AiArtifact

/** 边界替身：AiArtifactGateway 的本批用面子集（getCachedArtifact / upsertArtifact）。 */
interface AiArtifactGateway {
    suspend fun getCachedArtifact(
        bookUrl: String,
        chapterIndex: Int?,
        taskType: String,
        contentHash: String,
        promptHash: String,
        modelProfileId: String,
    ): AiArtifact?

    suspend fun upsertArtifact(artifact: AiArtifact)
}
