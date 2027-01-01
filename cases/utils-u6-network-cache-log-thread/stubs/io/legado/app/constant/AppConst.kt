package io.legado.app.constant

class AppInfoStub(var versionName: String = "0", var versionCode: Int = 0)

/** 最小替身（stub）：AppConst.appInfo（logDeviceInfo 版本信息）。 */
object AppConst {
    var appInfo: AppInfoStub = AppInfoStub()
}
