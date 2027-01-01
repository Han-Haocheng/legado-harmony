package io.legado.app.domain.gateway

import io.legado.app.domain.model.AiTaskPresetConfig

/** 边界替身：AiProfileGateway 的本批用面子集（只取 getTaskPreset）。 */
interface AiProfileGateway {
    suspend fun getTaskPreset(taskType: String): AiTaskPresetConfig?
}
