package splitties.init

import android.content.Context
import android.content.res.Resources
import java.io.File

class FakeAppCtx : Context() {
    var cacheDir: File = File("/cache")
    var filesDir: File = File("/files")
    var packageName: String = "io.legado.app"
    val resources: Resources = Resources()
}

val appCtx: FakeAppCtx = FakeAppCtx()
