package io.legado.app

/** 边界替身：R.string / R.drawable 资源 id（资源名与 product string.json 同名）。 */
object R {
    object string {
        const val cancel: Int = 0x7f010101
        const val service_starting: Int = 0x7f010102
        const val offline_cache: Int = 0x7f010103
        const val error_no_source: Int = 0x7f010104
        const val error_get_book_info: Int = 0x7f010105
        const val error_get_chapter_list: Int = 0x7f010106
    }

    object drawable {
        const val ic_download: Int = 0x7f020001
        const val ic_stop_black_24dp: Int = 0x7f020002
    }
}
