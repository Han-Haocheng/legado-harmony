package io.legado.app

/** 边界替身：R.string.placeholder_*（CustomTipPlaceholder 标签资源）与 R.color.md_* / R.attr.colorSurface（ThemeConfigStore） */
object R {
    object string {
        const val placeholder_book_name = 1001
        const val placeholder_chapter_title = 1002
        const val placeholder_time = 1003
        const val placeholder_battery_percent = 1004
        const val placeholder_chapter_index = 1005
        const val placeholder_chapter_size = 1006
        const val placeholder_page_index = 1007
        const val placeholder_page_size = 1008
        const val placeholder_page_remaining = 1009
        const val placeholder_read_progress = 1010
        const val placeholder_full_page_index = 1011
        const val placeholder_full_page_size = 1012
    }
    object color {
        // 上游 colors_material_design.xml 原值（有符号 Int）
        const val md_brown_500: Int = -8825528        // 0xFF795548
        const val md_red_600: Int = -1754827          // 0xFFE53935
        const val md_grey_100: Int = -657931          // 0xFFF5F5F5
        const val md_grey_200: Int = -1118482         // 0xFFEEEEEE
        const val md_blue_grey_600: Int = -11243910   // 0xFF546E7A
        const val md_deep_orange_800: Int = -2604267  // 0xFFD84315
        const val md_grey_900: Int = -14606047        // 0xFF212121
        const val md_grey_850: Int = -13619152        // 0xFF303030
    }
    object attr {
        const val colorSurface: Int = 0x01010400
    }
}