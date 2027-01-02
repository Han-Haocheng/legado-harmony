package io.legado.app

/** 边界替身：R.string / R.drawable 资源 id（资源名与 product string.json 同名）。 */
object R {
    object string {
        const val service_starting: Int = 0x7f010101
        const val export_wait: Int = 0x7f010102
        const val export_book: Int = 0x7f010103
        const val export_book_notification_content: Int = 0x7f010104
        const val export_success: Int = 0x7f010105
        const val feature_manga_export_checking: Int = 0x7f010106
        const val feature_manga_export_progress: Int = 0x7f010107
        const val author_show: Int = 0x7f010108
        const val intro_show: Int = 0x7f010109
        const val img_cover: Int = 0x7f01010a
        const val book_intro: Int = 0x7f01010b
        const val cancel: Int = 0x7f01010c
    }

    object drawable {
        const val ic_export: Int = 0x7f020001
        const val ic_stop_black_24dp: Int = 0x7f020002
    }
}
