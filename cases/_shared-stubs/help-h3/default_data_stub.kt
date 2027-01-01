package io.legado.app.help

import io.legado.app.help.config.ThemeConfigStore

/** 边界替身：上游 DefaultData.themeConfigs（assets/defaultData/themeConfig.json 的 4 份预设）；只供 ThemeConfigStore 回落 */
object DefaultData {
    val themeConfigs: List<ThemeConfigStore.Config> by lazy {
        listOf(
            ThemeConfigStore.Config("默认", false, "#795548", "#E53935", "#F5F5F5", "#EEEEEE", null, 0),
            ThemeConfigStore.Config("典雅蓝", false, "#03A9F4", "#AD1457", "#F5F5F5", "#EEEEEE", null, 0),
            ThemeConfigStore.Config("黑白", true, "#303030", "#E0E0E0", "#424242", "#424242", null, 0),
            ThemeConfigStore.Config("A屏黑", true, "#000000", "#FFFFFF", "#000000", "#000000", null, 0)
        )
    }
}