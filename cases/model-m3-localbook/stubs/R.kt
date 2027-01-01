package io.legado.app

/** [case-glue] 边界替身：Android R 资源 id（只给 ImageProvider 的 3 个引用）。 */
object R {
    object drawable { const val image_loading_error: Int = 1001 }
    object string {
        const val error_image_url_empty: Int = 2001
        const val error_decode_bitmap: Int = 2002
    }
}
