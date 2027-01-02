package splitties.init

import android.content.Context
import probe.Probe

class FakeAssets {
    fun open(path: String): java.io.InputStream = java.io.ByteArrayInputStream(Probe.getAsset(path))
}

class FakeAppCtx : Context() {
    val packageName: String = "io.legado.app"
    val assets: FakeAssets = FakeAssets()
}

val appCtx: FakeAppCtx = FakeAppCtx()
