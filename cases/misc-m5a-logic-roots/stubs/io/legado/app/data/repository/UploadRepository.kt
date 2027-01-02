package io.legado.app.data.repository

/** 边界替身：data/repository/UploadRepository.kt 的接口部分（实现 DirectLinkUpload 未移植）。 */
interface UploadRepository {
    suspend fun upload(
        fileName: String,
        file: Any,
        contentType: String,
    ): String
}
