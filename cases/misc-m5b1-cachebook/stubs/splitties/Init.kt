package splitties.init

import android.content.Context

/** 边界替身：splitties.init.appCtx（资源串由 Probe 串表提供）。 */
class FakeAppCtx : Context()

val appCtx: FakeAppCtx = FakeAppCtx()
