package io.legado.app.domain.gateway

/** 边界替身：AppShellSettingsGateway / ThemeSettingsGateway 及两份 settings 的读取面（ThemeConfigStore 用到） */
class AppShellSettings(var themeMode: String)
class ThemeSettings(
    var backgroundImageLight: String?,
    var backgroundImageDark: String?,
    var backgroundImageBlurring: Int,
    var backgroundImageDarkBlurring: Int,
    var appTheme: String = "0"
)
interface AppShellSettingsGateway { val currentSettings: AppShellSettings }
interface ThemeSettingsGateway { val currentSettings: ThemeSettings }