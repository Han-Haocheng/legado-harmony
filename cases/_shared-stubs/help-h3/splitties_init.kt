package splitties.init

import android.content.Context
import android.content.InMemorySharedPreferences
import android.content.SharedPreferences
import android.content.res.Configuration
import java.io.File

/** 边界替身：splitties.init.appCtx（SharedPreferences 按名分内存实例；filesDir/externalFiles 可注入） */
class AppCtx : Context() {
    val shared = LinkedHashMap<String, InMemorySharedPreferences>()
    var filesDirOverride: File? = null
    var externalFilesOverride: File? = null
    val settings = LinkedHashMap<String, Any?>()
    val configuration = Configuration()

    override fun getFilesDir(): File = filesDirOverride ?: File(".")
    override fun getResources(): Any = Any()

    override fun getSharedPreferences(name: String, mode: Int): SharedPreferences =
        shared.getOrPut(name) { InMemorySharedPreferences() }

    override fun getExternalFilesDir(type: String?): File? = externalFilesOverride
}

val appCtx: AppCtx = AppCtx()