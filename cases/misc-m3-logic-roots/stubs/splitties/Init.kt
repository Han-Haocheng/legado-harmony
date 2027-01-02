package splitties.init

import android.content.Context

/** 边界替身：splitties.init.appCtx（AppConst/NoBooksDirException 用到的 Context 成员由 android.content.Context 桩提供）。 */
class FakeAppCtx : Context()

val appCtx: FakeAppCtx = FakeAppCtx()
