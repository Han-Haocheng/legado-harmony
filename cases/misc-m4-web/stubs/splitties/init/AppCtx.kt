package splitties.init

import android.content.res.AssetManager
import java.io.File

/** 边界替身：splitties.init.appCtx（assets / getString / cacheDir）。 */
class AppCtxStub {
    val assets: AssetManager = AssetManager()
    fun getString(resId: Int): String = "The input content cannot be empty"
    val cacheDir: File = File(System.getProperty("java.io.tmpdir"), "legado-m4-ktor-cache").also { it.mkdirs() }
}

val appCtx: AppCtxStub = AppCtxStub()
